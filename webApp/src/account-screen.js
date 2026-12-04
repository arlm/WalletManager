import { projectPayments } from './project-payments.js';
import { exportDescriptors } from './descriptors.js';
import { createInvoice, invoiceURI, exportLabels } from './workflows.js';
import { AccountStore, accountPath, cleanLabel, issueAddress, mergeAccounts, metadata, parseMetadata, recoveryCard, matchesReferenceAddress } from './accounts.js';
import { deriveKey, integer } from './wallet.js';

function download(text, name, type) {
  const url = URL.createObjectURL(new Blob([text], { type }));
  const link = document.createElement('a'); link.href = url; link.download = name; link.click(); setTimeout(() => URL.revokeObjectURL(url), 1000);
}
const element = (tag, text, parent) => { const node = document.createElement(tag); if (text) node.textContent = text; parent?.append(node); return node; };
const button = (text, parent, click) => { const node = element('md-outlined-button', text, parent); node.onclick = click; return node; };
const field = (label, parent, value = '') => { const node = element('md-outlined-text-field', null, parent); node.label = label; node.value = value; return node; };
export function accountScreen({ main, wallet, testnet, showQR, refresh, bindNetwork, networkControl, isCurrent }) {
  main.innerHTML += `<section><h2>Separate purposes, not recovery phrases</h2><p>Accounts share your recovery words. Each account contains many receiving addresses.</p><p>${testnet ? 'Testnet' : 'Mainnet'} · Native SegWit</p><details><summary>Advanced network settings</summary>${networkControl()}</details><p>Offline: next free indices are local only. Restore original indices if used elsewhere. Use one app to issue addresses at a time.</p><p id="error" role="alert"></p><div id="account-actions" class="actions"></div><div id="account-editor"></div></section><div id="account-list"></div><section id="metadata"><h2>Recovery metadata</h2><p>Labels and indices are saved on this browser. Export them before clearing site data or reinstalling. The file exposes account relationships; keep it private.</p></section>`;
  const cleanups = [];
  bindNetwork(refresh);
  const error = main.querySelector('#error');
  const report = e => { error.textContent = e?.message || String(e); };
  let store, accounts;
  try { store = new AccountStore(wallet, testnet); accounts = store.load(); }
  catch (e) { report(e); return () => {}; }
  let busy = false;
  const update = async (operation, then) => {
    if (busy) return;
    busy = true; error.textContent = '';
    main.querySelectorAll('md-filled-button, md-outlined-button').forEach(node => { node.disabled = true; });
    try { const result = await store.update(operation); if (isCurrent() && location.hash === '#wallet-accounts') { refresh(); then?.(result); } }
    catch (e) { if (isCurrent()) report(e); }
    finally { busy = false; main.querySelectorAll('md-filled-button, md-outlined-button').forEach(node => { node.disabled = false; }); }
  };
  const editor = main.querySelector('#account-editor');
  function create(restore) {
    editor.replaceChildren(); element('h3', restore ? 'Restore existing account' : 'New account', editor);
    const name = field('Account name', editor); name.maxLength = 120;
    if (!restore) { const templates = element('div', null, editor); templates.className = 'actions'; for (const value of ['Personal', 'Work', 'Savings']) button(value, templates, () => { name.value = value; }); }
    element('p', 'Native SegWit (BIP84). Other wallets may stop at the first unused account; keep the recovery card.', editor);
    let allowExtra = null;
    if (!restore && accounts.length) {
      element('p', 'Activity unknown offline. Reuse an existing account when possible; another wallet may stop at an unused account.', editor);
      allowExtra = element('input', null, editor); allowExtra.type = 'checkbox'; allowExtra.id = 'allow-extra-account';
      const warning = element('label', 'Create another account despite unknown activity', editor); warning.htmlFor = allowExtra.id;
    }
    const index = restore ? field('Account index', editor, '0') : null;
    const next = restore ? field('Next receive index', editor, '0') : null;
    if (restore) element('p', 'Use the highest previously issued index plus one. Zero only if none were issued.', editor);
    button(restore ? 'Restore account' : 'Create account', editor, () => update(current => {
      if (!restore && current.length && !allowExtra?.checked) throw new Error('Reuse an existing account or acknowledge unknown activity.');
      const accountIndex = restore ? integer(index.value, 'Account') : Math.max(-1, ...current.map(item => item.index)) + 1;
      if (current.length >= 1000 || current.some(item => item.index === accountIndex)) throw new Error('Account index already exists or limit reached.');
      const account = { index: accountIndex, name: cleanLabel(name.value), nextAddressIndex: restore ? integer(next.value, 'Next receive index') : 0, recent: [] };
      return { accounts: [...current, account], result: null };
    }));
    button('Cancel', editor, () => editor.replaceChildren()); name.focus();
  }
  button('New account', main.querySelector('#account-actions'), () => create(false));
  button('Restore existing account', main.querySelector('#account-actions'), () => create(true));
  for (const account of accounts) {
    const section = element('section', null, main.querySelector('#account-list'));
    element('h2', account.name, section); element('p', `Native SegWit · Account #${account.index}`, section);
    button('New receive address', section, () => {
      editor.replaceChildren(); element('h3', `New receive address · ${account.name}`, editor);
      element('p', 'This is a receiving address in the account, not a new account.', editor);
      if (account.nextAddressIndex >= 20) element('p', 'Other wallets may stop after 20 unused addresses. Check prior payments and update your recovery card.', editor);
      const label = field('Label (optional)', editor); label.maxLength = 120;
      button('Generate address', editor, () => update(current => {
        const saved = current.find(item => item.index === account.index);
        if (!saved) throw new Error('Account changed. Reopen this screen.');
        const issued = issueAddress(wallet, testnet, saved, label.value);
        return { accounts: current.map(item => item.index === account.index ? issued.account : item), result: issued.address };
      }, address => {
        const output = document.querySelector('#account-editor');
        element('h3', `Receive address · ${testnet ? 'Testnet' : 'Mainnet'}`, output); element('code', address, output);
        button('Show QR', output, () => showQR(address, 'Public receive address'));
      }));
      button('Cancel', editor, () => editor.replaceChildren()); label.focus();
    });
    button('New invoice', section, () => {
      editor.replaceChildren(); element('h3', `Project · ${account.name}`, editor);
      element('p', 'Activity unknown offline. One address per invoice. Use one issuing app per account; keep metadata for discovery across unused addresses.', editor);
      const label = field('Invoice label', editor); const amount = field('Amount in satoshis (optional)', editor);
      button('Create invoice', editor, () => update(current => {
        const saved = current.find(a => a.index === account.index);
        if (!saved) throw new Error('Account changed.');
        const issued = createInvoice(wallet, testnet, saved, label.value, amount.value);
        return { accounts: current.map(a => a.index === saved.index ? issued.account : a), result: { address: issued.address, invoice: issued.invoice } };
      }, ({address, invoice}) => {
        const output = document.querySelector('#account-editor'); element('code', address, output);
        button('Invoice QR', output, () => showQR(invoiceURI(address, invoice), 'Public invoice payment request'));
      }));
    });
    button('Export labels (BIP329)', section, () => {
      try { download(exportLabels(wallet, testnet, account), 'walletmanager-labels.jsonl', 'application/x-ndjson'); } catch (e) { report(e); }
    });
    for (const invoice of account.workflow?.invoices || []) {
      const row = element('div', null, section);
      element('p', `Invoice #${invoice.index} · ${invoice.label} · ${invoice.amountSats ?? 'Any amount'} sats · ${invoice.state} · Payment unknown`, row);
      const address = deriveKey(wallet, `${accountPath(account.index, testnet)}/0/${invoice.index}`, testnet).native;
      button('Invoice QR', row, () => showQR(invoiceURI(address, invoice), 'Public invoice payment request'));
      if (invoice.state === 'open') for (const [title,state] of [['Cancel invoice','cancelled'],['Expire invoice','expired'],['Archive invoice','archived']]) button(title, row, () => update(current => ({
        accounts: current.map(a => a.index !== account.index ? a : {...a, workflow: {...a.workflow, invoices: a.workflow.invoices.map(i => i.index === invoice.index ? {...i, state} : i)}}), result: null
      })));
    }
    if (account.workflow) cleanups.push(projectPayments(section,wallet,testnet,account,isCurrent));
    button('Public account descriptors', section, () => {
      try {
        editor.replaceChildren(); element('p', 'Sharing these descriptors exposes account addresses and history. Import receive and change in Watch-only / Travel; no spending keys are included.', editor);
        for (const descriptor of exportDescriptors(wallet, testnet, account.index)) element('pre', descriptor, editor).className = 'recovery-card';
      } catch (e) { report(e); }
    });
    button('Recovery card', section, () => {
      editor.replaceChildren(); const card = recoveryCard(wallet, testnet, account);
      element('h3', 'Recovery card', editor); element('pre', card, editor).className = 'recovery-card';
      button('Export recovery card', editor, () => download(card, 'walletmanager-recovery-card.txt', 'text/plain'));
      element('p', 'In a trusted compatible wallet, use the same network and account path. Compare its first receive address, not your words. A match checks derivation, not spending or a full backup.', editor);
      const candidate = field('Address from the other wallet', editor); const status = element('p', null, editor); status.setAttribute('role', 'status');
      candidate.oninput = () => { status.textContent = ''; };
      button('Compare address', editor, () => {
        const expected = deriveKey(wallet, `${accountPath(account.index, testnet)}/0/0`, testnet).native;
        status.textContent = matchesReferenceAddress(expected, candidate.value) ? 'Reference address matches.' : 'Does not match. Check wallet, passphrase, network and path.';
      });
    });
    const records = element('details', null, section); element('summary', `Address labels (${account.recent.length})`, records);
    for (const record of [...account.recent].reverse()) button(`#${record.index} ${record.label || 'Receive address'}`, records, () => {
      showQR(deriveKey(wallet, `${accountPath(account.index, testnet)}/0/${record.index}`, testnet).native, 'Public receive address');
    });
  }
  const controls = main.querySelector('#metadata');
  button('Export account metadata', controls, () => { try { download(metadata(wallet, testnet, store.load()), 'walletmanager-metadata.json', 'application/json'); } catch (e) { report(e); } });
  const inputLabel = element('label', 'Restore account metadata', controls); inputLabel.htmlFor = 'metadata-file';
  const input = element('input', null, controls); input.type = 'file'; input.id = 'metadata-file'; input.accept = '.json,application/json';
  input.onchange = async () => {
    const file = input.files[0]; if (!file) return;
    try {
      if (file.size > 8_000_000) throw new Error('Metadata file is too large.');
      const incoming = parseMetadata(await file.text(), wallet, testnet);
      const preview = mergeAccounts(store.load(), incoming);
      editor.replaceChildren(); element('h3', 'Review account metadata', editor);
      element('p', `${incoming.length} incoming accounts · ${incoming.reduce((n,a)=>n+(a.workflow?.invoices.length||0),0)} invoices · ${preview.length} accounts after merge. Existing indices will not decrease. Nothing is saved until confirmation.`, editor);
      button('Confirm metadata import', editor, () => update(current => ({ accounts: mergeAccounts(current, incoming), result: null })));
      button('Cancel metadata import', editor, () => editor.replaceChildren());
    } catch (e) { report(e); }
  };
  return () => cleanups.forEach(cleanup => cleanup());
}
