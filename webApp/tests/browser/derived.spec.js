import { test, expect } from "@playwright/test";
import { readFileSync } from "node:fs";
const fixtures = JSON.parse(
  readFileSync(
    new URL("../../../test-vectors/bip85-guided.json", import.meta.url),
  ),
);
async function open(page) {
  await page.goto("/#mnemonic");
  await page
    .getByLabel("Or paste a complete mnemonic")
    .fill(fixtures.parentMnemonic);
  await page
    .getByRole("button", { name: "Use these words", exact: true })
    .click();
  await page
    .getByRole("button", { name: "Import mnemonic", exact: true })
    .click();
  await page.goto("/#derived");
}
async function reserve(page, name) {
  await page.getByLabel("Wallet name", { exact: true }).fill(name);
  await page.getByLabel("Recovery destination version", { exact: true }).fill("8.0.4");
  await page
    .getByRole("button", { name: "Review recovery", exact: true })
    .click();
  await page
    .getByRole("button", { name: "Reserve derived wallet", exact: true })
    .click();
  await expect(page.getByRole("heading", { name, exact: true })).toBeVisible();
}
for (const theme of ["light", "dark"])
  test(`guided BIP85 recreate, compare, export and restart in ${theme}`, async ({
    page,
  }, info) => {
    await page.emulateMedia({ colorScheme: theme });
    await open(page);
    await reserve(page, "Viagem");
    await page
      .getByRole("button", { name: "Reveal child phrase", exact: true })
      .click();
    await expect(
      page.getByText(fixtures.cases[0].mnemonic, { exact: true }),
    ).toBeVisible();
    await page
      .getByRole("button", { name: "Hide child phrase", exact: true })
      .click();
    await expect(
      page.getByText(fixtures.cases[0].mnemonic, { exact: true }),
    ).toHaveCount(0);
    for (let i = 0; i < 3; i++)
      await page
        .getByLabel(`BlueWallet receive address ${i}`, { exact: true })
        .fill(fixtures.cases[0].references[i]);
    await page
      .getByRole("button", { name: "Compare three addresses", exact: true })
      .click();
    await expect(page.getByRole("status").last()).toContainText(
      "References checked",
    );
    const resultDownload = page.waitForEvent("download");
    await page.getByRole("button", {name:"Export rehearsal result",exact:true}).click();
    const result = JSON.parse(readFileSync(await(await resultDownload).path()));
    expect(result.destination).toBe("BlueWallet");expect(result.consumerVersion).toBe("8.0.4");expect(result.references).toEqual(fixtures.cases[0].references);
    const d = page.waitForEvent("download");
    await page
      .getByRole("button", {
        name: "Export derived wallet metadata",
        exact: true,
      })
      .click();
    const path = await (await d).path();
    expect(
      await page.evaluate(() => JSON.stringify(localStorage)),
    ).not.toContain(fixtures.cases[0].mnemonic);
    await page.reload();
    await open(page);
    await page
      .getByRole("button", { name: "Recreate · Viagem · #0", exact: true })
      .click();
    await page
      .getByRole("button", { name: "Reveal child phrase", exact: true })
      .click();
    await expect(
      page.getByText(fixtures.cases[0].mnemonic, { exact: true }),
    ).toBeVisible();
    await page
      .getByRole("button", { name: "Hide child phrase", exact: true })
      .click();
    await page.evaluate(() => localStorage.clear());
    await page.reload();
    await open(page);
    await page
      .getByLabel("Restore derived wallet metadata", { exact: true })
      .setInputFiles(path);
    await expect(
      page.getByRole("button", { name: "Recreate · Viagem · #0", exact: true }),
    ).toBeVisible();
    await reserve(page, "Second");
    await expect(
      page.getByRole("button", { name: "Recreate · Second · #1", exact: true }),
    ).toBeVisible();
    expect(
      await page.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    ).toBe(true);
    await page.locator("h1").click();
    await page.screenshot({
      path: `screenshots/${info.project.name}-bip85-${theme}.png`,
      fullPage: true,
    });
  });
test("BIP85 cross-tab reservations serialize; corruption blocks creation", async ({
  page,
  context,
}) => {
  await open(page);
  const other = await context.newPage();
  await open(other);
  await Promise.all([reserve(page, "A"), reserve(other, "B")]);
  const doc = await page.evaluate(() =>
    JSON.parse(
      localStorage.getItem(
        Object.keys(localStorage).find((k) =>
          k.startsWith("walletmanager-bip85-v1-"),
        ),
      ),
    ),
  );
  expect(doc.records.map((r) => r.index)).toEqual([0, 1]);
  await page.evaluate(() =>
    localStorage.setItem(
      Object.keys(localStorage).find((k) =>
        k.startsWith("walletmanager-bip85-v1-"),
      ),
      "{",
    ),
  );
  await page.reload();
  await open(page);
  await expect(page.getByRole("alert")).toContainText("Creation blocked");
  await expect(
    page.getByRole("button", { name: "Review recovery", exact: true }),
  ).toHaveCount(0);
});

test("child secrets and QR close when backgrounded", async ({ page }) => {
  await open(page);
  await reserve(page, "Public secret visibility test");
  await page
    .getByRole("button", { name: "Reveal child phrase", exact: true })
    .click();
  await page
    .getByRole("button", { name: "Show child phrase QR", exact: true })
    .click();
  await expect(page.getByRole("dialog")).toBeVisible();
  await page.evaluate(() => {
    Object.defineProperty(document, "hidden", {
      value: true,
      configurable: true,
    });
    document.dispatchEvent(new Event("visibilitychange"));
  });
  await expect(page.getByRole("dialog")).not.toBeVisible();
  await expect(
    page.getByText(fixtures.cases[0].mnemonic, { exact: true }),
  ).toHaveCount(0);
});

test("testnet is explicitly a generic destination profile", async ({
  page,
}) => {
  await open(page);
  await page.getByRole("switch", { name: "Use testnet", exact: true }).click();
  await reserve(page, "Public testnet");
  await expect(page.locator(".recovery-card")).toContainText("Testnet");
  await expect(page.locator(".recovery-card")).toContainText(
    "generic-bip39-bip84-en12-v1",
  );
  await page
    .getByRole("button", { name: "Reveal child phrase", exact: true })
    .click();
  await expect(
    page.getByText(fixtures.cases[0].mnemonic, { exact: true }),
  ).toBeVisible();
});
