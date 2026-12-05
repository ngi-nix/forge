// The entry of the `nix-module-form` bundle of the forge UI.
//
// `package.nix` of `nix-module-form` copies this file into its `src/`. Thus,
// `./index` is the library.
//
// `mount` shows the forms of a service in a container image: one form for the
// environment variables (`process.publicEnvironment`), one form for the
// command line (`process.usageSpec`), and one form for each configuration file
// (`process.publicConfig`). After each change, the host element gets a
// `forge-command` event. Its `detail` is a `podman run` command that sets each
// value which is different from the value in the image:
//
// - A changed environment variable becomes a `-e` option.
// - A changed configuration file is mounted at `/config`, and the form gives a
//   link to download the file.
// - The runner of the image gives its arguments to the service without change.
//   The form of the command line shows the flags of the command that the
//   default arguments (`process.argv`) select. A changed flag makes the
//   command give all arguments after the image name.
//
// The forms are in a shadow root. Thus, the styles of the host page (Bootstrap)
// do not change the forms, and the styles of the forms do not change the host
// page.
import type { JsonSchema } from "@jsonforms/core";
import { mountDeploymentForm, setTheme } from "./index";

interface Field {
  type: "string" | "integer" | "boolean";
  default: unknown;
  description: string | null;
  enum: string[] | null;
  minimum?: number | null;
  maximum?: number | null;
}

interface ConfigFile {
  schema: JsonSchema;
  value: unknown;
  format: "json" | "toml" | "yaml" | null;
}

// A flag of a `usage` specification (`usage generate json`).
interface UsageFlag {
  name: string;
  long: string[];
  short: string[];
  help?: string | null;
  hide?: boolean;
  global?: boolean;
  arg?: { choices?: { choices: string[] } | null } | null;
}

interface UsageCommand {
  flags?: UsageFlag[];
  subcommands?: Record<string, UsageCommand>;
}

// `process.usageSpec` and the default arguments (`process.argv`).
export interface Cli {
  spec: { cmd: UsageCommand };
  argv: string[];
}

export interface Inputs {
  image: string;
  environment: Record<string, Field>;
  config: Record<string, ConfigFile>;
  cli?: Cli | null;
}

const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value));

