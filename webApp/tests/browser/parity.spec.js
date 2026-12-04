import { createRequire } from 'node:module';
import { PNG } from 'pngjs';
const { RGBLuminanceSource, HybridBinarizer, BinaryBitmap, QRCodeReader } = createRequire(import.meta.url)('@zxing/library');
import { test, expect } from '@playwright/test';
import QRCode from 'qrcode';
const mnemonic = `${'abandon '.repeat(11)}about`;
async function navigate(page, name) {
  const menu = page.getByRole('button', {name:'Open navigation'});
  if (await menu.isVisible()) await menu.click();
  await page.locator('nav').getByRole('link', {name, exact:true}).click();
  await expect(page.locator('main h1')).toHaveText(name);
  if (await menu.isVisible()) await expect(page.locator('#drawer')).not.toBeVisible();
}
async function importWallet(page, standard = false) {
  await page.goto('/');
  await page.getByLabel('Or paste a complete mnemonic').fill(mnemonic);
  await page.getByRole('button', {name:'Use these words'}).click();
  if (standard) { await page.getByText('Advanced derivation and legacy recovery', {exact:true}).click(); await page.getByLabel('Seed derivation', {exact:true}).selectOption('bip39'); }
  await page.getByRole('button', {name:'Import mnemonic', exact:true}).click();
  await expect(page.getByLabel('Mnemonic language', {exact:true})).toBeDisabled();
}
test('Material 3 import, network switch, root QR, navigation and clear', async ({page}, testInfo) => {
  await importWallet(page);
  await expect(page.locator('md-filled-button#import')).toBeVisible();
  await navigate(page, 'HD Wallet');
  await page.getByText('HD Wallet Root Key', {exact:true}).click();
  await expect(page.locator('#keys > .key code').first()).toContainText('xpub');
  await page.getByRole('button', {name:'Show public key QR', exact:true}).click();
  await expect(page.getByRole('dialog')).toBeVisible();
  await expect(page.locator('dialog canvas')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.getByRole('dialog')).not.toBeVisible();
  await page.getByRole('switch', {name:'Use testnet'}).click();
  await page.getByText('HD Wallet Root Key', {exact:true}).click();
  await expect(page.locator('#keys > .key code').first()).toContainText('tpub');
  await page.getByLabel('Accounts to Generate', {exact:true}).fill('2');
  await page.getByRole('button', {name:'Generate accounts'}).click();
  await expect(page.locator('#results > details')).toHaveCount(2);
  await page.getByRole('button', {name:'Clear wallet', exact:true}).click();
  await expect(page.getByText('Start with your mnemonic')).toBeVisible();
  await navigate(page, 'Enter Mnemonic');
  await expect(page.getByText('0 / 24 words')).toBeVisible();
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  await page.screenshot({path:`screenshots/${testInfo.project.name}.png`, fullPage:true, animations:'disabled'});
});
test('repeated words, removal, invalid checksum and reload clearing', async ({page}) => {
  await page.goto('/');
  for (let i = 0; i < 2; i++) {
    await page.getByLabel('Add a word', {exact:true}).fill('abandon');
    await page.getByRole('button', {name:'Add', exact:true}).click();
  }
  await expect(page.getByText('2 / 24 words')).toBeVisible();
  await page.getByRole('button', {name:'Remove word 1: abandon'}).click();
  await expect(page.getByText('1 / 24 words')).toBeVisible();
  await page.getByLabel('Or paste a complete mnemonic').fill('abandon '.repeat(12));
  await page.getByRole('button', {name:'Use these words'}).click();
  await expect(page.getByRole('button', {name:'Import mnemonic', exact:true})).toBeDisabled();
  await page.getByLabel('Or paste a complete mnemonic').fill(mnemonic);
  await page.getByRole('button', {name:'Use these words'}).click();
  await page.getByRole('button', {name:'Import mnemonic', exact:true}).click();
  await page.reload();
  await expect(page.getByText('0 / 24 words')).toBeVisible();
  expect(await page.evaluate(() => [localStorage.length, sessionStorage.length])).toEqual([0,0]);
});
test('standard BIP44/BIP49/BIP84 accounts, change, batches and BIP141', async ({page}, testInfo) => {
  await importWallet(page, true);
  for (const [route, address, prefix] of [
    ['Accounts', '1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA', 'xpub'],
    ['P2WPKH Accounts', 'bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu', 'zpub'],
    ['P2WPKH-nested-in-P2SH Accounts', '37VucYSaXLCAsxYyAPfbSi9eh4iEcbShgf', 'ypub']
  ]) {
    await navigate(page, route);
    await page.getByLabel('Address count', {exact:true}).fill('2');
    await page.getByRole('button', {name:'Generate addresses'}).click();
    await expect(page.locator('#results > .key').filter({has: page.getByRole('heading', {name:'Account public key', exact:true})}).locator('code')).toContainText(prefix);
    await expect(page.getByText(address, {exact:true})).toBeVisible();
    await expect(page.locator('#results > .derived-card')).toHaveCount(2);
  }
  await navigate(page, 'P2WPKH Accounts');
  await page.getByLabel('Address chain').selectOption('1');
  await page.getByLabel('Address count', {exact:true}).fill('1');
  await page.getByRole('button', {name:'Generate addresses'}).click();
  await expect(page.getByText('bc1q8c6fshw2dlwun7ekn9qwf37cu2rn755upcp6el', {exact:true})).toBeVisible();
  await navigate(page, 'SegWit Keys');
  await page.getByRole('button', {name:'Derive SegWit key'}).click();
  await expect(page.getByText('bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu', {exact:true})).toBeVisible();
  await expect(page.getByText('Nested scriptPubKey', {exact:true})).toBeVisible();
  await expect(page.getByText('Nested scriptSig', {exact:true})).toBeVisible();
  await page.screenshot({path:`screenshots/${testInfo.project.name}-bip141.png`, fullPage:true});
  await page.getByLabel('Derivation path', {exact:true}).fill('m/2147483648');
  await page.getByRole('button', {name:'Derive SegWit key'}).click();
  await expect(page.getByRole('alert')).toContainText('Path index');
  await expect(page.locator('#results code')).toHaveCount(0);
});
test('BIP85 child mnemonic, Standard/Compact SeedQR display and clear', async ({page}, testInfo) => {
  await importWallet(page, true);
  await navigate(page, 'Derived wallet (BIP85)');
  await page.getByRole('button', {name:'Generate child mnemonic'}).click();
  await expect(page.locator('#results code').first()).toContainText("m/83696968'/39'/0'/12'/0'");
  await expect(page.locator('#results code').nth(1)).toHaveText(/^(\S+\s){11}\S+$/);
  const first = await page.locator('#results code').nth(1).textContent();
  await page.getByLabel('Child index', {exact:true}).fill('1');
  await page.getByRole('button', {name:'Generate child mnemonic'}).click();
  await expect(page.locator('#results code').nth(1)).not.toHaveText(first);
  await expect(page.locator('#child-length option')).toHaveCount(5);
  await page.screenshot({path:`screenshots/${testInfo.project.name}-bip85.png`, fullPage:true});
  await navigate(page, 'SeedQR Creation');
  for (const format of ['standard', 'compact']) {
    await page.getByLabel('SeedQR format').selectOption(format);
    await page.getByRole('button', {name:'Show SeedQR', exact:true}).click();
    await expect(page.getByRole('dialog')).toBeVisible();
    await expect(page.locator('dialog canvas')).toBeVisible();
    await page.getByRole('button', {name:'Close', exact:true}).click();
  }
  await page.getByRole('button', {name:'Clear wallet', exact:true}).click();
  await expect(page.getByText('Start with your mnemonic')).toBeVisible();
});
test('QR images decode Standard and Compact binary payloads; invalid data and permission denial', async ({page}) => {
  await page.goto('/');
  await navigate(page, 'Scan QR-Code');
  await page.getByLabel('Or paste mnemonic / Standard SeedQR data').fill('not a mnemonic');
  await page.getByRole('button', {name:'Review QR data'}).click();
  await expect(page.getByRole('alert')).toContainText('QR must contain');
  await page.evaluate(() => { navigator.mediaDevices.getUserMedia = async () => { throw new DOMException('Denied', 'NotAllowedError'); }; });
  await page.getByRole('button', {name:'Start camera', exact:true}).click();
  await expect(page.getByRole('alert')).toContainText('permission was denied');
  for (const payload of ['0000'.repeat(11)+'0003', [{data:new Uint8Array(16), mode:'byte'}]]) {
    await page.getByLabel('QR image', {exact:true}).setInputFiles({name:'public-vector.png', mimeType:'image/png', buffer:await QRCode.toBuffer(payload, {width:400, margin:4})});
    await expect(page.getByRole('heading', {name:'Enter Mnemonic', exact:true})).toBeVisible();
    await expect(page.getByText('12 / 24 words')).toBeVisible();
    await expect(page.getByRole('button', {name:'Import mnemonic', exact:true})).toBeEnabled();
    await navigate(page, 'Scan QR-Code');
  }
});
test('dark Material theme, reduced motion and keyboard drawer navigation', async ({page}, testInfo) => {
  await page.emulateMedia({colorScheme:'dark', reducedMotion:'reduce'});
  await page.goto('/');
  const menu = page.getByRole('button', {name:'Open navigation'});
  if (await menu.isVisible()) {
    await menu.click();
    await expect(page.locator('#drawer')).toHaveAttribute('aria-modal','true');
    await page.keyboard.press('Escape');
    await expect(menu).toBeFocused();
  }
  const surface = await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue('--md-sys-color-surface').trim());
  expect(surface).toBe('#10150f');
  await page.screenshot({path:`screenshots/${testInfo.project.name}-dark.png`, fullPage:true, animations:'disabled'});
});
test('camera QR decoding stops its stream after success and navigation', async ({page}) => {
  const dataURL = await QRCode.toDataURL('0000'.repeat(11)+'0003', {width:400, margin:4});
  await page.addInitScript(({dataURL}) => {
    window.cameraTracks = [];
    navigator.mediaDevices.getUserMedia = async () => {
      const image = new Image(); image.src = dataURL; await image.decode();
      const canvas = document.createElement('canvas'); canvas.width = 400; canvas.height = 400;
      canvas.getContext('2d').drawImage(image, 0, 0);
      const stream = canvas.captureStream(10);
      window.cameraTracks.push(...stream.getTracks());
      return stream;
    };
  }, {dataURL});
  await page.goto('/');
  await navigate(page, 'Scan QR-Code');
  await page.getByRole('button', {name:'Start camera', exact:true}).click();
  await expect(page.getByRole('heading', {name:'Enter Mnemonic', exact:true})).toBeVisible();
  await expect(page.getByText('12 / 24 words')).toBeVisible();
  expect(await page.evaluate(() => window.cameraTracks.every(track => track.readyState === 'ended'))).toBe(true);
  await navigate(page, 'Scan QR-Code');
  await page.evaluate(() => {
    navigator.mediaDevices.getUserMedia = () => new Promise(resolve => { window.completeCamera = () => {
      const stream = document.createElement('canvas').captureStream(10);
      window.cameraTracks.push(...stream.getTracks()); resolve(stream);
    }; });
  });
  await page.getByRole('button', {name:'Start camera', exact:true}).click();
  await navigate(page, 'Enter Mnemonic');
  await page.evaluate(() => window.completeCamera());
  await expect.poll(() => page.evaluate(() => window.cameraTracks.every(track => track.readyState === 'ended'))).toBe(true);
});

