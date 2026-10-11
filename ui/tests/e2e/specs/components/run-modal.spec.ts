import { expect, test } from "@playwright/test";
import { TEST_APP_NAME } from "../constants";

test.describe("Run Modal and Hash State", () => {
  const targetPage = `./app/${TEST_APP_NAME}`;

  test("clicking Run opens modal and updates URL to #run", async ({ page }) => {
    await page.goto(targetPage);
    await page.getByTestId("app-run-button").click();

    await expect(page.getByTestId("run-modal-container")).toBeVisible();
    expect(page.url()).toContain("#run");
  });

  test("direct visit to #run opens the modal", async ({ page }) => {
    await page.goto(`${targetPage}#run`);
    await expect(page.getByTestId("run-modal-container")).toBeVisible();
  });

  test("direct visit to #run-shell opens modal with Shell tab active", async ({ page }) => {
    await page.goto(`${targetPage}#run-shell`);
    await expect(page.getByTestId("run-modal-container")).toBeVisible();

    const shellTab = page.getByRole("tab", { name: /shell/i });
    await expect(shellTab).toHaveClass(/active/);
  });

  test("modal closes via Escape, close button, and backdrop click", async ({ page }) => {
    const modal = page.getByTestId("run-modal-container");

    await page.goto(`${targetPage}#run`);
    await expect(modal).toBeVisible();
    await page.getByTestId("close-modal-button").click();
    await expect(modal).toBeHidden();
    expect(page.url()).not.toContain("#run");

    await page.goto(`${targetPage}#run`);
    await expect(modal).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(modal).toBeHidden();

    await page.goto(`${targetPage}#run`);
    await expect(modal).toBeVisible();
    await page.mouse.click(1, 1);
    await expect(modal).toBeHidden();
  });

  test("shows flake commands and no traditional switcher", async ({ page }) => {
    await page.goto(`${targetPage}#run-shell`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();

    // Verify Flakes command is shown
    await expect(modal.locator("pre").last()).toContainText("nix shell");

    // Verify there is no Flakes/Traditional switcher
    await expect(modal.getByRole("button", { name: /flakes/i })).toHaveCount(0);
    await expect(modal.getByRole("button", { name: /traditional/i })).toHaveCount(0);
  });

  test("handles existing preferences with install key in localStorage without crashing", async ({ page }) => {
    // Seed localStorage with legacy preferences before navigation
    await page.addInitScript(() => {
      localStorage.setItem(
        "preferences",
        JSON.stringify({ install: "nix_traditional", theme: "dark", sort: "random" }),
      );
    });

    await page.goto(`${targetPage}#run-shell`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();

    // Verify app runs, decodes preferences without crash, and shows flake commands
    await expect(modal.locator("pre").last()).toContainText("nix shell");
  });

  test("NixOS image variant selection changes the command and is remembered on page reload", async ({ page }) => {
    await page.goto(`${targetPage}#run-nixos`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();

    const buildImage = modal.getByTestId("run-nixos-build-image");
    const variantSelect = modal.getByTestId("run-nixos-image-variant");

    await buildImage.locator("summary").click();
    await expect(variantSelect).toHaveValue("qemu");
    await expect(buildImage.locator("pre")).toContainText(`apps.${TEST_APP_NAME}.images.qemu`);

    await variantSelect.selectOption("iso");
    await expect(buildImage.locator("pre")).toContainText(`apps.${TEST_APP_NAME}.images.iso`);
    await expect(modal).toBeVisible();

    await page.reload();

    await expect(modal).toBeVisible();
    await buildImage.locator("summary").click();
    await expect(variantSelect).toHaveValue("iso");
    await expect(buildImage.locator("pre")).toContainText(`apps.${TEST_APP_NAME}.images.iso`);
  });

  test("copy button works and copies the command", async ({ context, page, browserName }) => {
    // eslint-disable-next-line playwright/no-skipped-test
    test.skip(browserName !== "chromium", "Clipboard permissions only supported in Chromium");
    await context.grantPermissions(["clipboard-read", "clipboard-write"]);

    await page.goto(`${targetPage}#run-shell`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();

    const copyBtn = modal.locator("button.copy").last();

    await copyBtn.click();
    await expect(copyBtn).toHaveClass(/active/);

    await expect(async () => {
      const clipboardText = await page.evaluate(() => navigator.clipboard.readText());
      expect(clipboardText).toMatch("nix shell");
    }).toPass();
  });

  for (const runtime of ["program", "shell", "container", "nixos"]) {
    test(`docs link of ${runtime} runtime points to its section`, async ({ page }) => {
      await page.goto(`${targetPage}#run-${runtime}`);
      const modal = page.getByTestId("run-modal-container");
      await expect(modal).toBeVisible();

      await expect(modal.locator(`#run-${runtime}`)).toHaveClass(/active/);
      await expect(modal.getByRole("link", { name: "Docs" })).toHaveAttribute(
        "href",
        `docs/manuals/contributor/how_to/app_recipe.html#${runtime}-runtime`,
      );
    });
  }
});
