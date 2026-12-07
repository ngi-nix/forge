const fs = require("node:fs");
const path = require("node:path");

const [validateConfigPath, configPath, optionsPath] = process.argv.slice(2);
if (!validateConfigPath || !configPath || !optionsPath) {
  console.error("Usage: validate-config.js <validate-config.js> <forge-config.json> <forge-options.json>");
  process.exit(1);
}

const { Elm } = require(path.resolve(validateConfigPath));
let done = false;

const app = Elm.ValidateConfig.init({
  flags: {
    config: JSON.parse(fs.readFileSync(configPath, "utf8")),
    options: JSON.parse(fs.readFileSync(optionsPath, "utf8")),
  },
});

app.ports.reportValidation.subscribe(({ ok, error }) => {
  done = true;
  if (!ok) {
    console.error(error);
    process.exit(1);
  }
  process.exit(0);
});

setTimeout(() => {
  if (!done) {
    console.error("Elm config validation timed out without reporting.");
    process.exit(1);
  }
}, 10000);
