// The entry of the `nix-module-form` bundle of the forge UI.
//
// `package.nix` of `nix-module-form` copies this file into its `src/`. Thus,
// `./index` is the library.
//
// `mount` shows the forms of a service in a container image: one form for the
// environment variables (`process.publicEnvironmentSchema`), one form for the
// command line (`process.usageSpec`), and one form for each configuration file
// (`process.publicConfig`). The form of the command line is a JSON Schema
// form of the flags, the arguments and the subcommands of the usage spec.
// Each subcommand is a choice, with the flags and arguments of that
// subcommand. The value of the form is the value of the default arguments
// (`process.argvValue`). After each
// change, the host element gets a `forge-command` event. Its `detail` has two
// fields that set each value which is different from the value of the recipe:
//
// - `command`: a `podman run` command. A changed environment variable becomes
//   a `-e` option. A changed configuration file is mounted at `/config`, and in
//   the `podman` mode the form gives a link to download the file. The runner
//   of the image gives its arguments to the service without change. Thus, a
//   changed value of the command line makes the command give all arguments
//   after the image name.
// - `nixos`: the definitions for `forge.apps.<name>` of a NixOS configuration,
//   or `""` if no value changed.
//
// The forms are in a shadow root. Thus, the styles of the host page (Bootstrap)
// do not change the forms, and the styles of the forms do not change the host
// page.
import type { JsonSchema, JsonSchema7 } from "@jsonforms/core";
import { mountDeploymentForm, setTheme } from "./index";

interface ConfigFile {
  schema: JsonSchema;
  value: unknown;
  format: "json" | "toml" | "yaml" | null;
  // The path of the option of the file in `configModule`.
  option: string[];
}

// The choices of a flag value or of a positional argument.
type UsageChoices = { choices: string[] } | null;

// A flag of a `usage` specification (`usage generate json`).
interface UsageFlag {
  name: string;
  long: string[];
  short: string[];
  help?: string | null;
  hide?: boolean;
  global?: boolean;
  // The flag can occur more than one time. Without `arg`, the value is the
  // number of times.
  count?: boolean;
  var?: boolean;
  default?: string[] | null;
  arg?: { name?: string; choices?: UsageChoices } | null;
}

// A positional argument of a `usage` specification.
interface UsageArg {
  name: string;
  help?: string | null;
  hide?: boolean;
  required?: boolean;
  var?: boolean;
  default?: string[] | null;
  choices?: UsageChoices;
}

interface UsageCommand {
  help?: string | null;
  hide?: boolean;
  aliases?: string[];
  hidden_aliases?: string[];
  flags?: UsageFlag[];
  args?: UsageArg[];
  subcommands?: Record<string, UsageCommand>;
  subcommand_required?: boolean | null;
}

// `process.usageSpec` and the value of the default arguments
// (`process.argvValue`).
export interface Cli {
  spec: { cmd: UsageCommand };
  value: CommandValue;
}

