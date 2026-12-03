import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { HDKey } from '@scure/bip32';
import { importMnemonic, rootKeys } from '../src/wallet.js';
const fixture = JSON.parse(readFileSync(new URL('../../test-vectors/account-standards.json', import.meta.url)));
test('shared official BIP39 and hardened/non-hardened BIP32 vectors', () => {
  for (const v of fixture.bip39) {
    const wallet = importMnemonic(v.mnemonic, { Portuguese: 'Português', Spanish: 'Español', English: 'English' }[v.language], { mode: 'bip39', passphrase: v.passphrase });
    assert.equal(Buffer.from(wallet.seed).toString('hex'), v.seedHex);
    assert.equal(Buffer.from(wallet.entropy).toString('hex'), v.entropyHex);
    if (v.privateKey) assert.equal(rootKeys(wallet).privateKey, v.privateKey);
  }
  for (const v of fixture.bip32) {
    const key = HDKey.fromMasterSeed(Buffer.from(v.seedHex, 'hex')).derive(v.path);
    assert.equal(key.privateExtendedKey, v.privateKey); assert.equal(key.publicExtendedKey, v.publicKey);
  }
  assert.equal(fixture.bip39.length, 78); assert.equal(fixture.bip32.length, 17);
});
