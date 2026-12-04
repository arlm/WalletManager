import { test } from 'node:test';
import assert from 'node:assert/strict';
import { importMnemonic, deriveKey } from '../src/wallet.js';
import { metadata, parseMetadata, mergeAccounts } from '../src/accounts.js';
import { createInvoice, invoiceURI, satoshis, exportLabels, preservesWorkflow } from '../src/workflows.js';
import { descriptorChecksum, exportDescriptors, parseDescriptorPair, parseDescriptor } from '../src/descriptors.js';
const wallet = importMnemonic('abandon '.repeat(11)+'about', 'English');
const fresh = () => ({index: 0, name: 'Freelas', nextAddressIndex: 0, recent: []});
test('invoice v2 is atomic with address cursor, v1 remains readable, cancellation never frees address', () => {
  const first = createInvoice(wallet, false, fresh(), 'Invoice 1', '123456789', 1700000000000);
  assert.equal(first.invoice.index, 0); assert.match(invoiceURI(first.address, first.invoice), /amount=1.23456789$/);
  assert.equal(JSON.parse(metadata(wallet, false, [first.account])).version, 2);
  const restored = parseMetadata(metadata(wallet, false, [first.account]), wallet, false)[0];
  const second = createInvoice(wallet, false, restored, 'Invoice 2', '', 1700000000001);
  assert.notEqual(first.address, second.address);
  assert.equal(second.invoice.amountSats, null);
  assert.equal(mergeAccounts([second.account], [fresh()])[0].workflow.invoices.length, 2);
  assert.equal(parseMetadata(metadata(wallet, false, [fresh()]), wallet, false)[0].nextAddressIndex, 0);
  const cancelled = structuredClone(first.account.workflow); cancelled.invoices[0].state = 'cancelled';
  assert.ok(preservesWorkflow(first.account.workflow, cancelled));
  assert.ok(!preservesWorkflow(first.account.workflow, {project: true, invoices: []}));
  const labels = exportLabels(wallet, false, second.account).split('\n').map(JSON.parse);
  assert.deepEqual(labels[0], {type:'addr', ref:first.address, label:'Invoice 1'});
  const corrupt = structuredClone(second.account); corrupt.workflow.invoices[0].amountSats = 0.1;
  assert.throws(() => metadata(wallet, false, [corrupt]));
  const conflict = structuredClone(first.account); conflict.workflow.invoices[0].label = 'Changed';
  assert.throws(() => mergeAccounts([first.account], [conflict]));
});
test('satoshi parsing rejects coercion, fractions, negatives and overflow', () => {
  for (const raw of ['1.2','-1','1e8','01','2100000000000001','', ' 1']) assert.throws(() => satoshis(raw));
  assert.equal(satoshis('2100000000000000'), 2100000000000000);
});
test('BIP380 checksum and public derivation agree with private BIP84 on both branches and networks', () => {
  assert.equal(descriptorChecksum('raw(deadbeef)'), '89f8spxm');
  for (const testnet of [false,true]) {
    const pair = exportDescriptors(wallet, testnet, 0);
    assert.ok(!pair.join().includes('prv'));
    const parsed = parseDescriptorPair(...pair, testnet);
    for (const branch of [0,1]) for (const index of [0,1,25]) assert.equal(parsed[branch].address(index), deriveKey(wallet, `m/84'/${testnet?1:0}'/0'/${branch}/${index}`, testnet).native);
    assert.throws(() => parseDescriptor(pair[0].slice(0,-1)+'x', testnet));
    assert.throws(() => parseDescriptor(pair[0], !testnet));
    assert.throws(() => parseDescriptorPair(pair[0],pair[0],testnet));
  }
});

test('Esplora discovery spans declared gap, checks network/tip and fails closed', async () => {
  const { scanAccount, canClose, genesis, paymentStatus } = await import('../src/chain-reader.js');
  const pair = parseDescriptorPair(...exportDescriptors(wallet,false,0),false);
  const paid=pair[0].address(25);
  const request = async url => {
    let body;
    if(url.endsWith('block-height/0'))body=genesis[0];
    else if(url.endsWith('blocks/tip/hash'))body='a'.repeat(64);
    else if(url.endsWith('blocks/tip/height'))body='800000';
    else {const address=url.split('/').at(-1);const amount=address===paid?1000:0;body=JSON.stringify({address,chain_stats:{funded_txo_sum:amount,spent_txo_sum:0,tx_count:amount?1:0},mempool_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0}});}
    return {ok:true,text:async()=>body};
  };
  const result=await scanAccount(pair,'https://example.com/api',[25,0],request);
  assert.equal(result.confirmed,1000);assert.ok(result.rows.filter(r=>r.branch===0).length>25);assert.ok(!canClose(result,0));
  const row=result.rows.find(r=>r.address===paid);
  assert.equal(paymentStatus(row,2000),'partial');assert.equal(paymentStatus(row,500),'excess');assert.equal(paymentStatus(undefined,1000),'unknown');
  const empty={complete:true,checkedAt:1000,confirmed:0,unconfirmed:0,pending:false};
  assert.ok(canClose(empty,0,1000));assert.ok(!canClose(empty,1,1000));assert.ok(!canClose(empty,0,61000));assert.ok(!canClose({...empty,pending:true},0,1000));
  await assert.rejects(scanAccount(pair,'https://example.com/api',[25,0],async()=>{throw new Error('offline');}));
  await assert.rejects(scanAccount(pair,'https://example.com/api',[25,0],async()=>({ok:true,text:async()=>'wrong network'})));
});

