import { test, expect } from '@playwright/test';
const words = 'abandon '.repeat(11) + 'about';
const first = 'bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu';
async function open(page) {
  await page.goto('/#mnemonic');
  await page.getByLabel('Or paste a complete mnemonic').fill(words);
  await page.getByRole('button', { name: 'Use these words', exact: true }).click();
  await page.getByRole('button', { name: 'Import mnemonic', exact: true }).click();
  await page.getByRole('link', { name: 'Open accounts', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Bitcoin accounts', exact: true })).toBeVisible();
}
async function create(page) {
  await page.getByRole('button', { name: 'New account', exact: true }).click();
  await page.getByLabel('Account name', { exact: true }).fill('Freelas');
  await page.getByRole('button', { name: 'Create account', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Freelas', exact: true })).toBeVisible();
}
async function issue(page, label) {
  await page.getByRole('button', { name: 'New receive address', exact: true }).click();
  await page.getByLabel('Label (optional)', { exact: true }).fill(label);
  await page.getByRole('button', { name: 'Generate address', exact: true }).click();
  await expect(page.locator('#account-editor code')).toBeVisible();
  return page.locator('#account-editor code').innerText();
}
for (const theme of ['light', 'dark']) test(`Freelas recovery, public QR, reload and metadata export in ${theme}`, async ({ page }, info) => {
  await page.emulateMedia({ colorScheme: theme });
  await open(page); await create(page);
  expect(await issue(page, 'Invoice 1')).toBe(first);
  await page.getByRole('button', { name: 'Show QR', exact: true }).click();
  await expect(page.getByRole('dialog')).toBeVisible();
  await expect(page.locator('#qr-title')).toHaveText('Public receive address');
  await page.getByRole('button', { name: 'Close', exact: true }).click();
  const second = await issue(page, 'Invoice 2'); expect(second).not.toBe(first);
  await page.reload();
  await expect(page.getByText('Start with your mnemonic')).toBeVisible();
  await open(page); const third = await issue(page, 'Invoice 3'); expect([first, second]).not.toContain(third);
  await page.getByRole('button', { name: 'Recovery card', exact: true }).click();
  await expect(page.locator('.recovery-card')).toContainText('Next receive index: 3');
  await expect(page.locator('.recovery-card')).not.toContainText('abandon');
  await page.getByLabel('Address from the other wallet', { exact: true }).fill(second);
  await page.getByRole('button', { name: 'Compare address', exact: true }).click();
  await expect(page.getByRole('status').last()).toContainText('Does not match');
  await page.getByLabel('Address from the other wallet', { exact: true }).fill(first);
  await page.getByRole('button', { name: 'Compare address', exact: true }).click();
  await expect(page.getByText('Reference address matches.', { exact: true })).toBeVisible();
  const download = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Export account metadata', exact: true }).click();
  const file = await download; const path = await file.path();
  await page.evaluate(() => localStorage.clear());
  await page.reload(); await open(page);
  await expect(page.getByRole('heading', { name: 'Freelas', exact: true })).toHaveCount(0);
  await page.getByLabel('Restore account metadata', { exact: true }).setInputFiles(path);
  await page.getByRole('button',{name:'Confirm metadata import',exact:true}).click();
  await expect(page.getByRole('heading', { name: 'Freelas', exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Recovery card', exact: true }).click();
  await expect(page.locator('.recovery-card')).toContainText('Next receive index: 3');
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  await page.screenshot({ path: `screenshots/${info.project.name}-accounts-${theme}.png`, fullPage: true });
});
test('cross-tab allocation is serialized and corrupt metadata blocks creation', async ({ page, context }) => {
  await open(page); await create(page);
  const other = await context.newPage(); await open(other);
  const results = await Promise.all([issue(page, 'Tab A'), issue(other, 'Tab B')]);
  expect(new Set(results).size).toBe(2);
  await page.evaluate(() => { const key = Object.keys(localStorage).find(key => key.startsWith('walletmanager-accounts-v1-')); localStorage.setItem(key, '{'); });
  await page.reload(); await open(page);
  await expect(page.getByRole('alert')).not.toBeEmpty();
  await expect(page.getByRole('button', { name: 'New account', exact: true })).toHaveCount(0);
});