test('every derivation output offers an exact-value QR', async ({page}) => {
  test.setTimeout(120000);
  await importWallet(page, true);
  for (const [route, action] of [
    ['Accounts', 'Generate addresses'], ['P2WPKH Accounts', 'Generate addresses'],
    ['P2WPKH-nested-in-P2SH Accounts', 'Generate addresses'],
    ['SegWit Keys', 'Derive SegWit key'], ['Derived wallet (BIP85)', 'Generate child mnemonic']
  ]) {
    await navigate(page, route);
    if (await page.getByLabel('Address count', {exact:true}).count()) await page.getByLabel('Address count', {exact:true}).fill('1');
    await page.getByRole('button', {name:action, exact:true}).click();
    const results = page.locator('#results');
    for (const details of await results.locator('details').all()) await details.evaluate(node => node.open = true);
    const rows = results.locator('.key');
    for (const row of await rows.all()) {
      await expect(row.getByRole('button')).toHaveCount(1);
      await row.getByRole('button').click();
      await expect(page.getByRole('dialog')).toBeVisible();
      await expect(page.locator('dialog canvas')).toBeVisible();
      const dataURL = await page.locator('dialog canvas').evaluate(canvas => canvas.toDataURL());
      const png = PNG.sync.read(Buffer.from(dataURL.split(',')[1], 'base64'));
      const luminance = new Uint8ClampedArray(png.width * png.height);
      for (let i = 0; i < luminance.length; i++) luminance[i] = (png.data[i * 4] + 2 * png.data[i * 4 + 1] + png.data[i * 4 + 2]) / 4;
      const bitmap = new BinaryBitmap(new HybridBinarizer(new RGBLuminanceSource(luminance, png.width, png.height)));
      const decoded = new QRCodeReader().decode(bitmap).getText();
      expect(decoded).toBe(await row.locator('code').textContent());
      await page.getByRole('button', {name:'Close', exact:true}).click();
    }
  }
});
