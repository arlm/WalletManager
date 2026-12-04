import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { entropyToMnemonic } from '@scure/bip39';
import { HDKey } from '@scure/bip32';
import { dictionaries, importMnemonic, normalize, rootKeys } from '../src/wallet.js';

const hex = value => Uint8Array.from(Buffer.from(value, 'hex'));
test('BIP39 public zero entropy vectors at every supported length and language', () => {
  for (const [language, dictionary] of Object.entries(dictionaries)) {
    for (const bytes of [16, 20, 24, 28, 32]) {
      const mnemonic = entropyToMnemonic(new Uint8Array(bytes), dictionary);
      assert.deepEqual(importMnemonic(mnemonic, language).entropy, new Uint8Array(bytes));
    }
  }
  assert.equal(entropyToMnemonic(new Uint8Array(16), dictionaries.English), `${'abandon '.repeat(11)}about`);
});
test('dictionaries have exactly the same ordering as Android', () => {
  for (const [language, file] of [['English', 'English'], ['Português', 'Portuguese'], ['Español', 'Spanish']]) {
    const kotlin = readFileSync(new URL(`../../androidApp/app/src/main/java/br/com/alexandremarcondes/walletmanager/wordlists/${file}.kt`, import.meta.url), 'utf8');
    const words = [...kotlin.slice(kotlin.indexOf('arrayOf(')).matchAll(/"([^"]+)"/g)].map(m => m[1]);
    assert.deepEqual(dictionaries[language], words);
  }
});
test('rejects invalid counts, unknown words, wrong language and checksum', () => {
  for (const phrase of ['', 'abandon', 'abandon '.repeat(12), 'unknown '.repeat(12), 'abandon '.repeat(25)]) {
    assert.throws(() => importMnemonic(phrase, 'English'));
  }
  assert.throws(() => importMnemonic(`${'abandon '.repeat(11)}about`, 'Español'));
});
test('normalizes whitespace, case and composed Spanish accents', () => {
  assert.equal(normalize('  ABANDON\n about  '), 'abandon about');
  const mnemonic = entropyToMnemonic(new Uint8Array(16), dictionaries.Español);
  assert.deepEqual(importMnemonic(mnemonic.normalize('NFC').toUpperCase(), 'Español').entropy, new Uint8Array(16));
});
test('BIP32 official vector 1 master extended keys', () => {
  const keys = rootKeys({ entropy: hex('000102030405060708090a0b0c0d0e0f') });
  assert.equal(keys.privateKey, 'xprv9s21ZrQH143K3QTDL4LXw2F7HEK3wJUD2nW2nRk4stbPy6cq3jPPqjiChkVvvNKmPGJxWUtg6LnF5kejMRNNU3TGtRBeJgk33yuGBxrMPHi');
  assert.equal(HDKey.fromExtendedKey(keys.privateKey).publicExtendedKey, keys.publicKey);
});
test('Android 24-word entropy derivation and network versions', () => {
  const wallet = importMnemonic(`${'abandon '.repeat(23)}art`, 'English', { mode: 'android' });
  const main = rootKeys(wallet), test = rootKeys(wallet, true);
  assert.equal(main.privateKey, HDKey.fromMasterSeed(new Uint8Array(32)).privateExtendedKey);
  assert.match(main.publicKey, /^xpub/); assert.match(test.privateKey, /^tprv/); assert.match(test.publicKey, /^tpub/);
  assert.deepEqual(HDKey.fromExtendedKey(main.privateKey).publicKey, HDKey.fromExtendedKey(test.privateKey, {private: 0x04358394, public: 0x043587cf}).publicKey);
});

import { accountBatch, childMnemonicFromRoot, childMnemonic, decodeSeedQR, deriveKey, destroyWallet, hdBatch, seedQR } from '../src/wallet.js';
const publicMnemonic = `${'abandon '.repeat(11)}about`;
const standardWallet = () => importMnemonic(publicMnemonic, 'English', { mode: 'bip39' });