test('live provider rate limiting retries safely and persistent 429 never produces zero balance', async () => {
  const {scanAccount, genesis}=await import('../src/chain-reader.js');
  const pair=parseDescriptorPair(...exportDescriptors(wallet,false,0),false);
  let limited=0;
  const normal=async url=>({ok:true,status:200,text:async()=>{
    if(url.endsWith('block-height/0'))return genesis[0];
    if(url.endsWith('blocks/tip/hash'))return 'a'.repeat(64);
    if(url.endsWith('blocks/tip/height'))return '800000';
    return JSON.stringify({address:url.split('/').at(-1),chain_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0},mempool_stats:{funded_txo_sum:0,spent_txo_sum:0,tx_count:0}});
  }});
  const throttle={ok:false,status:429,headers:{get:()=> '0'}};
  const snapshot=await scanAccount(pair,'https://example.com/api',[0,0],async url=>limited++<2?throttle:normal(url));
  assert.equal(snapshot.confirmed,0); assert.equal(limited,46);
  await assert.rejects(scanAccount(pair,'https://example.com/api',[0,0],async()=>throttle),/429/);
});

test('malformed chain heights reject the entire snapshot', async () => {
  const { scanAccount, genesis } = await import('../src/chain-reader.js');
  const pair = parseDescriptorPair(...exportDescriptors(wallet,false,0),false);
  for (const height of ['', ' ', '1e3', '-1', '1.5', '01']) {
    await assert.rejects(scanAccount(pair,'https://example.com/api',[0,0],async url=>({ok:true,text:async()=>url.endsWith('block-height/0')?genesis[0]:url.endsWith('blocks/tip/hash')?'a'.repeat(64):height})),/height/);
  }
});

test('watch v1 migration preserves identity and configurable discovery in v2', async()=>{
 const {parseWatch}=await import('../src/watch-metadata.js');
 const {readFileSync}=await import('node:fs');
 const f=JSON.parse(readFileSync(new URL('../../test-vectors/projects-watch.json',import.meta.url)));
 const migrated=parseWatch(JSON.stringify(f.watch),false);assert.equal(migrated.version,2);assert.equal(migrated.lookahead,20);assert.deepEqual(migrated.through,[25,0]);
 for(const lookahead of [1,40,100])assert.equal(parseWatch(JSON.stringify({...migrated,lookahead}),false).lookahead,lookahead);
 for(const lookahead of [0,101,1.5,'40'])assert.throws(()=>parseWatch(JSON.stringify({...migrated,lookahead}),false));
 assert.throws(()=>parseWatch(JSON.stringify({...migrated,version:3}),false));
});
test('shared chain scenarios cover mempool, reorg rescan, late deposits, cap and late cancellation',async()=>{
 const {readFileSync}=await import('node:fs');const f=JSON.parse(readFileSync(new URL('../../test-vectors/chain-scenarios.json',import.meta.url)));
 const {scanAccount,canClose,paymentStatus,genesis}=await import('../src/chain-reader.js');
 const pair=parseDescriptorPair(...exportDescriptors(wallet,false,0),false), address=pair[0].address(0);
 const zero={funded_txo_sum:0,spent_txo_sum:0,tx_count:0};
 const reply=(c,url,active=address)=>url.endsWith('block-height/0')?genesis[0]:url.endsWith('blocks/tip/hash')?'a'.repeat(64):url.endsWith('blocks/tip/height')?'800000':JSON.stringify({address:url.split('/').at(-1),chain_stats:url.endsWith(active)?{funded_txo_sum:c.funded,spent_txo_sum:c.spent,tx_count:c.transactions}:zero,mempool_stats:url.endsWith(active)?{funded_txo_sum:c.pendingFunded,spent_txo_sum:c.pendingSpent,tx_count:c.pendingTransactions}:zero});
 for(const c of f.cases){const result=await scanAccount(pair,'https://example.com/api',[0,0],async url=>({ok:true,text:async()=>reply(c,url,pair[c.branch].address(0))}),undefined,2);assert.equal(result.confirmed,c.confirmed,c.name);assert.equal(result.unconfirmed,c.unconfirmed,c.name);assert.equal(canClose(result,0),c.canClose,c.name);assert.equal(paymentStatus(result.rows.find(r=>r.address===address),f.expectedSats),c.payment,c.name);}
 let tips=0;await assert.rejects(scanAccount(pair,'https://example.com/api',[0,0],async url=>({ok:true,text:async()=>url.endsWith('blocks/tip/hash')?(++tips===1?'a':'b').repeat(64):reply(f.cases[0],url)}),undefined,2),/tip changed/);
 const controller=new AbortController();let lastTips=0;await assert.rejects(scanAccount(pair,'https://example.com/api',[0,0],async url=>({ok:true,text:async()=>{if(url.endsWith('blocks/tip/hash')&&++lastTips===2)controller.abort();return reply(f.cases[0],url);}}),controller.signal,2));
 const fakePair=[{address:i=>'bc1qpublic'+i},{address:i=>'bc1qchange'+i}];
 await assert.rejects(scanAccount(fakePair,'https://example.com/api',[0,0],async url=>({ok:true,text:async()=>url.includes('/address/')?JSON.stringify({address:url.split('/').at(-1),chain_stats:{funded_txo_sum:1,spent_txo_sum:0,tx_count:1},mempool_stats:zero}):reply(f.cases[0],url)}),undefined,2),/limit reached/);
});