export interface Inputs {
  image: string;
  // The name of the service component.
  component: string;
  // `podman`: the forms show links to download the changed files. `nixos`:
  // the forms show no links.
  mode: "podman" | "nixos";
  // `process.publicEnvironmentSchema`.
  environment: JsonSchema;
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

// The value of a command line, in the format of `forge/modules/usage.nix`.
type CommandValue = Record<string, unknown>;

const subcommandKey = "command";
// The tag of the subcommand form if the command has an optional subcommand
// and the command line has no subcommand.
const noSubcommand = "(none)";

const flagName = (flag: UsageFlag): string => (flag.long.length > 0 ? `--${flag.long[0]}` : `-${flag.short[0]}`);

const argName = (arg: UsageArg): string => `<${arg.name}>`;

const isEmpty = (value: unknown): boolean =>
  value === undefined || value === null || value === false || value === "" || value === 0
  || (Array.isArray(value) && value.length === 0);

// The value without the flags and arguments that have no value.
const normalCommand = (value: unknown): CommandValue => {
  if (!isObject(value)) return {};
  const result: CommandValue = {};
  for (const [key, item] of Object.entries(value)) {
    if (key === subcommandKey) {
      const [name, sub] = isObject(item) ? Object.entries(item)[0] ?? [] : [];
      if (name !== undefined && name !== noSubcommand) result[key] = { [name]: normalCommand(sub) };
    } else if (Array.isArray(item)) {
      const items = item.filter((element) => !isEmpty(element));
      if (items.length > 0) result[key] = items;
    } else if (!isEmpty(item)) result[key] = item;
  }
  return result;
};

// The arguments of a value of the command line. Each command has its flags,
// then its positional arguments, then its subcommand.
export const commandLineArguments = (spec: UsageCommand, value: CommandValue): string[] => {
  const normal = normalCommand(value);
  const flags = (spec.flags ?? []).flatMap((flag) => {
    const item = normal[flagName(flag)];
    if (item === undefined) return [];
    if (!flag.arg) return typeof item === "number" ? Array(item).fill(flagName(flag)) : [flagName(flag)];
    return (Array.isArray(item) ? item : [item]).flatMap((element) => [flagName(flag), String(element)]);
  });
  const args = (spec.args ?? []).flatMap((arg) => {
    const item = normal[argName(arg)];
    return item === undefined ? [] : (Array.isArray(item) ? item : [item]).map(String);
  });
  const [name, sub] = Object.entries((normal[subcommandKey] ?? {}) as CommandValue)[0] ?? [];
  // `--` makes the parser read an argument that starts with `-` as an
  // argument. After `--`, a subcommand is not possible.
  const separator = name === undefined && args.some((arg) => arg.startsWith("-")) ? ["--"] : [];
  return [
    ...flags,
    ...separator,
    ...args,
    ...(name === undefined ? [] : [name, ...commandLineArguments(spec.subcommands![name], sub as CommandValue)]),
  ];
};

const choicesSchema = (choices?: UsageChoices): JsonSchema7 => (choices ? { enum: choices.choices } : {});

const descriptionSchema = (help?: string | null): JsonSchema7 => (help ? { description: help } : {});

// The default of a flag or an argument. The form shows the default as text.
const defaultSchema = (item: { var?: boolean; default?: string[] | null }): JsonSchema7 =>
  item.default && item.default.length > 0 ? { default: item.var ? item.default : item.default[0] } : {};

const flagSchema = (flag: UsageFlag): JsonSchema7 => {
  const common = { title: flagName(flag), ...descriptionSchema(flag.help) };
  if (!flag.arg) return { ...common, type: flag.count ? "integer" : "boolean", ...(flag.count ? { minimum: 0 } : {}) };
  const item: JsonSchema7 = { type: "string", ...choicesSchema(flag.arg.choices) };
  return { ...common, ...defaultSchema(flag), ...(flag.var || flag.count ? { type: "array", items: item } : item) };
};

const argSchema = (arg: UsageArg): JsonSchema7 => {
  const item: JsonSchema7 = { type: "string", ...choicesSchema(arg.choices) };
  return {
    title: argName(arg),
    ...descriptionSchema(arg.help),
    ...defaultSchema(arg),
    ...(arg.var ? { type: "array", items: item } : item),
  };
};

// The JSON Schema of the value of a command. The schema contains the hidden
// flags, arguments, and subcommands only if `value` contains them. If `value`
// has a subcommand, the schema requires a subcommand, also if the usage spec
// does not. Thus, if `value` is the value of `argv`, the form cannot remove
// the subcommand that the recipe runs.
export const commandSchema = (command: UsageCommand, value: CommandValue = {}): JsonSchema7 => {
  const flags = (command.flags ?? []).filter((flag) => !flag.hide || value[flagName(flag)] !== undefined);
  const args = (command.args ?? []).filter((arg) => !arg.hide || value[argName(arg)] !== undefined);
  const selected = isObject(value[subcommandKey]) ? Object.keys(value[subcommandKey])[0] : undefined;
  const subcommands = Object.entries(command.subcommands ?? {}).filter(([name, sub]) => !sub.hide || name === selected);
  const branch = (name: string, schema: JsonSchema7): JsonSchema7 => ({
    type: "object",
    properties: { [name]: schema },
    required: [name],
    additionalProperties: false,
  });
  const branches = subcommands.map(([name, sub]) =>
    branch(name, {
      ...commandSchema(sub, name === selected ? (value[subcommandKey] as CommandValue)[name] as CommandValue : {}),
      title: name,
      ...descriptionSchema(sub.help),
    })
  );
  const required = Boolean(command.subcommand_required) || selected !== undefined;
  if (!required && branches.length > 0) {
    branches.unshift(branch(noSubcommand, { type: "object", title: noSubcommand, properties: {} }));
  }
  const subcommand: JsonSchema7[] = branches.length === 0
    ? []
    : branches.length === 1
    ? [{ ...branches[0], title: "Subcommand" }]
    : [{ type: "object", title: "Subcommand", oneOf: branches }];
  return {
    type: "object",
    properties: {
      ...Object.fromEntries(flags.map((flag) => [flagName(flag), flagSchema(flag)])),
      ...Object.fromEntries(args.map((arg) => [argName(arg), argSchema(arg)])),
      ...Object.fromEntries(subcommand.map((schema) => [subcommandKey, schema])),
    },
    required: [
      ...args.filter((arg) => arg.required).map(argName),
      ...(required && subcommand.length > 0 ? [subcommandKey] : []),
    ],
    additionalProperties: false,
  };
};

// The arguments that replace `argv`, or `null` if the value is the value of
// `argv`.
export const cliArguments = (cli: Cli, value: CommandValue): string[] | null => {
  const baseline = normalCommand(cli.value);
  const changed = normalCommand(value);
  return JSON.stringify(sortKeys(baseline)) === JSON.stringify(sortKeys(changed))
    ? null
    : commandLineArguments(cli.spec.cmd, changed);
};

const sortKeys = (value: unknown): unknown =>
  Array.isArray(value)
    ? value.map(sortKeys)
    : isObject(value)
    ? Object.fromEntries(Object.keys(value).sort().map((key) => [key, sortKeys(value[key])]))
    : value;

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

// The schema of the environment variables, with the name of each variable as
// its title.
const environmentSchema = (schema: JsonSchema): JsonSchema => ({
  ...schema,
  properties: Object.fromEntries(
    Object.entries(schema.properties ?? {}).map(([name, property]) => [name, { title: name, ...property }]),
  ),
});

const schemaDefaults = (schema: JsonSchema): Record<string, unknown> =>
  Object.fromEntries(
    Object.entries(schema.properties ?? {})
      .filter(([, property]) => property.default !== undefined && property.default !== null)
      .map(([name, property]) => [name, property.default]),
  );

export function command(
  inputs: Inputs,
  environment: Record<string, unknown>,
  config: Record<string, unknown>,
  options: Record<string, unknown>,
): string {
  const defaults = schemaDefaults(inputs.environment);
  const podmanOptions: string[] = [];
  for (const name of Object.keys(inputs.environment.properties ?? {})) {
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

const nixKeywords = new Set(["assert", "else", "if", "in", "inherit", "let", "or", "rec", "then", "with"]);

const nixString = (input: string): string => `"${input.replace(/[\\"]/g, "\\$&").replace(/\$\{/g, "\\${")}"`;

const nixKey = (key: string): string =>
  /^[A-Za-z_][A-Za-z0-9_'-]*$/.test(key) && !nixKeywords.has(key) ? key : nixString(key);

// The configuration files have no `null`. Thus, a field with the value `null`
// is not in an attribute set.
export const nixValue = (value: unknown): string => {
  if (typeof value === "string") return nixString(value);
  if (value == null) return "null";
  if (Array.isArray(value)) return value.length === 0 ? "[ ]" : `[ ${value.map(nixValue).join(" ")} ]`;
  if (isObject(value)) {
    const items = Object.entries(value).filter(([, item]) => item != null);
    return items.length === 0
      ? "{ }"
      : `{ ${items.map(([key, item]) => `${nixKey(key)} = ${nixValue(item)};`).join(" ")} }`;
  }
  return String(value);
};

// The fields of `value` that are different from `baseline`, as `[path, value]`.
// The value of a definition cannot remove an attribute that a different
// definition sets. Thus, if an attribute is removed, the result contains its
// attribute set.
const changedDefinitions = (baseline: unknown, value: unknown, path: string[] = []): [string[], unknown][] => {
  if (isObject(baseline) && isObject(value)) {
    if (Object.keys(baseline).some((key) => baseline[key] != null && value[key] == null)) return [[path, value]];
    return Object.keys(value).flatMap((key) => changedDefinitions(baseline[key], value[key], [...path, key]));
  }
  return JSON.stringify(baseline ?? null) === JSON.stringify(value ?? null) ? [] : [[path, value ?? null]];
};

const nixDefinition = (path: string[], value: unknown): string =>
  `${path.map(nixKey).join(".")} = lib.mkForce ${nixValue(value)};`;

// The definitions for `forge.apps.<name>` that set each value which is
// different from the value of the recipe, or `""` if no value changed. The
// recipe sets the values too, hence `lib.mkForce`.
export function nixosModule(
  inputs: Inputs,
  environment: Record<string, unknown>,
  config: Record<string, unknown>,
  options: Record<string, unknown>,
): string {
  const defaults = schemaDefaults(inputs.environment);
  const lines: string[] = [];
  for (const name of Object.keys(inputs.environment.properties ?? {})) {
    const value = environment[name] ?? null;
    if (value !== (defaults[name] ?? null)) lines.push(nixDefinition(["environment", name, "default"], value));
  }
  const args = inputs.cli ? cliArguments(inputs.cli, options) : null;
  if (args !== null) lines.push(nixDefinition(["argv"], args));
  const settings = Object.entries(inputs.config).flatMap(
    ([path, file]) =>
      changedDefinitions(file.value, config[path]).map(([field, value]) =>
        nixDefinition([...file.option, ...field], value)
      ),
  );
  if (settings.length > 0) {
    lines.push("configModule.modules = [", "  {", ...settings.map((line) => `    ${line}`), "  }", "];");
  }
  if (lines.length === 0) return "";
  return [
    `services.components.${nixKey(inputs.component)}.process = {`,
    ...lines.map((line) => `  ${line}`),
    "};",
  ].join("\n");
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

  let environment = schemaDefaults(inputs.environment);
  const cli = inputs.cli ?? null;
  let options = cli ? clone(cli.value) : {};
  const config: Record<string, unknown> = Object.fromEntries(
    Object.entries(inputs.config).map(([path, file]) => [path, clone(file.value)]),
  );
  const downloads: (() => void)[] = [];
  const emit = () => {
    downloads.forEach((update) => update());
    host.dispatchEvent(
      new CustomEvent("forge-command", {
        detail: {
          command: command(inputs, environment, config, options),
          nixos: nixosModule(inputs, environment, config, options),
        },
      }),
    );
  };

  const apps: { unmount(): void }[] = [];
  const section = (title: (string | Node)[], mountOptions: Parameters<typeof mountDeploymentForm>[1]) => {
    const heading = document.createElement("h6");
    heading.append(...title);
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

  if (Object.keys(inputs.environment.properties ?? {}).length > 0) {
    section(["Environment variables"], {
      schema: environmentSchema(inputs.environment),
      value: clone(environment),
      baseline: environment,
      onChange: (data) => {
        environment = data as Record<string, unknown>;
        emit();
      },
    });
  }
  if (cli) {
    section(["Command line"], {
      schema: commandSchema(cli.spec.cmd, options),
      value: clone(options),
      baseline: options,
      onChange: (data) => {
        options = data as Record<string, unknown>;
        emit();
      },
    });
  }
  for (const [path, file] of Object.entries(inputs.config)) {
    const name = document.createElement("code");
    name.textContent = path;
    section(["Configuration file ", name], {
      schema: file.schema,
      value: clone(file.value),
      baseline: file.value,
      onChange: (data) => {
        config[path] = data;
        emit();
      },
    });
    if (inputs.mode === "podman" && file.format !== null) download(path, { ...file, format: file.format });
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
