// Write the JSON of app `parameters` from an env-spec file
// (https://varlock.dev/env-spec/overview/) to standard output. Each variable
// is a parameter with the name of the variable, which sets the variable.
//
// Usage: node env-spec.mjs <parser> <file>.env.schema
//
// `<parser>` is the path of the `index.mjs` file of the npm package
// `@env-spec/parser`.
//
// The comment lines above a variable are its description, which is necessary.
// The value of the variable is the value of the parameter. These decorators are
// supported: `@type=string`, `@type=boolean`, `@type=integer`, `@type=port` and
// `@type=enum(a, b)`.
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

const parameters = {};
for (const item of parsed.configItems) {
  const where = `variable \`${item.key}\``;

  const description = item.description.split("\n").join(" ").trim();
  if (description === "") fail(`${where}: a description is necessary.`);
  const variable = { description, environment: item.key, value: null };

  for (const decorator of item.decoratorsArray) {
    const value = decorator.simplifiedValue;
    if (decorator.name === "type") {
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
        variable.value = Number(value);
      } else if (variable.type === "boolean") {
        if (!["true", "false"].includes(value)) fail(`${where}: \`${value}\` is not a boolean.`);
        variable.value = value === "true";
      } else {
        variable.value = value;
      }
    }
  }

  parameters[item.key] = variable;
}

console.log(JSON.stringify(parameters, null, 2));
