import { expect, test } from "@playwright/test";
import { TEST_APP_NAME } from "../constants";

/* We have hidden cards to occupy space in the UI, so filter only visible cards */
async function getVisibleAppResultsCount(page) {
  let count = 0;
  for (const el of await page.getByTestId("app-result").all()) {
    if (await el.isVisible()) count++;
  }
  return count;
}

test.describe("App Types Filtering", () => {
  test("can filter apps by type using dropdown", async ({ page }) => {
    await page.goto("./apps");
    await expect(page.getByTestId("app-result").first()).toBeVisible();

    const dropdownButton = page.getByTestId("type-dropdown-button");
    await expect(dropdownButton).toHaveText("Type: All");

    const initialResultsCount = await getVisibleAppResultsCount(page);

    await dropdownButton.click();
    await page.getByTestId("type-filter-cli").click();
    await expect(page).toHaveURL(/[?&]t=cli/);
    await expect(dropdownButton).toContainText("Type: CLI Applications");

    expect(await getVisibleAppResultsCount(page)).toBeGreaterThan(0);
    // CLI applications supply only a shell runtime
    for (const el of await page.getByTestId("app-result").all()) {
      if (await el.isVisible()) {
        await expect(el.getByText("shell", { exact: true })).toBeVisible();
        await expect(el.getByText("program", { exact: true })).toHaveCount(0);
      }
    }

    // The clear button shows on hover
    await dropdownButton.hover();
    const clearButton = page.getByTestId("clear-type-button");
    await expect(clearButton).toBeVisible();
    await clearButton.click();
    await expect(page).not.toHaveURL(/[?&]t=/);
    await expect(dropdownButton).toHaveText("Type: All");
    expect(await getVisibleAppResultsCount(page)).toEqual(initialResultsCount);
  });

  test("changing type while searching filters all matching apps", async ({ page }) => {
    await page.goto("./apps");
    await expect(page.getByTestId("app-result").first()).toBeVisible();

    const searchInput = page.getByTestId("main-search-bar");
    await searchInput.fill("mock");
    await page.waitForTimeout(500);
    const searchResultsCount = await getVisibleAppResultsCount(page);

    const dropdownButton = page.getByTestId("type-dropdown-button");
    await dropdownButton.click();
    await page.getByTestId("type-filter-cli").click();
    await expect(dropdownButton).toContainText("Type: CLI Applications");
    const cliResultsCount = await getVisibleAppResultsCount(page);

    await dropdownButton.click();
    await page.getByTestId("type-filter-desktop").click();
    await expect(dropdownButton).toContainText("Type: Desktop Applications");
    // Desktop and CLI applications don't overlap
    expect(cliResultsCount + (await getVisibleAppResultsCount(page))).toBeLessThanOrEqual(searchResultsCount);
    for (const el of await page.getByTestId("app-result").all()) {
      if (await el.isVisible()) await expect(el.getByText("program", { exact: true })).toBeVisible();
    }

    await dropdownButton.click();
    await page.getByTestId("type-filter-all").click();
    await expect(dropdownButton).toHaveText("Type: All");
    expect(await getVisibleAppResultsCount(page)).toEqual(searchResultsCount);
  });

  test("Escape key closes the type dropdown", async ({ page }) => {
    await page.goto("./apps");
    await page.getByTestId("type-dropdown-button").click();
    await expect(page.getByTestId("type-filter-all")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(page.getByTestId("type-filter-all")).toBeHidden();
  });

  test("runtime on app page links to apps filtered by its type", async ({ page }) => {
    await page.goto(`./app/${TEST_APP_NAME}`);
    const runtimeLink = page.locator("[data-testid^='runtime-link-']").first();
    await expect(runtimeLink).toBeVisible();

    await runtimeLink.click();
    await expect(page).toHaveURL(/\/apps\?.*t=(desktop|cli|service)/);
    await expect(page.getByTestId("type-dropdown-button")).not.toHaveText("Type: All");
    expect(await getVisibleAppResultsCount(page)).toBeGreaterThan(0);
  });
});
