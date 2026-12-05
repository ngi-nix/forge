export const BASE_URL = process.env.BASE_URL || "http://127.0.0.1:3000";
export const isProd = BASE_URL.includes("ngi.nixos.org")
  || BASE_URL.includes("github.io")
  || process.env.UI_CMD == "forge-ui";

export const TEST_APP_NAME = process.env.TEST_APP_NAME || (isProd ? "emerge" : "mock-test");
export const TEST_PARAMETER_APP_NAME = process.env.TEST_PARAMETER_APP_NAME || (isProd ? "garage" : "mock-test");
// A variable of `TEST_PARAMETER_APP_NAME`, a new value, and the option of the command that sets this value.
export const TEST_PARAMETER_VARIABLE = process.env.TEST_PARAMETER_VARIABLE
  || (isProd ? "GARAGE_DEFAULT_BUCKET" : "GREETING");
export const TEST_PARAMETER_VALUE = process.env.TEST_PARAMETER_VALUE || (isProd ? "forge-bucket" : "Hi");
export const TEST_PARAMETER_FLAG = process.env.TEST_PARAMETER_FLAG
  || (isProd ? "-e GARAGE_DEFAULT_BUCKET=forge-bucket" : "-e GREETING=Hi");
// A variable of `TEST_PARAMETER_APP_NAME` with an `enum`.
export const TEST_PARAMETER_ENUM = process.env.TEST_PARAMETER_ENUM || (isProd ? "GARAGE_LOG_FORMAT" : "LOG_LEVEL");
// A command line option of `TEST_PARAMETER_APP_NAME` with a boolean type, and the flag that changes its default.
// The command gives all arguments after the image name.
export const TEST_PARAMETER_OPTION = process.env.TEST_PARAMETER_OPTION
  || (isProd ? "--default-bucket" : "--traditional");
export const TEST_PARAMETER_OPTION_FLAG = process.env.TEST_PARAMETER_OPTION_FLAG
  || (isProd ? "server --single-node --default-bucket" : "--traditional");
// The command that shows the configuration of the image of `TEST_PARAMETER_APP_NAME`.
export const TEST_PARAMETER_HELP = process.env.TEST_PARAMETER_HELP || `index .Labels "usage"`;
export const TEST_PARAMETER = process.env.TEST_PARAMETER
  || (isProd ? "GARAGE_LOG_FORMAT=text" : "GREETING='Hello World'");
export const TEST_PKG_NAME = process.env.TEST_PKG_NAME || (isProd ? "emerge" : "mock-test-pkg");
export const TEST_APP_SEARCH = process.env.TEST_APP_SEARCH || (isProd ? "emerge" : "mock-test");
export const TEST_PKG_SEARCH = process.env.TEST_PKG_SEARCH || (isProd ? "emerge" : "mock-test");

export const TEST_RECIPE_OPTION = process.env.TEST_RECIPE_OPTION || "apps.<name>.description";
