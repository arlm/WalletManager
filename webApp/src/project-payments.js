import { exportDescriptors, parseDescriptorPair } from './descriptors.js';
import { scanAccount, paymentStatus } from './chain-reader.js';
export function projectPayments(parent, wallet, testnet, account, isCurrent) {
  const box=document.createElement('details');parent.append(box);
  const summary=document.createElement('summary');summary.textContent='Check invoice payments';box.append(summary);
  const explanation=document.createElement('p');explanation.textContent='Optional: query your HTTPS Esplora server. This exposes account addresses to that server. Declare the highest change index used in other wallets. Payment status is separate from cancellation or expiry.';box.append(explanation);
  const field=label=>{const e=document.createElement('md-outlined-text-field');e.label=label;box.append(e);return e;};
  const endpoint=field('Project HTTPS Esplora endpoint'),change=field('Highest used project change index');change.value='0';
  const status=document.createElement('p');status.setAttribute('role','status');box.append(status);
  const output=document.createElement('div');box.append(output);
  let busy=false,controller;
  const invalidate=()=>{controller?.abort();output.replaceChildren();status.textContent='Payment status unknown. Synchronize again.';};
  endpoint.addEventListener('input',invalidate);change.addEventListener('input',invalidate);
  const sync=document.createElement('md-outlined-button');sync.textContent='Synchronize invoice payments';box.append(sync);
  sync.onclick=async()=>{
    if(busy)return;busy=true;sync.disabled=true;endpoint.disabled=true;change.disabled=true;output.replaceChildren();status.textContent='Checking invoice payments…';
    try{
      if(!/^(0|[1-9][0-9]*)$/.test(change.value)||Number(change.value)>1979)throw new Error('Use change index 0 to 1979.');
      const pair=parseDescriptorPair(...exportDescriptors(wallet,testnet,account.index),testnet);controller=new AbortController();
      const snapshot=await scanAccount(pair,endpoint.value,[Math.max(0,account.nextAddressIndex-1),Number(change.value)],fetch,controller.signal);
      if(!isCurrent())return;
      status.textContent=`Invoice payments checked at height ${snapshot.height} · ${new Date(snapshot.checkedAt).toLocaleString()}. Server-reported observations; synchronize again after changes.`;
      for(const i of account.workflow?.invoices||[]){const row=document.createElement('p');row.textContent=`Invoice #${i.index} · ${i.label} · ${i.state} · Payment ${paymentStatus(snapshot.rows.find(r=>r.branch===0&&r.index===i.index),i.amountSats)}`;output.append(row);}
    }catch(e){if(isCurrent())status.textContent=`${e.message} Payment status unknown.`;}
    finally{busy=false;sync.disabled=false;endpoint.disabled=false;change.disabled=false;}
  };
  const cancel=document.createElement('md-outlined-button');cancel.textContent='Cancel payment query';cancel.onclick=invalidate;box.append(cancel);
  return ()=>controller?.abort();
}
