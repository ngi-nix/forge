import { expect, test } from "@playwright/test";
import { TEST_APP_NAME, TEST_PARAMETER_APP_NAME, TEST_PARAMETER_VALUE, TEST_PARAMETER_VARIABLE } from "../constants";

test.describe("Deploy Modal and Hash State", () => {
  const targetPage = `./app/${TEST_APP_NAME}`;

  test("clicking Deploy opens modal and updates URL to #deploy-bare-metal", async ({ page }) => {
    await page.goto(targetPage);
    await page.getByTestId("app-deploy-button").click();

    await expect(page.getByTestId("deploy-modal-container")).toBeVisible();
    expect(page.url()).toContain("#deploy-bare-metal");
  });

  test("direct visit to #deploy-bare-metal opens the modal", async ({ page }) => {
    await page.goto(`${targetPage}#deploy-bare-metal`);
    await expect(page.getByTestId("deploy-modal-container")).toBeVisible();
  });

  test("deploy modal shows the NixOS module flake.nix snippet", async ({ page }) => {
    await page.goto(`${targetPage}#deploy-bare-metal`);
    const modal = page.getByTestId("deploy-modal-container");
    await expect(modal).toBeVisible();
    await expect(modal).toContainText("Create a NixOS system configuration in flake.nix file");
    await expect(modal.locator("pre").first()).toContainText("flake.nix");
  });

  test("a changed value of the configuration form is in the flake.nix snippet", async ({ page }) => {
    await page.goto(`./app/${TEST_PARAMETER_APP_NAME}#deploy-bare-metal`);
    const modal = page.getByTestId("deploy-modal-container");
    const flake = modal.locator("pre").first();
    const definition = `environment.${TEST_PARAMETER_VARIABLE}.default = lib.mkForce "${TEST_PARAMETER_VALUE}";`;
    await expect(flake).toContainText("VARIABLE.default = lib.mkForce");
    await expect(flake).not.toContainText(definition);

    const configure = modal.getByTestId("deploy-configure");
    await configure.getByText("Configure services").click();
    await configure.locator("forge-config-form").first().getByLabel(TEST_PARAMETER_VARIABLE, { exact: true }).fill(
      TEST_PARAMETER_VALUE,
    );
    await expect(flake).toContainText(definition);
    await expect(flake).not.toContainText("VARIABLE.default = lib.mkForce");
  });

  test("deploy modal shows the check configuration instruction", async ({ page }) => {
    await page.goto(`${targetPage}#deploy-bare-metal`);
    const modal = page.getByTestId("deploy-modal-container");
    await expect(modal).toBeVisible();
    await expect(modal).toContainText("Check the configuration");
    await expect(modal.locator("pre").nth(1)).toContainText(
      "nix eval .#nixosConfigurations." + TEST_APP_NAME + ".config.system.build.toplevel",
    );
  });

  test("clicking Hetzner tab shows Hetzner instructions and updates URL to #deploy-hetzner", async ({ page }) => {
    await page.goto(`${targetPage}#deploy-bare-metal`);
    const modal = page.getByTestId("deploy-modal-container");
    await expect(modal).toBeVisible();
    await modal.locator("#deploy-hetzner").click();
    expect(page.url()).toContain("#deploy-hetzner");
    await expect(modal).toContainText("Create a server in Hetzner Cloud, and get machine IP address");
  });

  test("modal closes via Escape, close button, and backdrop click", async ({ page }) => {
    const modal = page.getByTestId("deploy-modal-container");

    await page.goto(`${targetPage}#deploy-bare-metal`);
    await expect(modal).toBeVisible();
    await page.getByTestId("close-deploy-modal-button").click();
    await expect(modal).toBeHidden();
    expect(page.url()).not.toContain("#deploy-bare-metal");

    await page.goto(`${targetPage}#deploy-bare-metal`);
    await expect(modal).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(modal).toBeHidden();

    await page.goto(`${targetPage}#deploy-bare-metal`);
    await expect(modal).toBeVisible();
    await page.mouse.click(1, 1);
    await expect(modal).toBeHidden();
  });

  test("Run modal no longer shows the NixOS module section", async ({ page }) => {
    await page.goto(`${targetPage}#run-nixos`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();
    await expect(modal).not.toContainText("Enable module in a NixOS configuration");
  });
});
