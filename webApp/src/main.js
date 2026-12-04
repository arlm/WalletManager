import { watchScreen } from './watch-screen.js';
import { derivedScreen } from './derived-screen.js';
import { accountScreen } from './account-screen.js';
import QRCode from 'qrcode';
import { dictionaries, normalize, importMnemonic, destroyWallet, rootKeys, deriveKey, hdBatch, accountBatch, childMnemonic, seedQR, decodeSeedQR } from './wallet.js';
import { scanImage, startCamera } from './scanner.js';
import '@material/web/button/filled-button.js';
import '@material/web/button/outlined-button.js';
import '@material/web/button/text-button.js';
import '@material/web/textfield/outlined-text-field.js';
import '@material/web/switch/switch.js';
import '@material/web/ripple/ripple.js';
import '@fontsource/roboto/latin-400.css';
import '@fontsource/roboto/latin-500.css';
import '@fontsource/roboto/latin-700.css';
import '@fontsource/roboto/latin-ext-400.css';
import '@fontsource/roboto/latin-ext-500.css';
import '@fontsource/roboto/latin-ext-700.css';
import './style.css';
import icon from '../icons/icon-192.png';

const routes = [
  ['Input', 'mnemonic', 'Enter Mnemonic'], ['Input', 'scan', 'Scan QR-Code'],
  ['Accounts', 'wallet-accounts', 'Bitcoin accounts'],
  ['Accounts', 'derived', 'Derived wallets'],
  ['Accounts', 'watch', 'Watch-only / Travel'],
  ['Advanced', 'seedqr', 'SeedQR Creation'], ['Advanced', 'child', 'Derived wallet (BIP85)'],
  ['Advanced', 'hd', 'HD Wallet'], ['Advanced', 'accounts', 'Accounts'],
  ['Advanced', 'segwit', 'SegWit Keys'], ['Advanced', 'native', 'P2WPKH Accounts'],
  ['Advanced', 'nested', 'P2WPKH-nested-in-P2SH Accounts']
];
let wallet = null;
let language = 'English';
let words = [];
let testnet = false;
let stopCamera = () => {};
let renderVersion = 0;
let disposeScreen = () => {};
const app = document.querySelector('#app');
const icons = {
  mnemonic: 'M4 5h16v14H4z M8 9h8 M8 13h5',
  scan: 'M8 3H3v5 M16 3h5v5 M3 16v5h5 M21 16v5h-5 M7 12h10',
  seedqr: 'M3 3h6v6H3z M15 3h6v6h-6z M3 15h6v6H3z M15 15h2v2h-2z M19 19h2v2h-2z M19 13h2v4 M13 19h4v2',
  watch: 'M3 6h18v14H3z M15 11h6v5h-6z',
  derived: 'M14 4a5 5 0 1 1-3 9L4 20H1v-3l7-7a5 5 0 0 1 6-6z',
  child: 'M14 4a5 5 0 1 1-3 9L4 20H1v-3l7-7a5 5 0 0 1 6-6z M16 7h.01',
  hd: 'M10 3h4v4h-4z M3 17h4v4H3z M10 17h4v4h-4z M17 17h4v4h-4z M12 7v5 M5 17v-5h14v5 M12 12v5',
  'wallet-accounts': 'M3 6h18v14H3z M15 11h6v5h-6z',
  accounts: 'M3 6h18v14H3z M3 6l14-3v3 M15 11h6v5h-6z',
  segwit: 'M12 3l8 3v6c0 5-8 9-8 9s-8-4-8-9V6z M8 12l3 3 5-6',
  native: 'M3 6h18v14H3z M7 10h10 M7 14h6',
  nested: 'M3 3h13v13H3z M8 8h13v13H8z'
};
const svg = path => `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${path.split(' M').map((p, i) => `<path d="${i ? 'M' : ''}${p}"/>`).join('')}</svg>`;
app.innerHTML = `<a class="skip-link" href="#main">Skip to content</a><div id="scrim" hidden></div><aside id="drawer"><a class="brand" href="#mnemonic"><img src="${icon}" alt="">WalletManager</a><p class="eyebrow">WALLET TOOLS</p><nav aria-label="Wallet tools"></nav><p class="privacy">On this device only<br><small>Your keys stay in this tab.</small></p></aside><div class="workspace"><header><button id="menu" class="icon-button" aria-label="Open navigation" aria-controls="drawer" aria-expanded="false">${svg('M4 6h16 M4 12h16 M4 18h16')}</button><span class="app-title">Wallet workspace</span><span id="status" class="status">No mnemonic imported</span><md-text-button id="clear" hidden>Clear wallet</md-text-button></header><main id="main" tabindex="-1"></main></div><dialog aria-labelledby="qr-title"><h2 id="qr-title">Key QR-Code</h2><canvas></canvas><p>Keep this QR code private if it contains a private key.</p><md-text-button id="close-qr">Close</md-text-button></dialog>`;
const nav = app.querySelector('nav');
let group;
for (const [section, route, title] of routes) {
  if (group !== section) { const heading = document.createElement('p'); heading.className = 'nav-heading'; heading.textContent = section; nav.append(heading); group = section; }
  const link = document.createElement('a'); link.href = `#${route}`; link.innerHTML = `${svg(icons[route])}<span>${title}</span><md-ripple></md-ripple>`; nav.append(link);
}
const menu = document.querySelector('#menu');
const drawer = document.querySelector('#drawer');
const scrim = document.querySelector('#scrim');
function closeDrawer() {
  drawer.classList.remove('open'); menu.setAttribute('aria-expanded', 'false'); scrim.hidden = true;
  drawer.removeAttribute('role'); drawer.removeAttribute('aria-modal');
}
menu.onclick = () => {
  if (drawer.classList.contains('open')) { closeDrawer(); return; }
  drawer.classList.add('open'); menu.setAttribute('aria-expanded', 'true'); scrim.hidden = false;
  drawer.setAttribute('role', 'dialog'); drawer.setAttribute('aria-modal', 'true'); drawer.setAttribute('aria-label', 'Navigation');
  drawer.querySelector('a').focus();
};
scrim.onclick = () => { closeDrawer(); menu.focus(); };
document.addEventListener('keydown', event => {
  if (!drawer.classList.contains('open')) return;
  if (event.key === 'Escape') { closeDrawer(); menu.focus(); }
  if (event.key === 'Tab') {
    const links = [...drawer.querySelectorAll('a')];
    if (event.shiftKey && document.activeElement === links[0]) { event.preventDefault(); links.at(-1).focus(); }
    else if (!event.shiftKey && document.activeElement === links.at(-1)) { event.preventDefault(); links[0].focus(); }
  }
});
nav.onclick = event => { if (event.target.closest('a')) { closeDrawer(); requestAnimationFrame(() => main.focus()); } };
matchMedia('(min-width: 1000px)').addEventListener('change', closeDrawer);
const main = document.querySelector('#main');
document.querySelector('.skip-link').onclick = event => { event.preventDefault(); main.focus(); };
const dialog = document.querySelector('dialog');
main.addEventListener('input', clearDerivationResults);
main.addEventListener('change', clearDerivationResults);
function clearDerivationResults(event) {
  if (!event.target.closest('#derive-form, #child-form')) return;
  closeQR();
  document.querySelector('#results')?.replaceChildren();
}
let qrVersion = 0;
const closeQR = () => { qrVersion++; dialog.close(); const canvas = dialog.querySelector('canvas'); canvas.getContext('2d').clearRect(0, 0, canvas.width, canvas.height); };
document.querySelector('#close-qr').onclick = closeQR;
dialog.addEventListener('cancel', closeQR);
document.addEventListener('visibilitychange', () => { if (document.hidden) closeQR(); });
function clearWallet() {
  destroyWallet(wallet); wallet = null; words = []; testnet = false; closeQR();
  document.querySelector('#status').textContent = 'No mnemonic imported';
  document.querySelector('#clear').hidden = true; render();
}
document.querySelector('#clear').onclick = clearWallet;
window.addEventListener('pagehide', clearWallet);
window.addEventListener('hashchange', () => { closeQR(); render(); });
function renderWords() {
  const list = document.querySelector('#words'); list.replaceChildren();
  words.forEach((word, i) => {
    const chip = document.createElement('button'); chip.type = 'button'; chip.textContent = `${i + 1}. ${word} ×`; chip.disabled = !!wallet;
    chip.setAttribute('aria-label', `Remove word ${i + 1}: ${word}`);
    chip.onclick = () => { words.splice(i, 1); renderWords(); }; chip.append(document.createElement('md-ripple')); list.append(chip);
  });
  document.querySelector('#count').textContent = `${words.length} / 24 words`;
  let valid = false;
  try { const candidate = importMnemonic(words.join(' '), language); candidate.entropy.fill(0); valid = true; } catch { /* Incomplete input is expected. */ }
  document.querySelector('#import').disabled = !!wallet || !valid;
  document.querySelector('#validation').textContent = wallet ? 'Mnemonic imported. Clear the wallet to start again.' : valid ? 'Checksum valid. Ready to import.' : words.length ? 'Add 12, 15, 18, 21 or 24 valid words with a matching checksum.' : '';
  document.querySelector('#reset').disabled = !!wallet || !words.length;
}
function mnemonicScreen() {
  main.innerHTML = `<p class="eyebrow">BIP39 · INPUT</p><h1>Enter Mnemonic</h1><p class="intro">Validate your recovery words and open your wallet tools.</p><p class="notice">Previous WalletManager versions used a different derivation. Recover those keys explicitly in Advanced; the same words can produce a different wallet.</p><section><label for="language">Mnemonic language</label><select id="language"></select><form id="word-form" autocomplete="off"><label for="word">Add a word</label><div class="input-row"><input id="word" list="suggestions" autocomplete="off" autocapitalize="none" spellcheck="false" placeholder="Start typing a mnemonic word"><md-filled-button type="submit">Add</md-filled-button></div><datalist id="suggestions"></datalist></form><label for="phrase">Or paste a complete mnemonic</label><textarea id="phrase" rows="3" autocomplete="off" autocapitalize="none" spellcheck="false" placeholder="Words separated by spaces"></textarea><md-outlined-button id="use-phrase">Use these words</md-outlined-button><p id="count" class="eyebrow"></p><div id="words" class="words"></div><p id="validation" role="status"></p><p id="error" role="alert"></p><div class="seed-settings"><details><summary>Advanced derivation and legacy recovery</summary><label for="mode">Seed derivation</label><select id="mode"><option value="bip39">Standard BIP39 · PBKDF2</option><option value="android">Legacy entropy recovery (advanced)</option></select><p class="supporting">Choose the same derivation as the wallet you want to recover. These modes produce different keys. Earlier web and advanced native tools supported entropy recovery at every valid phrase length.</p></details><md-outlined-text-field id="passphrase" label="BIP39 passphrase (optional)" type="password" autocomplete="off"></md-outlined-text-field></div><div class="actions"><md-outlined-button id="reset">Reset</md-outlined-button><md-filled-button id="import">Import mnemonic</md-filled-button></div></section><p class="footnote">Recovery words and keys stay in memory. Account labels and receive indices persist locally; export them before clearing browser data.</p>`;
  const mode = document.querySelector('#mode');
  mode.value = wallet?.mode || 'bip39';
  mode.onchange = () => { document.querySelector('#passphrase').hidden = mode.value !== 'bip39'; document.querySelector('#passphrase').value = ''; };
  const select = document.querySelector('#language');
  Object.keys(dictionaries).forEach(name => { const option = new Option(name, name); select.add(option); });
  select.value = language; select.disabled = !!wallet;
  const input = document.querySelector('#word');
  const suggestions = document.querySelector('#suggestions');
  input.oninput = () => { suggestions.replaceChildren(); if (!input.value.trim()) return; dictionaries[language].filter(w => w.startsWith(normalize(input.value))).slice(0, 30).forEach(w => suggestions.append(new Option(w, w))); };
  select.onchange = () => { language = select.value; words = []; input.value = ''; suggestions.replaceChildren(); document.querySelector('#phrase').value = ''; renderWords(); };
  const report = message => { document.querySelector('#error').textContent = message; };
  document.querySelector('#word-form').onsubmit = event => {
    event.preventDefault(); const value = normalize(input.value);
    const matches = dictionaries[language].filter(w => w.startsWith(value));
    const word = dictionaries[language].includes(value) ? value : matches.length === 1 ? matches[0] : null;
    if (!value || !word || words.length >= 24) { report('Choose a dictionary word. A mnemonic may contain at most 24 words.'); return; }
    words.push(word); input.value = ''; suggestions.replaceChildren(); report(''); renderWords(); input.focus();
  };
  document.querySelector('#use-phrase').onclick = () => {
    const candidate = normalize(document.querySelector('#phrase').value).split(' ').filter(Boolean);
    if (!candidate.length || candidate.length > 24 || candidate.some(w => !dictionaries[language].includes(w))) { report('Enter at most 24 words from the selected language.'); return; }
    words = candidate; document.querySelector('#phrase').value = ''; report(''); renderWords();
  };
  document.querySelector('#reset').onclick = () => { words = []; input.value = ''; document.querySelector('#phrase').value = ''; document.querySelector('#passphrase').value = ''; report(''); renderWords(); };
  document.querySelector('#import').onclick = () => {
    try { wallet = importMnemonic(words.join(' '), language, { mode: mode.value, passphrase: document.querySelector('#passphrase').value }); document.querySelector('#status').textContent = 'Mnemonic imported'; document.querySelector('#clear').hidden = false; render(); }
    catch (error) { report(error.message); }
  };
  if (wallet) main.querySelectorAll('input, textarea, #word-form md-filled-button, #use-phrase, #mode, #passphrase').forEach(el => { el.disabled = true; });
  if (wallet) { const open = document.createElement('md-filled-button'); open.href = '#wallet-accounts'; open.textContent = 'Open accounts'; main.append(open); }
  renderWords();
}
function render() {
  disposeScreen(); disposeScreen = () => {}; stopCamera(); stopCamera = () => {}; renderVersion++;
  const route = location.hash.slice(1) || 'mnemonic';
  document.title = `${routes.find(entry => entry[1] === route)?.[2] || 'Wallet tools'} · WalletManager`;
  nav.querySelectorAll('a').forEach(a => { if (a.hash === `#${route}`) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); });
  if (route === 'mnemonic') mnemonicScreen();
  else if (route === 'wallet-accounts') {
    heading('BITCOIN ACCOUNTS', 'Bitcoin accounts', 'Create accounts and public receiving addresses with a recovery card.');
    if (requireWallet()) { const version = renderVersion; disposeScreen = accountScreen({ main, wallet, testnet, showQR, refresh: render, bindNetwork, networkControl, isCurrent: () => version === renderVersion }); }
  }
  else if (route === 'watch') {
    heading('PUBLIC ACCOUNT', 'Watch-only / Travel', 'Follow addresses and close a travel wallet without spending keys.');
    main.innerHTML += networkControl(); bindNetwork(render);
    const version = renderVersion; disposeScreen = watchScreen(main, testnet, () => version === renderVersion);
  }
  else if (route === 'hd') hdScreen();
  else if (route === 'scan') scanScreen();
  else if (route === 'seedqr') seedQRScreen();
  else if (route === 'derived') guidedChildScreen();
  else if (route === 'child') childScreen();
  else if (['accounts', 'native', 'nested'].includes(route)) accountsScreen(route);
  else if (route === 'segwit') segwitScreen();
  else { heading('WALLET TOOLS', 'Page not found', 'Choose a tool from the navigation.'); }
}
function heading(eyebrow, title, description) {
  main.innerHTML = `<p class="eyebrow">${eyebrow}</p><h1>${title}</h1><p class="intro">${description}</p>`;
}
function requireWallet() {
  if (wallet) return true;
  main.innerHTML += `<section class="empty-state">${svg(icons.hd)}<h2>Start with your mnemonic</h2><p>Import your recovery words to unlock this tool.</p><md-filled-button href="#mnemonic">Enter Mnemonic</md-filled-button></section>`;
  return false;
}
function networkControl() {
  if (!wallet) return `<div class="network-row"><span>Bitcoin network</span><label class="switch-label">Mainnet<md-switch id="network" aria-label="Use testnet" ${testnet ? 'selected' : ''}></md-switch>Testnet3</label></div><p>Public account · ${testnet ? 'Testnet3' : 'Mainnet'}. No mnemonic needed.</p>`;
  return `<div class="network-row"><span>Bitcoin network</span><label class="switch-label">Mainnet<md-switch id="network" aria-label="Use testnet" ${testnet ? 'selected' : ''}></md-switch>Testnet</label></div><p class="notice">${wallet.mode === 'bip39' ? 'Standard BIP39 seed' : 'Android compatible entropy'} · ${testnet ? 'Testnet' : 'Mainnet'}. ${wallet.mode === 'bip39' ? 'BIP39 passphrase is applied when importing.' : 'Produces different keys from standard BIP39 wallets.'}</p>`;
}
function bindNetwork(refresh) {
  document.querySelector('#network').onchange = event => { testnet = event.target.selected; closeQR(); refresh(); };
}
function numberField(id, label, value = 0, max = 2147483647) {
  return `<md-outlined-text-field id="${id}" label="${label}" type="number" min="0" max="${max}" step="1" value="${value}" required></md-outlined-text-field>`;
}
const changeControl = `<label for="change">Address chain</label><select id="change"><option value="0">External · receiving</option><option value="1">Internal · change</option></select>`;
function reportError(error) {
  document.querySelector('#error').textContent = error?.message || String(error);
}
function outputValue(container, label, value, { qr = true } = {}) {
  const row = document.createElement('div'); row.className = 'key';
  const title = document.createElement('h3'); title.textContent = label;
  const code = document.createElement('code'); code.textContent = value;
  row.append(title, code);
  if (qr) {
    const button = document.createElement('md-outlined-button');
    button.textContent = `Show ${label.toLowerCase()} QR`;
    button.onclick = () => showQR(value, `${label} QR-Code`);
    row.append(button);
  }
  container.append(row);
}
async function showQR(value, title = 'Key QR-Code') {
  const version = renderVersion;
  const request = ++qrVersion;
  const temporary = document.createElement('canvas');
  try {
    await QRCode.toCanvas(temporary, value instanceof Uint8Array ? [{ data: value, mode: 'byte' }] : value, { scale: 8, margin: 4, errorCorrectionLevel: 'M' });
    if (version !== renderVersion || request !== qrVersion || document.hidden) return;
    const canvas = dialog.querySelector('canvas');
    canvas.width = temporary.width; canvas.height = temporary.height;
    canvas.getContext('2d').drawImage(temporary, 0, 0);
    document.querySelector('#qr-title').textContent = title;
    dialog.showModal();
  } catch { if (version === renderVersion && document.querySelector('#error')) reportError('Could not render the QR code. Try again.'); }
  finally { temporary.width = 0; temporary.height = 0; if (value instanceof Uint8Array) value.fill(0); }
}
function renderDerived(container, derived, { expanded = false } = {}) {
  const card = document.createElement('details'); card.className = 'derived-card'; card.open = expanded;
  const summary = document.createElement('summary'); summary.textContent = derived.path;
  card.append(summary); container.append(card);
  outputValue(card, 'Derivation path', derived.path);
  if (derived.address) outputValue(card, 'Address', derived.address);
  if (derived.legacy) outputValue(card, 'Legacy address', derived.legacy);
  if (derived.native) outputValue(card, 'Native SegWit address', derived.native);
  if (derived.nested) outputValue(card, 'Nested SegWit address', derived.nested);
  outputValue(card, 'Public key', derived.publicHex);
  const privateDetails = document.createElement('details');
  privateDetails.innerHTML = '<summary>Reveal private key</summary>';
  outputValue(privateDetails, 'Private key WIF', derived.wif);
  card.append(privateDetails);
}
function hdScreen() {
  heading('BIP32 · HIERARCHICAL DETERMINISTIC', 'HD Wallet', 'Explore your root keys and derive a batch of accounts.');
  if (!requireWallet()) return;
  main.innerHTML += `<section>${networkControl()}<details><summary>HD Wallet Root Key</summary><div id="keys"></div></details></section><section><h2>Accounts & batch generation</h2><p>Derive non-hardened accounts at m/account/change/address.</p><form id="derive-form"><div class="field-grid">${numberField('account', 'Wallet / Account')}${numberField('address', 'Address')}${numberField('count-input', 'Accounts to Generate', 1, 100)}<div>${changeControl}</div></div><p id="path" class="path"></p><p id="error" role="alert"></p><div class="actions"><md-filled-button type="submit">Generate accounts</md-filled-button></div></form><div id="results" aria-live="polite"></div></section>`;
  bindNetwork(hdScreen);
  const keys = rootKeys(wallet, testnet);
  const secretRoot = document.createElement('details'); secretRoot.innerHTML = '<summary>Reveal private root (advanced)</summary>'; document.querySelector('#keys').append(secretRoot);
  outputValue(secretRoot, 'Private key', keys.privateKey, { qr: false });
  outputValue(document.querySelector('#keys'), 'Public key', keys.publicKey);
  const updatePath = () => { document.querySelector('#path').textContent = `Path: m/${document.querySelector('#account').value}/${document.querySelector('#change').value}/${document.querySelector('#address').value}`; };
  document.querySelector('#derive-form').oninput = updatePath;
  document.querySelector('#change').onchange = updatePath;
  updatePath();
  document.querySelector('#derive-form').onsubmit = event => {
    event.preventDefault(); const results = document.querySelector('#results'); results.replaceChildren(); reportError('');
    try {
      const rows = hdBatch(wallet, { testnet, account: document.querySelector('#account').value, address: document.querySelector('#address').value, change: document.querySelector('#change').value, count: document.querySelector('#count-input').value });
      rows.forEach(row => renderDerived(results, row, { expanded: rows.length === 1 }));
    } catch (error) { reportError(error); }
  };
}
function accountsScreen(route) {
  const purpose = { accounts: 44, native: 84, nested: 49 }[route];
  const title = { 44: 'Accounts', 84: 'P2WPKH Accounts', 49: 'P2WPKH-nested-in-P2SH Accounts' }[purpose];
  heading(`BIP${purpose} · BITCOIN ACCOUNTS`, title, { 44: 'Legacy P2PKH addresses for your wallet.', 84: 'Native SegWit addresses with Bech32 encoding.', 49: 'SegWit addresses wrapped in P2SH.' }[purpose]);
  if (!requireWallet()) return;
  main.innerHTML += `<section>${networkControl()}<form id="derive-form"><div class="field-grid">${numberField('account', 'Account')}${numberField('start', 'Starting address')}${numberField('count-input', 'Address count', 5, 100)}<div>${changeControl}</div></div><p class="supporting">Generate up to 100 addresses. Account and coin levels use hardened derivation.</p><p id="error" role="alert"></p><div class="actions"><md-filled-button type="submit">Generate addresses</md-filled-button></div></form></section><section id="results" hidden aria-live="polite"></section>`;
  bindNetwork(() => accountsScreen(route));
  document.querySelector('#derive-form').onsubmit = event => {
    event.preventDefault(); const results = document.querySelector('#results'); results.replaceChildren(); results.hidden = true; reportError('');
    try {
      const batch = accountBatch(wallet, { purpose, testnet, account: document.querySelector('#account').value, start: document.querySelector('#start').value, change: document.querySelector('#change').value, count: document.querySelector('#count-input').value });
      const title = document.createElement('h2'); title.textContent = `Account ${batch.accountPath}`; results.append(title);
      outputValue(results, 'Account path', batch.accountPath);
      outputValue(results, 'Account public key', batch.publicKey);
      const secret = document.createElement('details'); secret.innerHTML = '<summary>Reveal account private key</summary>'; results.append(secret);
      outputValue(secret, 'Account private key', batch.privateKey);
      batch.addresses.forEach(row => renderDerived(results, row, { expanded: true }));
      results.hidden = false;
    } catch (error) { reportError(error); }
  };
}
function segwitScreen() {
  heading('BIP141 · SEGREGATED WITNESS', 'SegWit Keys', 'Inspect a derived key and its native and nested SegWit outputs.');
  if (!requireWallet()) return;
  main.innerHTML += `<section>${networkControl()}<form id="derive-form"><md-outlined-text-field id="custom-path" label="Derivation path" value="m/84'/${testnet ? 1 : 0}'/0'/0/0" required></md-outlined-text-field><p id="error" role="alert"></p><div class="actions"><md-filled-button type="submit">Derive SegWit key</md-filled-button></div></form><div id="results" aria-live="polite"></div></section>`;
  bindNetwork(segwitScreen);
  document.querySelector('#derive-form').onsubmit = event => {
    event.preventDefault(); const results = document.querySelector('#results'); results.replaceChildren(); reportError('');
    try {
      const derived = deriveKey(wallet, document.querySelector('#custom-path').value.trim(), testnet);
      renderDerived(results, derived, { expanded: true });
      outputValue(results, 'Witness output script / redeemScript', derived.script);
      outputValue(results, 'Nested scriptPubKey', derived.nestedScript);
      outputValue(results, 'Nested scriptSig', derived.scriptSig);
    } catch (error) { reportError(error); }
  };
}
function seedQRScreen() {
  heading('SEEDQR · RECOVERY BACKUP', 'SeedQR Creation', 'Encode your recovery words as a Standard or Compact SeedQR.');
  if (!requireWallet()) return;
  main.innerHTML += `<section><p class="notice">A SeedQR contains your recovery secret. Anyone who can scan it can recover the mnemonic.</p><label for="qr-format">SeedQR format</label><select id="qr-format"><option value="standard">Standard SeedQR · numeric indices</option><option value="compact">CompactSeedQR · raw entropy bytes</option></select><p class="supporting">English 12- or 24-word mnemonics. The BIP39 passphrase is never included.</p><p id="error" role="alert"></p><div class="actions"><md-filled-button id="make-seedqr">Show SeedQR</md-filled-button></div></section>`;
  document.querySelector('#make-seedqr').onclick = () => {
    reportError('');
    try { showQR(seedQR(wallet, document.querySelector('#qr-format').value === 'compact'), 'Recovery SeedQR'); }
    catch (error) { reportError(error); }
  };
}
function guidedChildScreen() {
  heading('BIP85 · GUIDED RECOVERY', 'Derived wallets', 'Create, recreate and check a separate child recovery phrase.');
  if (!requireWallet()) return;
  const version=renderVersion;
  disposeScreen = derivedScreen({main,wallet,showQR,isCurrent:()=>version===renderVersion});
}
function childScreen() {
  heading('BIP85 · DETERMINISTIC ENTROPY', 'Derived wallet (BIP85)', 'Generate a separate recovery mnemonic from your wallet root.');
  if (!requireWallet()) return;
  main.innerHTML += `<section><p class="notice">Uses your imported wallet’s ${wallet.mode === 'bip39' ? 'standard BIP39 seed' : 'Android compatible entropy'}. Keep the child language, word count and index to reproduce the same mnemonic.</p><form id="child-form"><label for="child-language">Child mnemonic language</label><select id="child-language">${Object.keys(dictionaries).map(name => `<option>${name}</option>`).join('')}</select><div class="field-grid"><div><label for="child-length">Child word count</label><select id="child-length">${[12, 15, 18, 21, 24].map(count => `<option>${count}</option>`).join('')}</select></div>${numberField('child-index', 'Child index')}</div><p id="error" role="alert"></p><div class="actions"><md-filled-button type="submit">Generate child mnemonic</md-filled-button></div></form><div id="results" aria-live="polite"></div></section>`;
  document.querySelector('#child-form').onsubmit = event => {
    event.preventDefault(); const results = document.querySelector('#results'); results.replaceChildren(); reportError('');
    try {
      const child = childMnemonic(wallet, { language: document.querySelector('#child-language').value, count: Number(document.querySelector('#child-length').value), index: document.querySelector('#child-index').value });
      outputValue(results, 'Child derivation path', child.path);
      outputValue(results, 'Child mnemonic', child.mnemonic);
    } catch (error) { reportError(error); }
  };
}
function scanScreen() {
  heading('QR IMPORT · CAMERA OR IMAGE', 'Scan QR-Code', 'Read a mnemonic or SeedQR locally, then review the words before importing.');
  if (wallet) {
    main.innerHTML += '<section><h2>A wallet is already imported</h2><p>Clear the current wallet before scanning another mnemonic.</p></section>';
    return;
  }
  main.innerHTML += `<section><label for="scan-language">Mnemonic QR language</label><select id="scan-language">${Object.keys(dictionaries).map(name => `<option>${name}</option>`).join('')}</select><p class="supporting">Standard SeedQR and CompactSeedQR always use English.</p><video id="camera" muted playsinline hidden aria-label="Camera preview"></video><div class="actions"><md-outlined-button id="stop-camera" disabled>Stop camera</md-outlined-button><md-filled-button id="start-camera">Start camera</md-filled-button></div><div class="divider"><span>or choose an image</span></div><label for="qr-image">QR image</label><input id="qr-image" type="file" accept="image/*"><p id="scan-status" role="status"></p><label for="qr-payload">Or paste mnemonic / Standard SeedQR data</label><textarea id="qr-payload" rows="3" autocomplete="off" autocapitalize="none" spellcheck="false"></textarea><p id="error" role="alert"></p><div class="actions"><md-filled-button id="read-payload">Review QR data</md-filled-button></div></section>`;
  const version = renderVersion;
  const video = document.querySelector('#camera');
  const start = document.querySelector('#start-camera');
  const stop = document.querySelector('#stop-camera');
  const status = document.querySelector('#scan-status');
  document.querySelector('#scan-language').value = language;
  const stopPreview = () => { stopCamera(); stopCamera = () => {}; video.hidden = true; start.disabled = false; stop.disabled = true; status.textContent = ''; };
  const accept = payload => {
    if (version !== renderVersion) return;
    try {
      const selectedLanguage = typeof payload === 'string' && !/^\d+$/.test(payload.trim()) ? document.querySelector('#scan-language').value : 'English';
      const mnemonic = decodeSeedQR(payload, selectedLanguage);
      language = selectedLanguage; words = mnemonic.split(' '); stopPreview();
      location.hash = 'mnemonic';
    } catch (error) { stopPreview(); reportError(error); }
  };
  start.onclick = () => {
    stopPreview(); reportError(''); start.disabled = true; stop.disabled = false; video.hidden = false;
    status.textContent = 'Waiting for camera and a readable QR code…';
    stopCamera = startCamera(video, accept, message => { if (version === renderVersion) { stopPreview(); reportError(message); } });
  };
  stop.onclick = stopPreview;
  document.querySelector('#qr-image').onchange = async event => {
    const file = event.target.files[0]; if (!file) return;
    stopPreview(); reportError(''); status.textContent = 'Reading QR image…';
    try { const payload = await scanImage(file); accept(payload); }
    catch (error) { if (version === renderVersion) { status.textContent = ''; reportError(error); } }
    finally { event.target.value = ''; }
  };
  document.querySelector('#read-payload').onclick = () => accept(document.querySelector('#qr-payload').value);
}
render();
