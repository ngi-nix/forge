import { expect, test } from "@playwright/test";
import { readFileSync } from "node:fs";
import {
  isProd,
  TEST_APP_NAME,
  TEST_PARAMETER,
  TEST_PARAMETER_APP_NAME,
  TEST_PARAMETER_ENUM,
  TEST_PARAMETER_FLAG,
  TEST_PARAMETER_HELP,
  TEST_PARAMETER_OPTION,
  TEST_PARAMETER_OPTION_FLAG,
  TEST_PARAMETER_VALUE,
  TEST_PARAMETER_VARIABLE,
} from "../constants";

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

  test("Container tab shows how to configure the services", async ({ page }) => {
    await page.goto(`./app/${TEST_PARAMETER_APP_NAME}#run-container`);

    const configure = page.getByTestId("run-container-configure");
    await configure.getByText("Configure services").click();
    await expect(configure).toContainText(TEST_PARAMETER);
    await expect(configure).toContainText(TEST_PARAMETER_HELP);
    await expect(configure).toContainText(".container.load");
    await expect(configure).not.toContainText(TEST_PARAMETER_FLAG);

    await configure.locator("forge-config-form").getByLabel(TEST_PARAMETER_VARIABLE, { exact: true }).fill(
      TEST_PARAMETER_VALUE,
    );
    await expect(configure).toContainText(TEST_PARAMETER_FLAG);
  });

  test("a changed command line option becomes its flag", async ({ page }) => {
    await page.goto(`./app/${TEST_PARAMETER_APP_NAME}#run-container`);

    const configure = page.getByTestId("run-container-configure");
    await configure.getByText("Configure services").click();
    const form = configure.locator("forge-config-form");
    // The command of the form is in the element after the form.
    const command = form.locator("xpath=following-sibling::*[1]");
    await expect(command).not.toContainText(TEST_PARAMETER_OPTION_FLAG);

    await form.getByLabel(TEST_PARAMETER_OPTION, { exact: true }).click();
    await expect(command).toContainText(TEST_PARAMETER_OPTION_FLAG);
  });

  test("the command mounts a changed configuration file", async ({ page, browserName }) => {
    // eslint-disable-next-line playwright/no-skipped-test
    test.skip(isProd, "Only the mock data has the file");
    await page.goto(`./app/${TEST_APP_NAME}#run-container`);

    const configure = page.getByTestId("run-container-configure");
    await configure.getByText("Configure services").click();
    const form = configure.locator("forge-config-form");
    // The command of the form is in the element after the form.
    const command = form.locator("xpath=following-sibling::*[1]");
    const download = form.getByRole("link", { name: "Download words.toml" });
    await expect(command).not.toContainText("words.toml:/config");
    await expect(download).toBeHidden();

    await form.getByLabel("First", { exact: true }).fill("new First");
    await expect(command).toContainText("-v ./words.toml:/config/words.toml:ro,z");
    await expect(download).toBeVisible();
    await expect(configure).toContainText("configModule.modules");
    await expect(configure).toContainText(`= lib.mkForce "new First";`);

    // eslint-disable-next-line playwright/no-conditional-in-test
    if (browserName !== "chromium") return;
    const [file] = await Promise.all([page.waitForEvent("download"), download.click()]);
    expect(file.suggestedFilename()).toBe("words.toml");
    const content = readFileSync(await file.path(), "utf8");
    expect(content).toContain(`first = "new First"`);
    expect(content).toContain(`[server]\nport = 8080`);
  });

  test("the options of a select in the configuration form are legible", async ({ page }) => {
    await page.goto(`./app/${TEST_PARAMETER_APP_NAME}#run-container`);

    const configure = page.getByTestId("run-container-configure");
    await configure.getByText("Configure services").click();
    const form = configure.locator("forge-config-form");
    await form.getByRole("combobox", { name: TEST_PARAMETER_ENUM }).click();
    const options = form.getByRole("option");
    await options.nth(1).hover();

    // The overlay of the active and of the hovered option has the color of the
    // text. An opaque overlay hides the text.
    for (const index of [0, 1]) {
      const opacity = await options.nth(index).locator(".v-list-item__overlay").evaluate((overlay) =>
        Number(getComputedStyle(overlay).opacity)
      );
      expect(opacity).toBeLessThan(0.5);
    }
  });

  test("the configuration form has the background of the modal in the dark theme", async ({ page }) => {
    await page.addInitScript(() => {
      localStorage.setItem("preferences", JSON.stringify({ theme: "dark" }));
    });
    await page.goto(`./app/${TEST_PARAMETER_APP_NAME}#run-container`);

    const configure = page.getByTestId("run-container-configure");
    await configure.getByText("Configure services").click();
    const form = configure.locator("forge-config-form");
    const background = (element: Element) => getComputedStyle(element).backgroundColor;
    await expect.poll(() => form.locator(".v-application").first().evaluate(background)).toBe("rgba(0, 0, 0, 0)");

    await form.getByRole("combobox", { name: TEST_PARAMETER_ENUM }).click();
    await expect.poll(() => form.getByRole("listbox").evaluate(background)).toBe("rgb(33, 37, 41)");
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
    await expect(modal.locator("pre:not(details pre)").last()).toContainText("nix shell");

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
    await expect(modal.locator("pre:not(details pre)").last()).toContainText("nix shell");
  });

  test("copy button works and copies the command", async ({ context, page, browserName }) => {
    // eslint-disable-next-line playwright/no-skipped-test
    test.skip(browserName !== "chromium", "Clipboard permissions only supported in Chromium");
    await context.grantPermissions(["clipboard-read", "clipboard-write"]);

    await page.goto(`${targetPage}#run-shell`);
    const modal = page.getByTestId("run-modal-container");
    await expect(modal).toBeVisible();

    const copyBtn = modal.locator("button.copy:not(details button)").last();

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
