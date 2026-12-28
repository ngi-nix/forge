import { expect, test } from "@playwright/test";
import { TEST_APP_NAME } from "../constants";

test.describe("App Details Page", () => {
  const targetApp = TEST_APP_NAME;

  test.beforeEach(async ({ page }) => {
    await page.goto(`./app/${targetApp}`);
  });

  test("shows app title and description", async ({ page }) => {
    await expect(page.getByTestId("app-title")).toBeVisible();
    await expect(page.getByTestId("app-description")).toBeVisible();
  });

  test("shows resources section with links", async ({ page }) => {
    const resources = page.locator("#resources");
    await expect(resources).toBeVisible();

    const links = resources.locator("a");
    await expect(await links.count()).toBeGreaterThan(0);

    const recipeLink = resources.locator("a", { hasText: /Forge Recipe/i });
    await expect(recipeLink).toBeVisible();
    await expect(recipeLink).toHaveAttribute("href", new RegExp(`blob/.*/recipes/apps/${TEST_APP_NAME}/recipe.nix`));
  });

  test("shows screenshots with captions and links to the full images", async ({ page }) => {
    // mock-test in mock data has two screenshots
    const screenshots = page.getByTestId("app-screenshots");
    await expect(screenshots).toBeVisible();
    await expect(screenshots.locator("figcaption")).toHaveText(["Mock screenshot.", "Second mock screenshot."]);
    const path = `resources/apps/${TEST_APP_NAME}/screenshots`;
    for (const index of [0, 1]) {
      await expect(screenshots.locator("a").nth(index)).toHaveAttribute("href", `${path}/${index}.webp`);
      await expect(screenshots.locator("img").nth(index)).toHaveAttribute("src", `${path}/${index}-thumb.webp`);
    }
    await expect(screenshots.locator("img").first()).toHaveAttribute("alt", "Mock screenshot.");
  });

  test("reserves a placeholder box before screenshots load and uses natural aspect ratio once loaded", async ({ page }) => {
    let releaseImages!: () => void;
    const imagesHeld = new Promise<void>((resolve) => {
      releaseImages = resolve;
    });
    const svg =
      `<svg xmlns="http://www.w3.org/2000/svg" width="100" height="200"><rect width="100" height="200" fill="#0d6efd"/></svg>`;

    await page.route("**/screenshots/*-thumb.webp", async (route) => {
      await imagesHeld;
      await route.fulfill({ status: 200, contentType: "image/svg+xml", body: svg });
    });

    await page.goto(`./app/${targetApp}`);
    const firstImg = page.getByTestId("app-screenshots").locator("img").first();
    await expect(firstImg).toBeVisible();

    const loadingBox = await firstImg.boundingBox();
    expect(loadingBox).not.toBeNull();
    expect(loadingBox!.height).toBe(240);
    expect(loadingBox!.width).toBeGreaterThanOrEqual(200);

    releaseImages();

    await expect.poll(async () => (await firstImg.boundingBox())?.width).toBe(121);
    const loadedBox = await firstImg.boundingBox();
    expect(loadedBox).not.toBeNull();
    expect(loadedBox!.height).toBe(240);
  });

  test("makes each screenshot as wide as its image", async ({ page }) => {
    const row = page.getByTestId("app-screenshots");
    // The mock screenshots are empty files. Make each image narrower than its caption.
    const widths = await row.evaluate((element) =>
      Array.from(element.querySelectorAll("figure"), (figure) => {
        figure.querySelector("img")!.style.width = "40px";
        return [figure.getBoundingClientRect().width, figure.querySelector("img")!.getBoundingClientRect().width];
      })
    );
    expect(widths.length).toBeGreaterThan(0);
    for (const [figure, image] of widths) expect(figure).toBe(image);
  });

  test("shows buttons that scroll the screenshots", async ({ page }) => {
    const row = page.getByTestId("app-screenshots");
    const rowId = await row.getAttribute("id");
    // The mock screenshots are empty files. Make each one as wide as the row, thus the row can scroll.
    await row.evaluate((element) =>
      element.querySelectorAll("figure").forEach((figure) => {
        figure.style.minWidth = `${element.clientWidth}px`;
      })
    );
    const scrollLeft = () => row.evaluate((element) => element.scrollLeft);
    const next = page.getByRole("button", { name: "Show the next screenshots" });
    const previous = page.getByRole("button", { name: "Show the previous screenshots" });
    for (const button of [previous, next]) {
      await expect(button).toBeVisible();
      await expect(button).toHaveAttribute("aria-controls", rowId!);
    }
    await next.click();
    await expect.poll(scrollLeft).toBeGreaterThan(0);
    await previous.click();
    await expect.poll(scrollLeft).toBe(0);
  });

  test("shows a screenshot in full size and the next and previous screenshots", async ({ page }) => {
    const path = `resources/apps/${TEST_APP_NAME}/screenshots`;
    const modal = page.getByTestId("screenshot-modal");
    const position = page.getByTestId("screenshot-modal-position");
    await page.getByTestId("app-screenshots").locator("a").first().click();
    await expect(modal).toBeVisible();
    await expect(page).toHaveURL(/#screenshot-1$/);
    await expect(position).toHaveText("1 / 2");
    await expect(modal.locator("img")).toHaveAttribute("src", `${path}/0.webp`);
    await expect(modal).toContainText("Mock screenshot.");

    await modal.getByRole("button", { name: "Show the next screenshot" }).click();
    await expect(position).toHaveText("2 / 2");
    await expect(modal.locator("img")).toHaveAttribute("src", `${path}/1.webp`);
    await expect(page).toHaveURL(/#screenshot-2$/);
    // The screenshots wrap around.
    await page.keyboard.press("ArrowRight");
    await expect(position).toHaveText("1 / 2");
    await page.keyboard.press("ArrowLeft");
    await expect(position).toHaveText("2 / 2");

    await page.keyboard.press("Escape");
    await expect(modal).toBeHidden();

    await page.goto(`./app/${TEST_APP_NAME}#screenshot-2`);
    await expect(position).toHaveText("2 / 2");
    await modal.getByRole("button", { name: "Close" }).click();
    await expect(modal).toBeHidden();
  });

  test("ignores a screenshot URL without a screenshot", async ({ page }) => {
    // mock-test in mock data has two screenshots
    const modal = page.getByTestId("screenshot-modal");
    await page.goto(`./app/${TEST_APP_NAME}#screenshot-9`);
    await expect(page.getByTestId("app-title")).toBeVisible();
    await expect(modal).toBeHidden();
    // The arrow keys do not show a screenshot.
    await page.keyboard.press("ArrowRight");
    await expect(modal).toBeHidden();
    // The page continues to work.
    await page.getByTestId("app-screenshots").locator("a").first().click();
    await expect(page.getByTestId("screenshot-modal-position")).toHaveText("1 / 2");
  });

  test("keeps the screenshot modal buttons at the same position for each image width", async ({ page }) => {
    const modal = page.getByTestId("screenshot-modal");
    await page.getByTestId("app-screenshots").locator("a").first().click();
    // The mock screenshots are empty files. Give the image different widths.
    const positions = await modal.evaluate((element) =>
      ["100px", "300px"].map((width) => {
        element.querySelector("img")!.style.width = width;
        return Array.from(
          element.querySelectorAll(".screenshot-modal-nav"),
          (button) => button.getBoundingClientRect().x,
        );
      })
    );
    expect(positions[0]).toHaveLength(2);
    expect(positions[1]).toEqual(positions[0]);
  });

  test("shows NGI grants section if available", async ({ page }) => {
    // mock-test in mock data has grants
    const grants = page.locator("#grants");
    await expect(grants).toBeVisible();
    await expect(grants).toContainText(/NGI Grants/i);
  });

  test("navigation via resources anchor link", async ({ page }) => {
    const resourcesAnchor = page.locator("#resources .anchor-link");
    await resourcesAnchor.click();
    await expect(page).toHaveURL(new RegExp(`#resources$`));
  });

  test("shows tooltips for Run and Deploy buttons on hover", async ({ page }) => {
    const runBtn = page.getByTestId("app-run-button");
    await expect(runBtn).toBeVisible();

    const runTooltip = page.getByTestId("app-run-tooltip");
    await expect(runTooltip).toBeHidden();

    await runBtn.hover();
    await expect(runTooltip).toBeVisible();
    await expect(runTooltip).toHaveText("Instructions to try the app locally without permanent installation");

    const deployBtn = page.getByTestId("app-deploy-button");
    if (await deployBtn.isVisible()) {
      const deployTooltip = page.getByTestId("app-deploy-tooltip");
      await expect(deployTooltip).toBeHidden();

      await deployBtn.hover();
      await expect(deployTooltip).toBeVisible();
      await expect(deployTooltip).toHaveText("Instructions to deploy the app to a remote machine");
    }
  });

  test("tooltips are positioned correctly above buttons and within viewport bounds", async ({ page }) => {
    const runBtn = page.getByTestId("app-run-button");
    await expect(runBtn).toBeVisible();

    await runBtn.hover();
    const runTooltip = page.getByTestId("app-run-tooltip");
    await expect(runTooltip).toBeVisible();

    const runBox = await runTooltip.boundingBox();
    const runBtnBox = await runBtn.boundingBox();
    const viewport = page.viewportSize();

    expect(runBox).not.toBeNull();
    expect(runBtnBox).not.toBeNull();
    expect(viewport).not.toBeNull();

    // Check it is above the button
    expect(runBox!.y + runBox!.height).toBeLessThanOrEqual(runBtnBox!.y);
    expect(runBox!.y).toBeGreaterThanOrEqual(0);

    // Check horizontal bounds
    expect(runBox!.x).toBeGreaterThanOrEqual(0);
    expect(runBox!.x + runBox!.width).toBeLessThanOrEqual(viewport!.width);

    const deployBtn = page.getByTestId("app-deploy-button");
    if (await deployBtn.isVisible()) {
      await deployBtn.hover();
      const deployTooltip = page.getByTestId("app-deploy-tooltip");
      await expect(deployTooltip).toBeVisible();

      const deployBox = await deployTooltip.boundingBox();
      const deployBtnBox = await deployBtn.boundingBox();

      expect(deployBox).not.toBeNull();
      expect(deployBtnBox).not.toBeNull();

      expect(deployBox!.y + deployBox!.height).toBeLessThanOrEqual(deployBtnBox!.y);
      expect(deployBox!.y).toBeGreaterThanOrEqual(0);

      expect(deployBox!.x).toBeGreaterThanOrEqual(0);
      expect(deployBox!.x + deployBox!.width).toBeLessThanOrEqual(viewport!.width);
    }
  });
});
