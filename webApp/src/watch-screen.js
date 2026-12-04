import { parseWatch } from './watch-metadata.js';
import { parseDescriptorPair } from './descriptors.js';
import { scanAccount, canClose } from './chain-reader.js';
import { satoshis } from './workflows.js';
const node = (tag, text, parent) => {const e=document.createElement(tag); if(text)e.textContent=text; parent.append(e); return e;};
const field = (label, parent, value='') => {const e=node('md-outlined-text-field','',parent);e.label=label;e.value=value;return e;};
const button=(text,parent,action)=>{const e=node('md-outlined-button',text,parent);e.onclick=action;return e;};
export function watchScreen(main, testnet, isCurrent) {
  const key=`walletmanager-watch-v1-${testnet?'testnet':'mainnet'}`;
  const section=node('section','',main);section.className='watch-panel';
  node('h2','Connect a watch-only account',section);
  node('p','Sharing descriptors exposes this account’s addresses and history. No spending keys are needed. Queries send addresses to your chosen server. Keep one app responsible for issuing invoices.',section);
  const receive=field('Receive descriptor',section),change=field('Change descriptor',section);
  const receiveThrough=field('Highest issued receive index',section,'0'),changeThrough=field('Highest issued change index',section,'0');
  const lookahead=field('Discovery lookahead (1–100)',section,'20');
  const budget=field('Travel budget in satoshis (optional)',section);
  const endpoint=field('HTTPS Esplora endpoint (optional)',section);
  node('p','Testnet means testnet3. Declare the highest indices used in every issuing app. Scanning uses your configured lookahead; it cannot prove the absence of activity beyond the declared range.',section);
  const activity=node('div','',section);
  const status=node('p','',section);status.setAttribute('role','status');
  let backupExported=false;
  let snapshot=null, archived=false, saved=null, busy=false, archiveReason='', controller=null;
  const report=e=>{status.textContent=e.message||String(e);};
  function config(){
    const pair=parseDescriptorPair(receive.value,change.value,testnet);
    const through=[receiveThrough.value,changeThrough.value].map(v=>{if(!/^(0|[1-9][0-9]*)$/.test(v)||Number(v)>1979)throw new Error('Use indices from 0 to 1979.');return Number(v);});
    const count=Number(lookahead.value);if(!/^[1-9][0-9]*$/.test(lookahead.value)||count>100)throw new Error('Use a lookahead from 1 to 100.');
    return {pair,through,lookahead:count};
  }
  try {const raw=localStorage.getItem(key);if(raw){const c=parseWatch(raw,testnet);parseDescriptorPair(c.receive,c.change,testnet);receive.value=c.receive;change.value=c.change;receiveThrough.value=String(c.through[0]);changeThrough.value=String(c.through[1]);budget.value=c.budget??'';endpoint.value=c.endpoint;archived=c.archived; archiveReason=c.archiveReason; lookahead.value=String(c.lookahead);saved=raw;status.textContent=archived?'Archived. Archiving does not revoke keys or prevent deposits.':'';}}
  catch(e){report(e);section.querySelectorAll('md-outlined-text-field').forEach(e=>e.disabled=true);return () => {};}
  for (const f of [receive,change]) f.addEventListener('input',()=>{archived=false;});
  for(const f of [receive,change,receiveThrough,changeThrough,budget,endpoint,lookahead])f.addEventListener('input',()=>{snapshot=null;invoices.checked=false;backupExported=false;backup.checked=false;backup.disabled=true;status.textContent='Changed settings. Save and synchronize again.';activity.replaceChildren();});
  function save(reason=archiveReason) {
    const {through,lookahead}=config();if(budget.value!=='')satoshis(budget.value);
    const raw=JSON.stringify({format:'walletmanager-watch',version:2,lookahead,network:testnet?'testnet':'mainnet',receive:receive.value.trim(),change:change.value.trim(),through,budget:budget.value||null,endpoint:endpoint.value,archived,archiveReason:reason});
    const next = parseWatch(raw,testnet);
    if(saved){const old=parseWatch(saved,testnet);if(old.receive===next.receive&&old.change===next.change&&old.through.some((n,i)=>next.through[i]<n))throw new Error('Known discovery indices cannot decrease.');}
    if(localStorage.getItem(key)!==saved)throw new Error('Watch account changed in another tab. Reopen this screen.');
    localStorage.setItem(key,raw);if(localStorage.getItem(key)!==raw)throw new Error('Could not verify metadata write.');saved=raw;archiveReason=reason;
  }
  const safely=f=>async()=>{if(busy)return;try{if(!navigator.locks)throw new Error('Web Locks are required for safe writes.');await navigator.locks.request(key,f);}catch(e){report(e);}};
  button('Save watch-only account',section,safely(()=>{save();status.textContent='Public account saved. Balance unknown until synchronized.';}));
  button('Synchronize declared range',section,safely(async()=>{
    const {pair,through,lookahead}=config();snapshot=null;invoices.checked=false; save();const scanned=saved;busy=true;section.querySelectorAll('md-outlined-text-field,input').forEach(e=>e.disabled=true);status.textContent='Synchronizing receive and change addresses…';
    try{controller=new AbortController();const result=await scanAccount(pair,endpoint.value,through,fetch,controller.signal,lookahead);if(!isCurrent()||localStorage.getItem(key)!==scanned||receive.value.trim()!==pair[0].text||change.value.trim()!==pair[1].text)return;snapshot=result;activity.replaceChildren();node('p',`Planned funding: ${budget.value||'Not specified'} sats · Observed receive-side receipts: ${result.rows.filter(r=>r.branch===0).reduce((n,r)=>n+r.received,0)} sats at height ${result.height}. Receipts may include self-transfers; this is not net external funding.`,activity);for(const row of result.rows.filter(r=>r.used)){node('p',`${row.branch===0?'Receive':'Change'} #${row.index} · Received ${row.received} confirmed sats · ${row.pendingReceived} pending sats`,activity);}
    status.textContent=`${result.confirmed} confirmed sats · ${result.unconfirmed} unconfirmed sats · height ${result.height} · ${new Date(result.checkedAt).toLocaleString()}${archived&&result.rows.some(r=>r.used)?' · Archived account has activity. Review it.':''}`;}
    finally{busy=false;section.querySelectorAll('md-outlined-text-field,input').forEach(e=>e.disabled=false);backup.disabled=!backupExported;}
  }));
  button('Export funding observation',section,safely(()=>{
    if(!snapshot)throw new Error('Synchronize before exporting a funding observation.');
    const record={format:'walletmanager-funding-observation',version:1,network:testnet?'testnet':'mainnet',receive:receive.value.trim(),plannedSats:budget.value||null,observedReceiveSats:snapshot.rows.filter(r=>r.branch===0).reduce((n,r)=>n+r.received,0),source:snapshot.endpoint,height:snapshot.height,tip:snapshot.tip,checkedAt:snapshot.checkedAt,notice:'Server-reported historical receipts; may include self-transfers. Not net external funding, current balance or proof of closure.'};
    const a=document.createElement('a'),url=URL.createObjectURL(new Blob([JSON.stringify(record,null,2)],{type:'application/json'}));a.href=url;a.download='walletmanager-funding-observation.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
  }));
  button('Cancel synchronization',section,()=>{controller?.abort();snapshot=null;status.textContent='Synchronization cancelled. Balance unknown.';});
  node('h3','Travel closure',section);
  node('p','The budget is the amount you choose to fund, not a key-enforced limit. Transfer remaining funds in your spending wallet. Review open invoices there before closing. Archiving is reversible and does not revoke this wallet.',section);
  const review=node('div','',section);review.className='watch-review';
  const invoices=node('input','',review);invoices.type='checkbox';invoices.id='watch-invoices-reviewed';const label=node('label','I reviewed all outstanding invoices and expect no further payments.',review);label.htmlFor=invoices.id;
  const backup=node('input','',review);backup.type='checkbox';backup.id='watch-backup-saved';backup.disabled=true;const backupLabel=node('label','I saved the exported watch metadata and separate recovery card.',review);backupLabel.htmlFor=backup.id;
  node('p','Export watch metadata below, save the file and keep the original recovery card separately before checked archival.',section);
  const reason=field('Reason for archiving without verification',section);
  button('Archive after checking',section,safely(()=>{
    if(!invoices.checked||!backupExported||!backup.checked||!canClose(snapshot,0))throw new Error('Synchronize again: zero balance, no pending transactions, invoice review and saved metadata/recovery card are required.');
    archived=true;save('Checked declared range; no pending invoices reported.');status.textContent='Archived after checking declared range. Future deposits remain possible.';
  }));
  button('Archive without verification',section,safely(()=>{if(!reason.value.trim())throw new Error('Enter why verification is incomplete.');archived=true;save(reason.value.trim().slice(0,200));status.textContent='Archived without verification. Balance and pending receipts are not cleared.';}));
  button('Reopen account',section,safely(()=>{archived=false;save();snapshot=null;invoices.checked=false;backupExported=false;backup.checked=false;backup.disabled=true;status.textContent='Reopened. Synchronize again.';}));
  const importLabel=node('label','Import watch metadata',section); importLabel.htmlFor='watch-metadata-file';
  const file=node('input','',section); file.id='watch-metadata-file'; file.type='file'; file.accept='.json,application/json';
  file.onchange=safely(async()=>{
    const selected=file.files[0]; if(!selected)return; if(selected.size>10000)throw new Error('Watch metadata too large.');
    const c=parseWatch(await selected.text(),testnet); receive.value=c.receive;change.value=c.change;receiveThrough.value=String(c.through[0]);changeThrough.value=String(c.through[1]);budget.value=c.budget??'';endpoint.value=c.endpoint;lookahead.value=String(c.lookahead);archived=c.archived;archiveReason=c.archiveReason;snapshot=null;invoices.checked=false;backupExported=false;backup.checked=false;backup.disabled=true;
    status.textContent='Import preview. Review descriptors, network and range, then save. Balance remains unknown.';
  });
  button('Export watch metadata',section,safely(()=>{save();const a=document.createElement('a');const url=URL.createObjectURL(new Blob([saved],{type:'application/json'}));a.href=url;a.download='walletmanager-watch.json';a.click();backupExported=true;backup.disabled=false;setTimeout(()=>URL.revokeObjectURL(url),1000);}));
  return () => controller?.abort();
}
