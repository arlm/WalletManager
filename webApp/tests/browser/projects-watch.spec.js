import { test, expect } from '@playwright/test';
import { readFileSync } from 'node:fs';
const fixture=JSON.parse(readFileSync(new URL('../../../test-vectors/projects-watch.json',import.meta.url)));
async function open(page) {
  await page.goto('/#mnemonic');await page.getByLabel('Or paste a complete mnemonic').fill(fixture.mnemonic);
  await page.getByRole('button',{name:'Use these words',exact:true}).click();await page.getByRole('button',{name:'Import mnemonic',exact:true}).click();
  await page.getByRole('link',{name:'Open accounts',exact:true}).click();
}
for(const theme of ['light','dark'])test(`project invoices survive restart, export and cancel in ${theme}`,async({page},info)=>{
  await page.emulateMedia({colorScheme:theme});await open(page);
  await page.getByRole('button',{name:'New account',exact:true}).click();await page.getByLabel('Account name',{exact:true}).fill('Freelas');
  await page.getByRole('button',{name:'Create account',exact:true}).click();
  await page.getByRole('button',{name:'New invoice',exact:true}).click();await page.getByLabel('Invoice label',{exact:true}).fill('Invoice 1');
  await page.getByLabel('Amount in satoshis (optional)',{exact:true}).fill('123456789');await page.getByRole('button',{name:'Create invoice',exact:true}).click();
  await expect(page.getByText('Invoice #0 · Invoice 1 · 123456789 sats · open · Payment unknown',{exact:true})).toBeVisible();
  await page.getByRole('button',{name:'Invoice QR',exact:true}).first().click();await expect(page.getByRole('dialog')).toBeVisible();await page.getByRole('button',{name:'Close',exact:true}).click();
  await page.getByRole('button',{name:'Cancel invoice',exact:true}).click();
  await expect(page.getByText(/Invoice #0.*cancelled/)).toBeVisible();
  const wait=page.waitForEvent('download');await page.getByRole('button',{name:'Export account metadata',exact:true}).click();
  const path=await(await wait).path();const doc=JSON.parse(readFileSync(path));expect(doc.version).toBe(2);expect(doc.accounts[0].nextAddressIndex).toBe(1);
  await page.reload();await open(page);await expect(page.getByText(/Invoice #0.*cancelled/)).toBeVisible();
  await page.getByRole('button',{name:'New invoice',exact:true}).click();await page.getByLabel('Invoice label',{exact:true}).fill('Invoice 2');
  await page.getByRole('button',{name:'Create invoice',exact:true}).click();await expect(page.getByText(/Invoice #1.*Invoice 2/)).toBeVisible();
  await page.getByRole('button',{name:'Public account descriptors',exact:true}).click();await expect(page.locator('.recovery-card').first()).toHaveText(fixture.descriptors[0]);
  expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
  await page.screenshot({path:`screenshots/${info.project.name}-projects-${theme}.png`,fullPage:true});
});
test('watch-only works without root, closure requires a fresh complete zero scan and invoice review',async({page},info)=>{
  await page.route('https://wallet-fixture.example/**',async route=>{
    const path=new URL(route.request().url()).pathname;let body;
    if(path.endsWith('block-height/0'))body='000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f';
    else if(path.endsWith('blocks/tip/hash'))body='a'.repeat(64);
    else if(path.endsWith('blocks/tip/height'))body='800000';
    else {const address=path.split('/').at(-1);body=JSON.stringify({address,chain_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0},mempool_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0}});}
    await route.fulfill({status:200,body,headers:{'access-control-allow-origin':'*'}});
  });
  await page.goto('/#watch');await page.getByLabel('Receive descriptor',{exact:true}).fill(fixture.descriptors[0]);await page.getByLabel('Change descriptor',{exact:true}).fill(fixture.descriptors[1]);
  await page.getByLabel('HTTPS Esplora endpoint (optional)',{exact:true}).fill('https://wallet-fixture.example/api');
  await page.getByRole('button',{name:'Archive after checking',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('Synchronize again');
  await page.getByRole('button',{name:'Synchronize declared range',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('0 confirmed sats');
  await page.getByLabel('I reviewed all outstanding invoices and expect no further payments.',{exact:true}).check();
  await page.getByLabel('Highest issued receive index',{exact:true}).fill('1');
  await expect(page.getByLabel('I reviewed all outstanding invoices and expect no further payments.',{exact:true})).not.toBeChecked();
  await expect(page.getByRole('status').last()).toContainText('Changed settings');
  await page.getByRole('button',{name:'Synchronize declared range',exact:true}).click();
  await expect(page.getByRole('status').last()).toContainText('0 confirmed sats');
  await page.getByLabel('I reviewed all outstanding invoices and expect no further payments.',{exact:true}).check();
  const exported=page.waitForEvent('download');await page.getByRole('button',{name:'Export watch metadata',exact:true}).click();
  const watch=JSON.parse(readFileSync(await(await exported).path()));expect(watch.version).toBe(2);expect(watch.lookahead).toBe(20);
  await page.getByLabel('I saved the exported watch metadata and separate recovery card.',{exact:true}).check();
  await page.getByRole('button',{name:'Archive after checking',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('Archived after checking declared range');
  await page.reload();await expect(page.getByRole('status').last()).toContainText('Archived.');
  await page.getByRole('button',{name:'Archive after checking',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('Synchronize again');
  await page.screenshot({path:`screenshots/${info.project.name}-watch-travel.png`,fullPage:true});
});

test('project payment reconciliation preserves administrative cancellation',async({page})=>{
  await page.route('https://project-fixture.example/**',async route=>{
    const path=new URL(route.request().url()).pathname;let body;
    if(path.endsWith('block-height/0'))body='000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f';
    else if(path.endsWith('blocks/tip/hash'))body='a'.repeat(64);
    else if(path.endsWith('blocks/tip/height'))body='800000';
    else {const address=path.split('/').at(-1);const paid=address===fixture.addresses[0][0];body=JSON.stringify({address,chain_stats:{funded_txo_sum:paid?1000:0,spent_txo_sum:0,tx_count:paid?1:0},mempool_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0}});}
    await route.fulfill({status:200,body,headers:{'access-control-allow-origin':'*'}});
  });
  await open(page);
  await page.getByLabel('Restore account metadata',{exact:true}).setInputFiles({name:'projects.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(fixture.metadata))});
  await page.getByRole('button',{name:'Confirm metadata import',exact:true}).click();
  await page.getByRole('button',{name:'Cancel invoice',exact:true}).click();
  await page.getByText('Check invoice payments',{exact:true}).click();
  await page.getByLabel('Project HTTPS Esplora endpoint',{exact:true}).fill('https://project-fixture.example/api');
  await page.getByRole('button',{name:'Synchronize invoice payments',exact:true}).click();
  await expect(page.getByText('Invoice #0 · Invoice 1 · cancelled · Payment partial',{exact:true})).toBeVisible();
});

test('account import preview is cancellable and only confirmation mutates storage',async({page})=>{
 await open(page);const input=page.getByLabel('Restore account metadata',{exact:true});
 const file={name:'public-projects.json',mimeType:'application/json',buffer:Buffer.from(JSON.stringify(fixture.metadata))};
 await input.setInputFiles(file);await expect(page.getByRole('heading',{name:'Review account metadata',exact:true})).toBeVisible();
 await expect(page.getByText('Invoice #0 · Invoice 1 · 123456789 sats · open · Payment unknown',{exact:true})).toHaveCount(0);
 await page.getByRole('button',{name:'Cancel metadata import',exact:true}).click();
 await input.setInputFiles([]);await input.setInputFiles(file);await page.getByRole('button',{name:'Confirm metadata import',exact:true}).click();
 await expect(page.getByText('Invoice #0 · Invoice 1 · 123456789 sats · open · Payment unknown',{exact:true})).toBeVisible();
});
test('archived account detects a late deposit and rescan after reorg changes payment state',async({page})=>{
 let phase='empty';const first=fixture.addresses[0][0];
 await page.route('https://late-fixture.example/**',async route=>{const path=new URL(route.request().url()).pathname;const address=path.split('/').at(-1);const funded=address===first&&phase==='paid'?2000:0;
 const body=path.endsWith('block-height/0')?'000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f':path.endsWith('blocks/tip/hash')?(phase==='paid'?'b':'a').repeat(64):path.endsWith('blocks/tip/height')?'800001':JSON.stringify({address,chain_stats:{funded_txo_sum:funded,spent_txo_sum:0,tx_count:funded?1:0},mempool_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0}});await route.fulfill({status:200,body});});
 await page.goto('/#watch');for(const [i,label] of ['Receive descriptor','Change descriptor'].entries())await page.getByLabel(label,{exact:true}).fill(fixture.descriptors[i]);
 await page.getByLabel('Discovery lookahead (1–100)',{exact:true}).fill('2');await page.getByLabel('HTTPS Esplora endpoint (optional)',{exact:true}).fill('https://late-fixture.example/api');
 await page.getByLabel('Travel budget in satoshis (optional)',{exact:true}).fill('5000');
 const sync=async()=>{await page.getByRole('button',{name:'Synchronize declared range',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('height 800001');};
 await sync();await page.getByLabel('I reviewed all outstanding invoices and expect no further payments.',{exact:true}).check();
 const download=page.waitForEvent('download');await page.getByRole('button',{name:'Export watch metadata',exact:true}).click();await download;
 await page.getByLabel('I saved the exported watch metadata and separate recovery card.',{exact:true}).check();await page.getByRole('button',{name:'Archive after checking',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('Archived after checking');
 phase='paid';await sync();await expect(page.getByRole('status').last()).toContainText('2000 confirmed sats');await expect(page.getByRole('status').last()).toContainText('Archived account has activity');
 const observation=page.waitForEvent('download');await page.getByRole('button',{name:'Export funding observation',exact:true}).click();const receipt=JSON.parse(readFileSync(await(await observation).path()));expect(receipt.plannedSats).toBe('5000');expect(receipt.observedReceiveSats).toBe(2000);expect(receipt.height).toBe(800001);
 await page.getByLabel('I reviewed all outstanding invoices and expect no further payments.',{exact:true}).check();await page.getByRole('button',{name:'Archive after checking',exact:true}).click();await expect(page.getByRole('status').last()).toContainText('Synchronize again');
 phase='reorg';await sync();await expect(page.getByRole('status').last()).toContainText('0 confirmed sats');await expect(page.getByText(/Observed receive-side receipts: 0 sats/)).toBeVisible();
 await page.getByLabel('HTTPS Esplora endpoint (optional)',{exact:true}).fill('https://other.example/api');await expect(page.getByRole('status').last()).toContainText('Changed settings');await expect(page.getByText(/Observed receive-side receipts:/)).toHaveCount(0);
});

test('watch keyboard navigation and 200 percent text retain labels and responsive layout',async({page},info)=>{
 await page.goto('/#watch');await page.addStyleTag({content:'html {font-size:200% !important;}'});
 const receive=page.getByLabel('Receive descriptor',{exact:true});await receive.focus();await expect(receive).toBeFocused();
 await page.keyboard.press('Tab');await expect(page.getByLabel('Change descriptor',{exact:true})).toBeFocused();
 expect(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth)).toBe(true);
 await page.screenshot({path:`screenshots/${info.project.name}-watch-large-text.png`,fullPage:true});
});