test('BIP39 PBKDF2 public TREZOR vector and explicit derivation mode', () => {
  const wallet = importMnemonic(publicMnemonic, 'English', { mode: 'bip39', passphrase: 'TREZOR' });
  assert.equal(Buffer.from(wallet.seed).toString('hex'), 'c55257c360c07c72029aebc1b53c05ed0362ada38ead3e3e9efa3708e53495531f09a6987599d18264c1e1c92f2cf141630c7a3c4ab7c81b2f001698e7463b04');
  assert.notEqual(rootKeys(wallet).privateKey, rootKeys(importMnemonic(publicMnemonic, 'English')).privateKey);
  assert.throws(() => importMnemonic(publicMnemonic, 'English', { mode: 'android', passphrase: 'TREZOR' }));
  destroyWallet(wallet); assert.ok(wallet.seed.every(b => b === 0)); assert.ok(wallet.entropy.every(b => b === 0)); assert.deepEqual(wallet.words, []);
});
test('BIP84 official account, receiving, change and WIF vectors', () => {
  const batch = accountBatch(standardWallet(), { purpose: 84, count: 2 });
  assert.equal(batch.publicKey, 'zpub6rFR7y4Q2AijBEqTUquhVz398htDFrtymD9xYYfG1m4wAcvPhXNfE3EfH1r1ADqtfSdVCToUG868RvUUkgDKf31mGDtKsAYz2oz2AGutZYs');
  assert.equal(batch.addresses[0].address, 'bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu');
  assert.equal(batch.addresses[0].wif, 'KyZpNDKnfs94vbrwhJneDi77V6jF64PWPF8x5cdJb8ifgg2DUc9d');
  assert.equal(batch.addresses[1].address, 'bc1qnjg0jd8228aq7egyzacy8cys3knf9xvrerkf9g');
  assert.equal(accountBatch(standardWallet(), { purpose: 84, change: 1, count: 1 }).addresses[0].address, 'bc1q8c6fshw2dlwun7ekn9qwf37cu2rn755upcp6el');
});
test('BIP49 official testnet account and first address vectors', () => {
  const batch = accountBatch(standardWallet(), { purpose: 49, testnet: true, count: 1 });
  assert.equal(batch.publicKey, 'upub5EFU65HtV5TeiSHmZZm7FUffBGy8UKeqp7vw43jYbvZPpoVsgU93oac7Wk3u6moKegAEWtGNF8DehrnHtv21XXEMYRUocHqguyjknFHYfgY');
  assert.equal(batch.addresses[0].address, '2Mww8dCYPUpKHofjgcXcBCEGmniw9CoaiD2');
  assert.equal(batch.addresses[0].wif, 'cULrpoZGXiuC19Uhvykx7NugygA3k86b3hmdCeyvHYQZSxojGyXJ');
});
test('legacy BIP44 and non-hardened Android HD account batch paths', () => {
  assert.equal(accountBatch(standardWallet(), { purpose: 44, count: 1 }).addresses[0].address, '1LqBGSKuX5yYUonjxT5qGfpUsXKYYWeabA');
  const rows = hdBatch(standardWallet(), { account: 2, change: 1, address: 3, count: 2 });
  assert.deepEqual(rows.map(row => row.path), ['m/2/1/3', 'm/3/1/3']);
  assert.notEqual(rows[0].publicKey, rows[1].publicKey);
});
test('BIP85 official English mnemonic application vectors', () => {
  const xprv = 'xprv9s21ZrQH143K2LBWUUQRFXhucrQqBpKdRRxNVq2zBqsx8HVqFk2uYo8kmbaLLHRdqtQpUm98uKfu3vca1LqdGhUtyoFnCNkfmXRyPXLjbKb';
  for (const [count, expected] of [
    [12, 'girl mad pet galaxy egg matter matrix prison refuse sense ordinary nose'],
    [18, 'near account window bike charge season chef number sketch tomorrow excuse sniff circle vital hockey outdoor supply token'],
    [24, 'puppy ocean match cereal symbol another shed magic wrap hammer bulb intact gadget divorce twin tonight reason outdoor destroy simple truth cigar social volcano']
  ]) {
    assert.equal(childMnemonicFromRoot(HDKey.fromExtendedKey(xprv), { count }).mnemonic, expected);
  }
  for (const language of Object.keys(dictionaries)) {
    for (const count of [12, 15, 18, 21, 24]) {
      const child = childMnemonic(standardWallet(), { language, count, index: 1 });
      assert.equal(importMnemonic(child.mnemonic, language).words.length, count);
    }
  }
});
test('SeedSigner public Standard/Compact SeedQR vector including binary round trips', () => {
  const mnemonic = 'vacuum bridge buddy supreme exclude milk consider tail expand wasp pattern nuclear';
  const wallet = importMnemonic(mnemonic, 'English');
  const expected = '192402220235174306311124037817700641198012901210';
  assert.equal(seedQR(wallet), expected);
  assert.equal(decodeSeedQR(expected), mnemonic);
  assert.equal(decodeSeedQR(seedQR(wallet, true)), mnemonic);
  const zero = importMnemonic(publicMnemonic, 'English');
  assert.equal(decodeSeedQR(new Uint8Array(16)), publicMnemonic);
  assert.equal(seedQR(zero).length, 48);
  for (const payload of ['9'.repeat(48), '0'.repeat(48), '0'.repeat(52), new Uint8Array(17), '<script>']) assert.throws(() => decodeSeedQR(payload));
  assert.throws(() => seedQR(importMnemonic(entropyToMnemonic(new Uint8Array(20), dictionaries.English), 'English')));
  assert.throws(() => seedQR(importMnemonic(entropyToMnemonic(new Uint8Array(16), dictionaries.Português), 'Português')));
});
test('rejects invalid derivation paths, indices, counts and overflow', () => {
  const wallet = standardWallet();
  for (const path of ['m//0', "m/-1", 'm/2147483648', "m/0h", 'x/0', 'm/1.2']) assert.throws(() => deriveKey(wallet, path));
  for (const options of [{count: 0}, {count: 101}, {count: '1.2'}, {change: 2}, {account: -1}, {start: 2147483647, count: 2}, {purpose: 85}]) assert.throws(() => accountBatch(wallet, options));
  assert.throws(() => hdBatch(wallet, {account: 2147483647, count: 2}));
  assert.throws(() => childMnemonic(wallet, {count: 13}));
});

test('all platforms share public account and BIP85 fixtures', () => {
  const vectors = JSON.parse(readFileSync(new URL('../../test-vectors/derivation.json', import.meta.url)));
  const wallet = importMnemonic(vectors.mnemonic, 'English', {mode:'bip39'});
  assert.equal(Buffer.from(wallet.seed).toString('hex'), vectors.seedHex);
  for (const v of vectors.accounts) {
    const batch = accountBatch(wallet, {...v,count:1});
    assert.equal(batch.accountPath,v.accountPath); assert.equal(batch.publicKey,v.publicKey); assert.equal(batch.privateKey,v.privateKey);
    assert.equal(batch.addresses[0].address,v.address);
    const key = deriveKey(wallet,v.path,v.testnet);
    for (const field of ['publicHex','wif','script','nestedScript','scriptSig']) assert.equal(key[field],v[field]);
  }
  for (const v of vectors.children) assert.deepEqual(childMnemonic(wallet,v), {path:v.path,mnemonic:v.mnemonic});
  for (const count of [13,25]) assert.throws(() => childMnemonic(wallet,{count}));
});
