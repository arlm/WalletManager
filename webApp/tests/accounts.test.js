import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { importMnemonic } from '../src/wallet.js';
import { AccountStore, cleanLabel, identity, issueAddress, metadata, parseMetadata, mergeAccounts, recoveryCard, matchesReferenceAddress } from '../src/accounts.js';
const words = 'abandon '.repeat(11) + 'about';
const wallet = importMnemonic(words, 'English');
const fresh = () => ({ index: 0, name: 'Freelas', nextAddressIndex: 0, recent: [] });
const fixture = JSON.parse(readFileSync(new URL('../../test-vectors/account-metadata.json', import.meta.url)));
function storage() { const data = new Map(); return { getItem: key => data.get(key) ?? null, setItem: (key, value) => data.set(key, value) }; }
test('shared metadata namespace, addresses and recovery card', () => {
  assert.deepEqual(identity(wallet), { walletId: fixture.walletId, fingerprint: fixture.fingerprint });
  let account = fresh();
  for (const [index, label] of ['Invoice 1', 'Invoice 2'].entries()) {
    const issued = issueAddress(wallet, false, account, label); account = issued.account;
    assert.equal(issued.address, fixture.addresses[index]);
  }
  assert.deepEqual(JSON.parse(metadata(wallet, false, [account])), fixture.metadata);
  assert.equal(recoveryCard(wallet, false, account), fixture.card);
  for (const secret of ['abandon', 'xprv', 'zprv', Buffer.from(wallet.seed).toString('hex')]) assert.ok(!fixture.card.includes(secret));
  assert.ok(matchesReferenceAddress(fixture.addresses[0], fixture.addresses[0].toUpperCase()));
  assert.ok(!matchesReferenceAddress(fixture.addresses[0], 'BC' + fixture.addresses[0].slice(2)));
});
test('all labels survive export, stale writes and failed writes cannot disclose a new address', () => {
  const disk = storage(); const store = new AccountStore(wallet, false, disk);
  store.save([], [fresh()]); const stale = store.load(); let account = fresh();
  for (let i = 0; i < 25; i++) account = issueAddress(wallet, false, account, `Invoice ${i}`).account;
  store.save(stale, [account]);
  assert.equal(new AccountStore(wallet, false, disk).load()[0].recent.length, 25);
  assert.throws(() => store.save(stale, [fresh()]), /changed/);
  assert.throws(() => store.save([account], [fresh()]), /removed/);
  assert.equal(parseMetadata(metadata(wallet, false, [account]), wallet, false)[0].recent.length, 25);
  disk.setItem = () => { throw new Error('disk full'); };
  assert.throws(() => store.save([account], [issueAddress(wallet, false, account, '').account]), /disk full/);
});
test('restore validates identity, network, schema, corruption and never lowers indices', () => {
  const account = issueAddress(wallet, false, fresh(), 'Invoice').account;
  const encoded = metadata(wallet, false, [account]);
  assert.throws(() => parseMetadata(encoded, wallet, true));
  assert.throws(() => parseMetadata(encoded, importMnemonic(words, 'English', { passphrase: 'other' }), false));
  assert.equal(mergeAccounts([account], [fresh()])[0].nextAddressIndex, 1);
  const conflict = structuredClone(account); conflict.recent[0].label = 'Changed';
  assert.throws(() => mergeAccounts([account], [conflict]), /Conflicting/);
  for (const mutate of [doc => doc.version = 2, doc => doc.seed = 'secret', doc => doc.accounts[0].index = -1, doc => doc.accounts[0].nextAddressIndex = 0, doc => doc.accounts.push(doc.accounts[0]), doc => doc.accounts[0].recent[0].label = 'bad\nlabel']) {
    const doc = JSON.parse(encoded); mutate(doc); assert.throws(() => parseMetadata(JSON.stringify(doc), wallet, false));
  }
  const disk = storage(); const store = new AccountStore(wallet, false, disk); disk.setItem(store.key, '{');
  assert.throws(() => store.load());
});

test('metadata labels use the same 60 Unicode scalar limit as native apps', () => {
  const name = '👛'.repeat(60);
  assert.equal(cleanLabel(name + 'extra'), name);
  assert.equal(cleanLabel('safe\ud800'), 'safe');
  assert.equal(parseMetadata(metadata(wallet, false, [{...fresh(), name}]), wallet, false)[0].name, name);
});
