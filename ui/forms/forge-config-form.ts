// The entry of the `nix-module-form` bundle of the forge UI.
//
// `package.nix` of `nix-module-form` copies this file into its `src/`. Thus,
// `./index` is the library.
//
// `mount` shows the forms of a service in a container image: one form for the
// environment variables (`process.publicEnvironment`), and one form for each
// configuration file (`process.publicConfig`). After each change, the host
// element gets a `forge-command` event. Its `detail` is a `podman run` command
// that sets each value which is different from the value in the image. If more
// than `fieldLimit` fields of a file change, the command mounts the file at
// `/config` in place of the `--forge-set` flags, and the form gives a link to
// download the file.
//
// The forms are in a shadow root. Thus, the styles of the host page (Bootstrap)
// do not change the forms, and the styles of the forms do not change the host
// page.
import type { JsonSchema } from "@jsonforms/core";
import { mountDeploymentForm, setTheme } from "./index";

interface Variable {
  type: "string" | "integer" | "boolean";
  default: unknown;
  description: string | null;
  enum: string[] | null;
  flag: string | null;
}

interface ConfigFile {
  schema: JsonSchema;
  value: unknown;
  format: "json" | "toml" | "yaml" | null;
}

export interface Inputs {
  image: string;
  environment: Record<string, Variable>;
  config: Record<string, ConfigFile>;
}

const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value));

