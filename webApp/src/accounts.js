import { validateWorkflow, mergeWorkflow, preservesWorkflow } from './workflows.js';
import { HDKey } from '@scure/bip32';
import { sha256 } from '@noble/hashes/sha2.js';
import { bytesToHex } from '@noble/hashes/utils.js';
import { deriveKey, integer } from './wallet.js';

export const cleanLabel = value => Array.from(String(value).trim().replace(/[\x00-\x1f\x7f-\x9f]/gu, '')).filter(char => char.codePointAt(0) < 0xd800 || char.codePointAt(0) > 0xdfff).slice(0, 60).join('');
export const accountPath = (index, testnet = false) => `m/84'/${testnet ? 1 : 0}'/${integer(index, 'Account')}'`;
export const matchesReferenceAddress = (expected, candidate) => [expected, expected.toUpperCase()].includes(candidate.trim());
export function identity(wallet) {
  if (wallet.mode !== 'bip39' || !wallet.seed) throw new Error('Open the wallet with standard BIP39 derivation for accounts. Legacy entropy recovery is separate in Advanced.');
  const root = HDKey.fromMasterSeed(wallet.seed);
  try { return { walletId: bytesToHex(sha256(new Uint8Array([...root.publicKey, ...root.chainCode]))), fingerprint: root.fingerprint.toString(16).padStart(8, '0') }; }
  finally { root.wipePrivateData(); root.chainCode.fill(0); }
}
function keys(object, fields) {
  if (!object || typeof object !== 'object' || Array.isArray(object) || Object.keys(object).sort().join('|') !== fields.sort().join('|')) throw new Error('Unexpected metadata fields.');
}
export function validateAccounts(accounts) {
  if (!Array.isArray(accounts) || accounts.length > 1000) throw new Error('Invalid accounts.');
  const indices = new Set();
  for (const account of accounts) {
    keys(account, ['index', 'name', 'nextAddressIndex', 'recent', ...(account.workflow ? ['workflow'] : [])]);
    if (account.workflow) validateWorkflow(account.workflow, account);
    for (const key of ['index', 'nextAddressIndex']) if (!Number.isInteger(account[key]) || account[key] < 0 || account[key] > 0x7fffffff) throw new Error('Invalid account index.');
    if (indices.has(account.index) || typeof account.name !== 'string' || !account.name || account.name !== cleanLabel(account.name)) throw new Error('Invalid account name or duplicate index.');
    indices.add(account.index);
    if (!Array.isArray(account.recent) || account.recent.length > 100000) throw new Error('Invalid address records.');
    let previous = -1;
    for (const record of account.recent) {
      keys(record, ['index', 'label']);
      if (!Number.isInteger(record.index) || record.index <= previous || record.index >= account.nextAddressIndex || typeof record.label !== 'string' || record.label !== cleanLabel(record.label)) throw new Error('Invalid address record.');
      previous = record.index;
    }
  }
  return accounts;
}
export function metadata(wallet, testnet, accounts) {
  const raw = JSON.stringify({ format: 'walletmanager-accounts', version: accounts.some(a => a.workflow) ? 2 : 1, walletId: identity(wallet).walletId, network: testnet ? 'testnet' : 'mainnet', accounts: validateAccounts(accounts) });
  if (new TextEncoder().encode(raw).length > 8_000_000) throw new Error('Metadata file is too large.');
  return raw;
}
export function parseMetadata(raw, wallet, testnet) {
  if (new TextEncoder().encode(raw).length > 8_000_000) throw new Error('Metadata file is too large.');
  const doc = JSON.parse(raw);
  keys(doc, ['format', 'version', 'walletId', 'network', 'accounts']);
  if (doc.format !== 'walletmanager-accounts' || ![1, 2].includes(doc.version) || doc.walletId !== identity(wallet).walletId || doc.network !== (testnet ? 'testnet' : 'mainnet')) throw new Error('Metadata belongs to a different wallet, passphrase or network, or has an unsupported format.');
  if ((doc.version === 2) !== doc.accounts.some(a => a.workflow)) throw new Error('Invalid metadata version.');
  return validateAccounts(doc.accounts);
}
export function mergeAccounts(current, incoming) {
  validateAccounts(current); validateAccounts(incoming);
  const result = new Map(current.map(account => [account.index, structuredClone(account)]));
  for (const account of incoming) {
    const old = result.get(account.index);
    if (!old) { result.set(account.index, structuredClone(account)); continue; }
    const records = new Map(old.recent.map(record => [record.index, record]));
    for (const record of account.recent) {
      if (records.has(record.index) && records.get(record.index).label !== record.label) throw new Error('Conflicting address label.');
      records.set(record.index, record);
    }
    if (old.workflow || account.workflow) old.workflow = mergeWorkflow(old.workflow, account.workflow);
    old.nextAddressIndex = Math.max(old.nextAddressIndex, account.nextAddressIndex);
    old.recent = [...records.values()].sort((a, b) => a.index - b.index);
  }
  return validateAccounts([...result.values()].sort((a, b) => a.index - b.index));
}
export function issueAddress(wallet, testnet, account, label) {
  identity(wallet); validateAccounts([account]);
  if (account.nextAddressIndex >= 0x7fffffff || account.recent.length >= 100000) throw new Error('Address index exhausted.');
  const address = deriveKey(wallet, `${accountPath(account.index, testnet)}/0/${account.nextAddressIndex}`, testnet).native;
  return { address, account: { ...account, nextAddressIndex: account.nextAddressIndex + 1, recent: [...account.recent, { index: account.nextAddressIndex, label: cleanLabel(label) }] } };
}
export function recoveryCard(wallet, testnet, account) {
  validateAccounts([account]);
  const path = accountPath(account.index, testnet);
  return `WalletManager recovery card v1\nAccount: ${account.name}\nNetwork: ${testnet ? 'Testnet' : 'Mainnet'}\nType: Native SegWit (BIP84 / P2WPKH)\nRoot fingerprint: ${identity(wallet).fingerprint}\nAccount path: ${path}\nReference address path: ${path}/0/0\nReference address: ${deriveKey(wallet, `${path}/0/0`, testnet).native}\nNext receive index: ${account.nextAddressIndex}\nBIP39 passphrase required: ${wallet.usesPassphrase ? 'yes, use the original' : 'no'}\nMetadata only. Keep the recovery words and any passphrase separately. Do not share publicly.`;
}
export class AccountStore {
  constructor(wallet, testnet, storage = localStorage) {
    this.wallet = wallet; this.testnet = testnet; this.storage = storage;
    this.key = `walletmanager-accounts-v1-${testnet ? 'testnet' : 'mainnet'}-${identity(wallet).walletId}`;
  }
  load() { const raw = this.storage.getItem(this.key); return raw === null ? [] : parseMetadata(raw, this.wallet, this.testnet); }
  // The caller must hold a Web Lock across load/derive/save. localStorage alone is not a cross-tab CAS.
  save(expected, accounts) {
    if (JSON.stringify(this.load()) !== JSON.stringify(expected)) throw new Error('Metadata changed. Reopen this screen.');
    validateAccounts(accounts);
    for (const old of expected) {
      const next = accounts.find(item => item.index === old.index);
      if (!next || !preservesWorkflow(old.workflow, next.workflow) || next.nextAddressIndex < old.nextAddressIndex || old.recent.some(record => !next.recent.some(item => item.index === record.index && item.label === record.label))) throw new Error('Receive indices or labels cannot be removed.');
    }
    const raw = metadata(this.wallet, this.testnet, accounts);
    this.storage.setItem(this.key, raw);
    if (this.storage.getItem(this.key) !== raw) throw new Error('Could not verify metadata write.');
  }
  async update(operation) {
    if (!navigator.locks) throw new Error('This browser cannot safely coordinate account writes. Use a browser with Web Locks support.');
    return navigator.locks.request(this.key, async () => {
      const old = this.load(); const { accounts, result } = operation(old);
      this.save(old, accounts); return result;
    });
  }
}
