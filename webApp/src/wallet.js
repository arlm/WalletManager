import { entropyToMnemonic, mnemonicToEntropy, mnemonicToSeedSync, validateMnemonic } from '@scure/bip39';
import { HDKey } from '@scure/bip32';
import { p2pkh, p2sh, p2wpkh, WIF } from '@scure/btc-signer/payment.js';
import { NETWORK, TEST_NETWORK } from '@scure/btc-signer/utils.js';
import { hmac } from '@noble/hashes/hmac.js';
import { sha512 } from '@noble/hashes/sha2.js';
import { bytesToHex } from '@noble/hashes/utils.js';
import { wordlist as english } from '@scure/bip39/wordlists/english.js';
import { wordlist as portuguese } from '@scure/bip39/wordlists/portuguese.js';
import { wordlist as spanish } from '@scure/bip39/wordlists/spanish.js';

export const dictionaries = { English: english, Português: portuguese, Español: spanish };
export const normalize = value => value.normalize('NFKD').toLowerCase().trim().split(/\s+/u).filter(Boolean).join(' ');
const lengths = [12, 15, 18, 21, 24];
const versions = {
  32: [{ private: 0x0488ade4, public: 0x0488b21e }, { private: 0x04358394, public: 0x043587cf }],
  44: [{ private: 0x0488ade4, public: 0x0488b21e }, { private: 0x04358394, public: 0x043587cf }],
  49: [{ private: 0x049d7878, public: 0x049d7cb2 }, { private: 0x044a4e28, public: 0x044a5262 }],
  84: [{ private: 0x04b2430c, public: 0x04b24746 }, { private: 0x045f18bc, public: 0x045f1cf6 }]
};
export function importMnemonic(value, language, { mode = 'bip39', passphrase = '' } = {}) {
  const mnemonic = normalize(value);
  const dictionary = dictionaries[language];
  if (!dictionary || !validateMnemonic(mnemonic, dictionary)) throw new Error('Use 12, 15, 18, 21 or 24 words from the selected language with a valid checksum.');
  if (!['android', 'bip39'].includes(mode)) throw new Error('Choose a supported seed derivation.');
  if (mode === 'android' && passphrase) throw new Error('A passphrase requires standard BIP39 derivation.');
  return {
    words: mnemonic.split(' '), language, mode, usesPassphrase: mode === 'bip39' && passphrase.length > 0,
    entropy: mnemonicToEntropy(mnemonic, dictionary),
    seed: mode === 'bip39' ? mnemonicToSeedSync(mnemonic, passphrase) : null
  };
}
export function destroyWallet(wallet) {
  wallet?.entropy.fill(0);
  wallet?.seed?.fill(0);
  if (wallet) wallet.words = [];
}
function root(wallet, testnet = false, purpose = 32) {
  if (!wallet?.entropy || !versions[purpose]) throw new Error('Import a mnemonic first.');
  return HDKey.fromMasterSeed(wallet.seed ?? wallet.entropy, versions[purpose][Number(testnet)]);
}
function withPath(master, path, operation) {
  const nodes = [master];
  try {
    let node = master;
    for (const component of path.split('/').slice(1)) {
      const hardened = component.endsWith("'");
      const index = Number(hardened ? component.slice(0, -1) : component);
      node = node.deriveChild(index + (hardened ? 0x80000000 : 0));
      nodes.push(node);
    }
    return operation(node);
  } finally { nodes.forEach(node => { node.wipePrivateData(); node.chainCode?.fill(0); }); }
}
export function rootKeys(wallet, testnet = false) {
  return withPath(root(wallet, testnet), 'm', node => ({ privateKey: node.privateExtendedKey, publicKey: node.publicExtendedKey }));
}
export function integer(value, label, max = 0x7fffffff) {
  if (!/^\d+$/.test(String(value)) || !Number.isSafeInteger(Number(value)) || Number(value) > max) throw new Error(`${label} must be a whole number between 0 and ${max}.`);
  return Number(value);
}
function validatePath(path) {
  if (!/^m(?:\/(?:0|[1-9]\d*)'?){0,10}$/.test(path)) throw new Error("Use a path such as m/84'/0'/0'/0/0 (up to 10 levels).");
  path.split('/').slice(1).forEach(part => integer(part.replace("'", ''), 'Path index'));
}
export function deriveKey(wallet, path, testnet = false) {
  validatePath(path);
  return withPath(root(wallet, testnet), path, node => {
    const network = testnet ? TEST_NETWORK : NETWORK;
    const native = p2wpkh(node.publicKey, network);
    return {
      path, privateKey: node.privateExtendedKey, publicKey: node.publicExtendedKey,
      publicHex: bytesToHex(node.publicKey), wif: WIF(network).encode(node.privateKey),
      legacy: p2pkh(node.publicKey, network).address,
      native: native.address, nested: p2sh(native, network).address,
      script: bytesToHex(native.script),
      nestedScript: bytesToHex(p2sh(native, network).script),
      scriptSig: bytesToHex(new Uint8Array([native.script.length, ...native.script]))
    };
  });
}
export function accountBatch(wallet, { purpose = 84, testnet = false, account = 0, change = 0, start = 0, count = 5 } = {}) {
  if (![44, 49, 84].includes(purpose)) throw new Error('Choose BIP44, BIP49 or BIP84.');
  account = integer(account, 'Account'); change = integer(change, 'Change', 1);
  start = integer(start, 'Starting address'); count = integer(count, 'Address count', 100);
  if (!count || start + count - 1 > 0x7fffffff) throw new Error('Choose 1–100 addresses within the non-hardened index range.');
  const accountPath = `m/${purpose}'/${testnet ? 1 : 0}'/${account}'`;
  const keys = withPath(root(wallet, testnet, purpose), accountPath, node => ({ privateKey: node.privateExtendedKey, publicKey: node.publicExtendedKey }));
  const type = { 44: 'legacy', 49: 'nested', 84: 'native' }[purpose];
  const addresses = Array.from({ length: count }, (_, i) => {
    const path = `${accountPath}/${change}/${start + i}`;
    const derived = deriveKey(wallet, path, testnet);
    return { path, address: derived[type], publicHex: derived.publicHex, wif: derived.wif };
  });
  return { accountPath, ...keys, addresses };
}
export function hdBatch(wallet, { testnet = false, account = 0, change = 0, address = 0, count = 1 } = {}) {
  account = integer(account, 'Account'); change = integer(change, 'Change', 1);
  address = integer(address, 'Address'); count = integer(count, 'Account count', 100);
  if (!count || account + count - 1 > 0x7fffffff) throw new Error('Choose 1–100 accounts within the index range.');
  return Array.from({ length: count }, (_, i) => deriveKey(wallet, `m/${account + i}/${change}/${address}`, testnet));
}
export function seedQR(wallet, compact = false) {
  if (!wallet || ![12, 24].includes(wallet.words.length)) throw new Error('SeedQR supports 12 or 24 words.');
  if (wallet.language !== 'English') throw new Error('SeedQR uses the English wordlist.');
  return compact ? wallet.entropy.slice() : wallet.words.map(word => String(english.indexOf(word)).padStart(4, '0')).join('');
}
export function decodeSeedQR(payload, language = 'English') {
  if (payload instanceof Uint8Array) {
    if (![16, 32].includes(payload.length)) throw new Error('CompactSeedQR must contain 16 or 32 raw entropy bytes.');
    return entropyToMnemonic(payload, english);
  }
  const text = String(payload).trim();
  if (/^\d+$/.test(text)) {
    if (![48, 96].includes(text.length)) throw new Error('Standard SeedQR must contain 48 or 96 digits.');
    const words = text.match(/.{4}/g).map(index => {
      if (Number(index) >= 2048) throw new Error('SeedQR word index is out of range.');
      return english[Number(index)];
    });
    if (!validateMnemonic(words.join(' '), english)) throw new Error('SeedQR checksum is invalid.');
    return words.join(' ');
  }
  const mnemonic = normalize(text);
  if (!dictionaries[language] || !validateMnemonic(mnemonic, dictionaries[language])) throw new Error('QR must contain a valid mnemonic, Standard SeedQR or CompactSeedQR.');
  return mnemonic;
}
export function childMnemonicFromRoot(master, { language = 'English', count = 12, index = 0 } = {}) {
  const languageCode = { English: 0, Español: 3, Português: 9 }[language];
  if (languageCode === undefined || !lengths.includes(Number(count))) throw new Error('Choose a supported language and word count.');
  count = Number(count);
  index = integer(index, 'Child index');
  const path = `m/83696968'/39'/${languageCode}'/${count}'/${index}'`;
  return withPath(master, path, node => {
    const entropy = hmac(sha512, new TextEncoder().encode('bip-entropy-from-k'), node.privateKey);
    const childEntropy = entropy.slice(0, count / 3 * 4);
    try { return { path, mnemonic: entropyToMnemonic(childEntropy, dictionaries[language]) }; }
    finally { entropy.fill(0); childEntropy.fill(0); }
  });
}
export function childMnemonic(wallet, options) {
  const master = root(wallet);
  try { return childMnemonicFromRoot(master, options); }
  finally { master.wipePrivateData(); master.chainCode?.fill(0); }
}
