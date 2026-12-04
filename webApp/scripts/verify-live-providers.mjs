// Opt-in integration check: public fixtures only; never signs or broadcasts.
import { writeFile, readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { importMnemonic, childMnemonic } from '../src/wallet.js';
import { exportDescriptors, parseDescriptorPair } from '../src/descriptors.js';
import { scanAccount, chainStats, canClose } from '../src/chain-reader.js';
const base=JSON.parse(await readFile(new URL('../../test-vectors/projects-watch.json',import.meta.url)));
// A distinct, explicitly public BIP85 child avoids scanning the heavily reused root account.
const fixture=JSON.parse(await readFile(new URL('../../test-vectors/live-public-watch.json',import.meta.url)));
const parent=importMnemonic(base.mnemonic,'English');
const child=childMnemonic(parent,{language:'English',count:12,index:fixture.bip85Index});
const wallet=importMnemonic(child.mnemonic,'English');
const descriptors=exportDescriptors(wallet,false,0);
const pair=parseDescriptorPair(...descriptors,false);
assert.deepEqual(descriptors,fixture.descriptors);
assert.deepEqual(pair.map(p=>fixture.referenceIndices.map(i=>p.address(i))),fixture.addresses);
assert.deepEqual(fixture.blueWalletReceiveIndices.map(i=>pair[0].address(i)),fixture.blueWalletReceiveAddresses);
if(process.argv.includes('--fixtures-only')){console.log('Public fixture derivation PASS; no network requests.');process.exit(0);}
const report={format:'walletmanager-live-provider-evidence',version:1,startedAt:new Date().toISOString(),fixture:{parent:'BIP39 public zero-entropy 12-word vector',bip85Index:fixture.bip85Index,network:'mainnet',descriptors,referenceAddresses:pair.map(p=>[0,1,25].map(i=>p.address(i)))},providers:[]};
for(const endpoint of ['https://blockstream.info/api','https://mempool.space/api']){
  const entry={endpoint,startedAt:new Date().toISOString(),requests:[],attempts:[]};report.providers.push(entry);
  const request=async(url,options)=>{
    const begin=Date.now();const response=await fetch(url,options);
    entry.requests.push({path:new URL(url).pathname,status:response.status,elapsedMs:Date.now()-begin});
    await new Promise(resolve=>setTimeout(resolve,1250));return response;
  };
  for(let attempt=0;attempt<3;attempt++){
    try{
      const snapshot=await scanAccount(pair,endpoint,[25,0],request);
      entry.snapshot={...snapshot,rows:snapshot.rows};
      entry.checkedClosureEligible=canClose(snapshot,0);
      // A widely published BIP84 vector provides an independent, actually used address observation.
      const address=base.addresses[0][0];const r=await request(`${endpoint}/address/${address}`,{signal:AbortSignal.timeout(15000)});
      if(!r.ok)throw new Error(`Public history HTTP ${r.status}`);
      entry.publicUsedAddress=chainStats(await r.json(),address);
      entry.passed=true;break;
    }catch(error){entry.attempts.push({at:new Date().toISOString(),message:error.message});entry.passed=false;if(!error.message.includes('tip changed'))break;}
  }
  entry.finishedAt=new Date().toISOString();
  console.log(endpoint,entry.passed?'PASS':JSON.stringify(entry.attempts));
}
report.finishedAt=new Date().toISOString();
const output=process.argv[2]||new URL('../../docs/evidence/projects-watch/live/providers.json',import.meta.url);
await writeFile(output,JSON.stringify(report,null,2)+'\n');
if(report.providers.some(p=>!p.passed))process.exitCode=1;