// The same rule as `shellQuote` in `Main/Helpers/String.elm`.
const shellQuote = (input: string): string =>
  /^[A-Za-z0-9\-_./:=,@%+]+$/.test(input) ? input : `'${input.replace(/'/g, `'\\''`)}'`;

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);

// A key of a `yq` path. A key that is not an identifier is a JSON string.
const pathKey = (key: string): string => (/^[A-Za-z_][A-Za-z0-9_]*$/.test(key) ? key : JSON.stringify(key));

// The fields of `value` that are different from `baseline`, as `[path, value]`.
// A removed field has the value `null`.
const changedFields = (baseline: unknown, value: unknown, path: string[] = []): [string[], unknown][] => {
  if (isObject(baseline) && isObject(value)) {
    const keys = [...new Set([...Object.keys(baseline), ...Object.keys(value)])];
    return keys.flatMap((key) => changedFields(baseline[key], value[key] ?? null, [...path, key]));
  }
  return JSON.stringify(baseline ?? null) === JSON.stringify(value ?? null) ? [] : [[path, value ?? null]];
};

export const fieldLimit = 3;

const changedFileFields = (file: ConfigFile, value: unknown): [string[], unknown][] =>
  changedFields(file.value, value).filter(([field]) => field.length > 0);

// The file is mounted in place of the `--forge-set` flags.
const isMounted = (file: ConfigFile, value: unknown): boolean =>
  file.format !== null && changedFileFields(file, value).length > fieldLimit;

const baseName = (path: string): string => path.slice(path.lastIndexOf("/") + 1);

// TOML requires an escape for DEL. The other JSON escapes are valid in TOML.
const tomlString = (input: string): string => JSON.stringify(input).replace(/\x7f/g, "\\u007f");

const tomlKey = (key: string): string => (/^[A-Za-z0-9_-]+$/.test(key) ? key : tomlString(key));

const tomlValue = (value: unknown): string => {
  if (typeof value === "string") return tomlString(value);
  if (Array.isArray(value)) return `[${value.filter((item) => item != null).map(tomlValue).join(", ")}]`;
  if (isObject(value)) {
    const items = Object.entries(value).filter(([, item]) => item != null);
    return `{ ${items.map(([key, item]) => `${tomlKey(key)} = ${tomlValue(item)}`).join(", ")} }`;
  }
  return String(value);
};

const isTableArray = (value: unknown): value is Record<string, unknown>[] =>
  Array.isArray(value) && value.length > 0 && value.every(isObject);

// TOML has no `null`. Thus, a field with the value `null` is not in the file.
const tomlTable = (table: Record<string, unknown>, path: string[] = []): string[] => {
  const values: string[] = [];
  const tables: string[] = [];
  for (const [key, value] of Object.entries(table)) {
    if (value == null) continue;
    const keyPath = [...path, key];
    const header = keyPath.map(tomlKey).join(".");
    if (isObject(value)) tables.push("", `[${header}]`, ...tomlTable(value, keyPath));
    else if (isTableArray(value)) {
      value.forEach((item) => tables.push("", `[[${header}]]`, ...tomlTable(item, keyPath)));
    } else values.push(`${tomlKey(key)} = ${tomlValue(value)}`);
  }
  return [...values, ...tables];
};

// The content of a configuration file. JSON is also valid YAML.
export const fileContent = (format: "json" | "toml" | "yaml", value: unknown): string =>
  format === "toml" && isObject(value)
    ? `${tomlTable(value).join("\n").trimStart()}\n`
    : `${JSON.stringify(value, null, 2)}\n`;

const variableSchema = (variables: Record<string, Variable>): JsonSchema => ({
  type: "object",
  properties: Object.fromEntries(
    Object.entries(variables).map(([name, variable]) => [
      name,
      {
        type: variable.type,
        title: name,
        ...(variable.description ? { description: variable.description } : {}),
        ...(variable.enum ? { enum: variable.enum } : {}),
      },
    ]),
  ),
});

const variableDefaults = (variables: Record<string, Variable>): Record<string, unknown> =>
  Object.fromEntries(
    Object.entries(variables)
      .filter(([, variable]) => variable.default !== null)
      .map(([name, variable]) => [name, variable.default]),
  );

export function command(inputs: Inputs, environment: Record<string, unknown>, config: Record<string, unknown>): string {
  const defaults = variableDefaults(inputs.environment);
  const options: string[] = [];
  const flags: string[] = [];
  for (const [name, variable] of Object.entries(inputs.environment)) {
    const value = environment[name];
    if (value === undefined || value === null || value === defaults[name]) continue;
    const assignment = `=${String(value)}`;
    if (variable.flag) flags.push(shellQuote(variable.flag + assignment));
    else options.push(`-e ${shellQuote(name + assignment)}`);
  }
  for (const [path, file] of Object.entries(inputs.config)) {
    if (isMounted(file, config[path])) {
      options.push(`-v ${shellQuote(`./${baseName(path)}:/config/${path}:ro,z`)}`);
      continue;
    }
    for (const [field, value] of changedFileFields(file, config[path])) {
      flags.push(`--forge-set ${shellQuote(`${path}:${field.map(pathKey).join(".")}=${JSON.stringify(value)}`)}`);
    }
  }
  return ["podman run", ...options, inputs.image, ...flags].join(" ");
}

const theme = (): "light" | "dark" =>
  document.documentElement.getAttribute("data-bs-theme") === "dark" ? "dark" : "light";

// Vuetify writes the colors of its themes to a style element in the document
// head. A shadow root needs a copy.
const themeStyleId = "vuetify-theme-stylesheet";

export function mount(host: HTMLElement, inputs: Inputs): () => void {
  const root = host.shadowRoot ?? host.attachShadow({ mode: "open" });
  root.replaceChildren();

  const stylesheet = document.createElement("link");
  stylesheet.rel = "stylesheet";
  stylesheet.href = new URL("../css/forms-island.css", import.meta.url).href;
  const themeStyle = document.createElement("style");
  // A Vuetify container gets a maximum width from the width of the viewport.
  // The forms are in a modal, thus they use the full width of the host.
  //
  // Vuetify sets `--v-theme-overlay-multiplier` and `--v-scrollbar-offset` on
  // `:root`, which does not match in a shadow root. Without the multiplier, the
  // overlay of an active or hovered list item gets the opacity 1 and hides the
  // text of the item.
  //
  // The forms are on the background of the modal. In the dark theme, the
  // surface of a menu has the background color of Bootstrap (`#212529`), not
  // the darker color of Vuetify.
  const layoutStyle = document.createElement("style");
  layoutStyle.textContent = [
    ":host { --v-theme-overlay-multiplier: 1; --v-scrollbar-offset: 0px; }",
    ".v-container { max-width: 100%; }",
    ".v-application { background: transparent; }",
    ".v-theme--dark { --v-theme-surface: 33, 37, 41; }",
    ".forge-download { margin: 0.5em 0; } .forge-download a { color: rgb(var(--v-theme-primary)); }",
  ].join(" ");
  root.append(stylesheet, themeStyle, layoutStyle);
  const copyTheme = () => {
    themeStyle.textContent = document.getElementById(themeStyleId)?.textContent ?? "";
  };

  setTheme(theme());
  const themeObserver = new MutationObserver(() => setTheme(theme()));
  themeObserver.observe(document.documentElement, { attributes: true, attributeFilter: ["data-bs-theme"] });
  const styleObserver = new MutationObserver(copyTheme);
  styleObserver.observe(document.head, { childList: true, subtree: true, characterData: true });

  let environment = variableDefaults(inputs.environment);
  const config: Record<string, unknown> = Object.fromEntries(
    Object.entries(inputs.config).map(([path, file]) => [path, clone(file.value)]),
  );
  const downloads: (() => void)[] = [];
  const emit = () => {
    downloads.forEach((update) => update());
    host.dispatchEvent(new CustomEvent("forge-command", { detail: command(inputs, environment, config) }));
  };

  const apps: { unmount(): void }[] = [];
  const section = (title: string, mountOptions: Parameters<typeof mountDeploymentForm>[1]) => {
    const heading = document.createElement("h6");
    heading.textContent = title;
    heading.style.margin = "1em 0 0.5em";
    const element = document.createElement("div");
    root.append(heading, element);
    apps.push(mountDeploymentForm(element, mountOptions).app);
  };

  // A link to download a file that the command mounts. The link is only
  // visible if the command mounts the file.
  const download = (path: string, file: ConfigFile & { format: "json" | "toml" | "yaml" }) => {
    const paragraph = document.createElement("p");
    paragraph.className = "forge-download";
    const link = document.createElement("a");
    link.download = baseName(path);
    link.textContent = `Download ${baseName(path)}`;
    paragraph.append(
      `More than ${fieldLimit} fields of this file changed. Thus, the command mounts the file. `,
      link,
      " and run the command in the directory of the file.",
    );
    root.append(paragraph);
    let url: string | null = null;
    downloads.push(() => {
      if (url) URL.revokeObjectURL(url);
      url = null;
      paragraph.hidden = !isMounted(file, config[path]);
      if (paragraph.hidden) return;
      url = URL.createObjectURL(new Blob([fileContent(file.format, config[path])], { type: "text/plain" }));
      link.href = url;
    });
  };

  if (Object.keys(inputs.environment).length > 0) {
    section("Environment variables", {
      schema: variableSchema(inputs.environment),
      value: clone(environment),
      baseline: environment,
      onChange: (data) => {
        environment = data as Record<string, unknown>;
        emit();
      },
    });
  }
  for (const [path, file] of Object.entries(inputs.config)) {
    section(path, {
      schema: file.schema,
      value: clone(file.value),
      baseline: file.value,
      onChange: (data) => {
        config[path] = data;
        emit();
      },
    });
    if (file.format !== null) download(path, { ...file, format: file.format });
  }

  // `mountDeploymentForm` sets the theme from `data-theme`. The forge UI uses
  // `data-bs-theme`.
  setTheme(theme());
  copyTheme();
  emit();

  return () => {
    downloads.length = 0;
    themeObserver.disconnect();
    styleObserver.disconnect();
    apps.forEach((app) => app.unmount());
    root.replaceChildren();
  };
}