// The same rule as `shellQuote` in `Main/Helpers/String.elm`.
const shellQuote = (input: string): string =>
  /^[A-Za-z0-9\-_./:=,@%+]+$/.test(input) ? input : `'${input.replace(/'/g, `'\\''`)}'`;

const isObject = (value: unknown): value is Record<string, unknown> =>
  typeof value === "object" && value !== null && !Array.isArray(value);

// The fields of `value` that are different from `baseline`, as `[path, value]`.
// A removed field has the value `null`.
const changedFields = (baseline: unknown, value: unknown, path: string[] = []): [string[], unknown][] => {
  if (isObject(baseline) && isObject(value)) {
    const keys = [...new Set([...Object.keys(baseline), ...Object.keys(value)])];
    return keys.flatMap((key) => changedFields(baseline[key], value[key] ?? null, [...path, key]));
  }
  return JSON.stringify(baseline ?? null) === JSON.stringify(value ?? null) ? [] : [[path, value ?? null]];
};

// The command mounts a changed file.
const isMounted = (file: ConfigFile, value: unknown): boolean =>
  file.format !== null && changedFields(file.value, value).some(([field]) => field.length > 0);

// The subcommands at the start of `argv`, the command that they select, and
// the global flags of the commands before it.
const selectCommand = (
  command: UsageCommand,
  argv: string[],
): { path: string[]; command: UsageCommand; globalFlags: UsageFlag[] } => {
  const path: string[] = [];
  const globalFlags: UsageFlag[] = [];
  for (const name of argv) {
    const next = command.subcommands?.[name];
    if (!next) break;
    globalFlags.push(...(command.flags ?? []).filter((flag) => flag.global));
    path.push(name);
    command = next;
  }
  return { path, command, globalFlags };
};

const flagName = (flag: UsageFlag): string => (flag.long.length > 0 ? `--${flag.long[0]}` : `-${flag.short[0]}`);

// The flags of the selected command, then the global flags of the commands
// before it.
const cliFlags = (cli: Cli): UsageFlag[] => {
  const { command, globalFlags } = selectCommand(cli.spec.cmd, cli.argv);
  const flags = command.flags ?? [];
  return [...flags, ...globalFlags.filter((flag) => !flags.some((other) => other.name === flag.name))]
    .filter((flag) => !flag.hide);
};

// The fields of the form of the command line. The name of a field is its flag.
export const cliFields = (cli: Cli): Record<string, Field> =>
  Object.fromEntries(
    cliFlags(cli).map((flag) => [flagName(flag), {
      type: flag.arg ? ("string" as const) : ("boolean" as const),
      default: flag.arg ? null : false,
      description: flag.help ?? null,
      enum: flag.arg?.choices?.choices ?? null,
    }]),
  );

// The values of the flags in `args`, and the other arguments.
const parseArguments = (flags: UsageFlag[], args: string[]): { values: Record<string, unknown>; rest: string[] } => {
  const values: Record<string, unknown> = {};
  const rest: string[] = [];
  for (let index = 0; index < args.length; index++) {
    const [name, inline] = args[index].startsWith("--") && args[index].includes("=")
      ? [args[index].slice(0, args[index].indexOf("=")), args[index].slice(args[index].indexOf("=") + 1)]
      : [args[index], undefined];
    const flag = flags.find((flag) =>
      flag.long.some((long) => name === `--${long}`) || flag.short.some((short) => name === `-${short}`)
    );
    if (!flag || (!flag.arg && inline !== undefined)) rest.push(args[index]);
    else if (!flag.arg) values[flagName(flag)] = true;
    else if (inline !== undefined) values[flagName(flag)] = inline;
    else if (index + 1 < args.length) values[flagName(flag)] = args[++index];
    else rest.push(args[index]);
  }
  return { values, rest };
};

// A flag without a value has the value `false`, `null` or `""`.
const setFlags = (values: Record<string, unknown>): Record<string, unknown> =>
  Object.fromEntries(Object.entries(values).filter(([, value]) => value !== false && value != null && value !== ""));

// The default values of the fields of the command line.
export const cliValues = (cli: Cli): Record<string, unknown> => {
  const { path } = selectCommand(cli.spec.cmd, cli.argv);
  return { ...fieldDefaults(cliFields(cli)), ...parseArguments(cliFlags(cli), cli.argv.slice(path.length)).values };
};

// The arguments that replace `argv`, or `null` if the flags did not change.
// The other arguments of `argv` stay after the flags.
export const cliArguments = (cli: Cli, values: Record<string, unknown>): string[] | null => {
  const { path } = selectCommand(cli.spec.cmd, cli.argv);
  const flags = cliFlags(cli);
  const { rest } = parseArguments(flags, cli.argv.slice(path.length));
  const set = setFlags(values);
  if (JSON.stringify(set) === JSON.stringify(setFlags(cliValues(cli)))) return null;
  const flagArguments = flags.flatMap((flag) => {
    const value = set[flagName(flag)];
    if (value === undefined) return [];
    return flag.arg ? [flagName(flag), String(value)] : [flagName(flag)];
  });
  return [...path, ...flagArguments, ...rest];
};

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

const fieldSchema = (fields: Record<string, Field>): JsonSchema => ({
  type: "object",
  properties: Object.fromEntries(
    Object.entries(fields).map(([name, field]) => [
      name,
      {
        type: field.type,
        title: name,
        ...(field.description ? { description: field.description } : {}),
        ...(field.enum ? { enum: field.enum } : {}),
        ...(field.minimum != null ? { minimum: field.minimum } : {}),
        ...(field.maximum != null ? { maximum: field.maximum } : {}),
      },
    ]),
  ),
});

const fieldDefaults = (fields: Record<string, Field>): Record<string, unknown> =>
  Object.fromEntries(
    Object.entries(fields)
      .filter(([, field]) => field.default !== null)
      .map(([name, field]) => [name, field.default]),
  );

export function command(
  inputs: Inputs,
  environment: Record<string, unknown>,
  config: Record<string, unknown>,
  options: Record<string, unknown>,
): string {
  const defaults = fieldDefaults(inputs.environment);
  const podmanOptions: string[] = [];
  for (const name of Object.keys(inputs.environment)) {
    const value = environment[name];
    if (value === undefined || value === null || value === defaults[name]) continue;
    podmanOptions.push(`-e ${shellQuote(`${name}=${String(value)}`)}`);
  }
  for (const [path, file] of Object.entries(inputs.config)) {
    if (isMounted(file, config[path])) {
      podmanOptions.push(`-v ${shellQuote(`./${baseName(path)}:/config/${path}:ro,z`)}`);
    }
  }
  const args = inputs.cli ? (cliArguments(inputs.cli, options) ?? []) : [];
  return ["podman run", ...podmanOptions, inputs.image, ...args.map(shellQuote)].join(" ");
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

  let environment = fieldDefaults(inputs.environment);
  const optionFields = inputs.cli ? cliFields(inputs.cli) : {};
  let options = inputs.cli ? cliValues(inputs.cli) : {};
  const config: Record<string, unknown> = Object.fromEntries(
    Object.entries(inputs.config).map(([path, file]) => [path, clone(file.value)]),
  );
  const downloads: (() => void)[] = [];
  const emit = () => {
    downloads.forEach((update) => update());
    host.dispatchEvent(new CustomEvent("forge-command", { detail: command(inputs, environment, config, options) }));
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
      "This file changed. Thus, the command mounts the file. ",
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
      schema: fieldSchema(inputs.environment),
      value: clone(environment),
      baseline: environment,
      onChange: (data) => {
        environment = data as Record<string, unknown>;
        emit();
      },
    });
  }
  if (Object.keys(optionFields).length > 0) {
    section("Command line options", {
      schema: fieldSchema(optionFields),
      value: clone(options),
      baseline: options,
      onChange: (data) => {
        options = data as Record<string, unknown>;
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
