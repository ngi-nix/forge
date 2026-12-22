import { expect, test } from "@playwright/test";
import { isProd, TEST_APP_NAME, TEST_UNFREE_APP_NAME } from "../constants";

test.describe("Unfree app commands", () => {
  const unfreePage = `./app/${TEST_UNFREE_APP_NAME}`;
  const freePage = `./app/${TEST_APP_NAME}`;

  test("Run modal of unfree app uses forge command with unfree packages allowed", async ({ page }) => {
    await page.goto(`${unfreePage}#run-program`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();
    await expect(modal).toContainText(
      `#forge -- run ${TEST_UNFREE_APP_NAME}.program --allow-unfree`,
    );
  });

  test("Run modal of unfree app without parameters uses forge command", async ({ page }) => {
    await page.goto(`${unfreePage}#run-shell`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();
    await expect(modal).toContainText(
      `#forge -- shell ${TEST_UNFREE_APP_NAME} --allow-unfree`,
    );
  });

  test("Run modal of unfree app allows unfree packages with parameters", async ({ page }) => {
    test.skip(isProd, "Mock unfree app has parameters");
    await page.goto(`${unfreePage}#run-program`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();
    await modal.getByText("Run with customized parameters").click();
    await expect(modal).toContainText(
      `#forge -- run ${TEST_UNFREE_APP_NAME}.program --set port=8080 --allow-unfree`,
    );
  });

  test("Deploy modal of unfree app allows unfree packages", async ({ page }) => {
    test.skip(isProd, "No unfree app has NixOS runtime");
    await page.goto(`${unfreePage}#deploy-bare-metal`);
    const modal = page.getByTestId("deploy-modal-container");
    await expect(modal).toBeVisible();
    await expect(modal).toContainText("forge.allowUnfree = true;");
    await expect(modal).toContainText("nixpkgs.config.allowUnfree = true;");
  });

  test("Run and Deploy modals of free app do not allow unfree packages", async ({ page }) => {
    await page.goto(`${freePage}#run-program`);
    const runModal = page.getByTestId("run-modal-container");
    await expect(runModal).toBeVisible();
    await expect(runModal).toContainText(`#apps.${TEST_APP_NAME}.program`);
    await expect(runModal).not.toContainText("unfree");

    await page.goto(`${freePage}#deploy-bare-metal`);
    const deployModal = page.getByTestId("deploy-modal-container");
    await expect(deployModal).toBeVisible();
    await expect(deployModal).not.toContainText("allowUnfree");
  });
});
