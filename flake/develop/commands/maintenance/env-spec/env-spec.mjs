// Write the JSON of `process.environment` from an env-spec file
// (https://varlock.dev/env-spec/overview/) to standard output.
//
// Usage: node env-spec.mjs <parser> <file>.env.schema
//
// `<parser>` is the path of the `index.mjs` file of the npm package
// `@env-spec/parser`.
//
// The comment lines above a variable are its description. The value of the
// variable is its default. These decorators are supported:
//
// - `@type=string`, `@type=boolean`, `@type=integer`, `@type=port` and
//   `@type=enum(a, b)`.
// - `@flag=--name`: the `flag` of the variable.
//
// Other decorators and values that are not static cause an error.
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const [parserPath, file] = process.argv.slice(2);
const { parseEnvSpecDotEnvFile, ParsedEnvSpecFunctionCall } = await import(
  pathToFileURL(parserPath).href
);

const fail = (message) => {
  console.error(`${file}: ${message}`);
  process.exit(1);
};

const parsed = parseEnvSpecDotEnvFile(readFileSync(file, "utf8"));

if (Object.keys(parsed.decoratorsObject).length > 0) {
  fail("root decorators are not supported.");
}

const environment = {};
for (const item of parsed.configItems) {
  const variable = {};
  const where = `variable \`${item.key}\``;

  const description = item.description.split("\n").join(" ").trim();
  if (description !== "") variable.description = description;

  for (const decorator of item.decoratorsArray) {
    const value = decorator.simplifiedValue;
    if (decorator.name === "flag" && typeof value === "string") {
      variable.flag = value;
    } else if (decorator.name === "type") {
      const call = decorator.data.value;
      if (call instanceof ParsedEnvSpecFunctionCall && call.name === "enum") {
        variable.enum = call.simplifiedArgs.map(String);
      } else if (["boolean", "integer"].includes(value)) {
        variable.type = value;
      } else if (value === "port") {
        variable.type = "integer";
      } else if (value !== "string") {
        fail(`${where}: type \`${decorator.data.value}\` is not supported.`);
      }
    } else {
      fail(`${where}: decorator \`@${decorator.name}\` is not supported.`);
    }
  }

  if (item.value !== undefined) {
    if (item.value instanceof ParsedEnvSpecFunctionCall) {
      fail(`${where}: only a static value is supported.`);
    }
    const value = String(item.value.unescapedValue);
    if (value !== "") {
      if (variable.type === "integer") {
        if (!/^-?[0-9]+$/.test(value)) fail(`${where}: \`${value}\` is not an integer.`);
        variable.default = Number(value);
      } else if (variable.type === "boolean") {
        if (!["true", "false"].includes(value)) fail(`${where}: \`${value}\` is not a boolean.`);
        variable.default = value === "true";
      } else {
        variable.default = value;
      }
    }
  }

  environment[item.key] = variable;
}

console.log(JSON.stringify(environment, null, 2));
