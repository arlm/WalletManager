import { HDKey } from '@scure/bip32';
import { p2wpkh } from '@scure/btc-signer/payment.js';
import { NETWORK, TEST_NETWORK } from '@scure/btc-signer/utils.js';
import { accountPath, identity } from './accounts.js';

const input = "0123456789()[],'/*abcdefgh@:$%{}IJKLMNOPQRSTUVWXYZ&+-.;<=>?!^_|~ijklmnopqrstuvwxyzABCDEFGH`#\"\\ ";
const output = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';
export function descriptorChecksum(body) {
  let c = 1n, cls = 0, count = 0;
  const generators = [0xf5dee51989n, 0xa9fdca3312n, 0x1bab10e32dn, 0x3706b1677an, 0x644d626ffdn];
  const step = v => { const top = c >> 35n; c = ((c & 0x7ffffffffn) << 5n) ^ BigInt(v); for (let i = 0; i < 5; i++) if ((top >> BigInt(i)) & 1n) c ^= generators[i]; };
  for (const char of body) {
    const pos = input.indexOf(char); if (pos < 0) throw new Error('Invalid descriptor character.');
    step(pos & 31); cls = cls * 3 + (pos >> 5);
    if (++count === 3) { step(cls); cls = 0; count = 0; }
  }
  if (count) step(cls);
  for (let i = 0; i < 8; i++) step(0);
  c ^= 1n;
  return Array.from({length: 8}, (_, i) => output[Number((c >> BigInt(5 * (7-i))) & 31n)]).join('');
}
export function exportDescriptors(wallet, testnet, index) {
  const master = HDKey.fromMasterSeed(wallet.seed, testnet ? {private: 0x04358394, public: 0x043587cf} : undefined);
  let account;
  try {
    account = master.derive(accountPath(index, testnet));
    return [0,1].map(branch => {
      const body = `wpkh([${identity(wallet).fingerprint}/84'/${testnet ? 1 : 0}'/${index}']${account.publicExtendedKey}/${branch}/*)`;
      return `${body}#${descriptorChecksum(body)}`;
    });
  } finally { account?.wipePrivateData(); master.wipePrivateData(); }
}
export function parseDescriptor(text, testnet) {
  if (typeof text !== 'string' || text.length > 512) throw new Error('Invalid descriptor.');
  const [body, checksum, extra] = text.trim().split('#');
  if (extra !== undefined || checksum !== descriptorChecksum(body)) throw new Error('Invalid descriptor checksum.');
  const match = /^wpkh\(\[([a-fA-F0-9]{8})\/84['h]\/([01])['h]\/(0|[1-9][0-9]*)['h]\]((?:xpub|tpub)[1-9A-HJ-NP-Za-km-z]+)\/([01])\/\*\)$/.exec(body);
  if (!match || Number(match[2]) !== Number(testnet) || Number(match[3]) > 0x7fffffff) throw new Error('Use a public BIP84 account descriptor for this network.');
  const key = HDKey.fromExtendedKey(match[4], testnet ? {private: 0x04358394, public: 0x043587cf} : undefined);
  if (key.privateKey || key.depth !== 3 || key.index !== Number(match[3]) + 0x80000000) throw new Error('Invalid public account depth or index.');
  return { text: text.trim(), origin: match[1].toLowerCase(), account: Number(match[3]), branch: Number(match[5]), xpub: match[4],
    address(index) {
      if (!Number.isInteger(index) || index < 0 || index > 0x7fffffff) throw new Error('Invalid address index.');
      const child = key.deriveChild(Number(match[5])).deriveChild(index);
      return p2wpkh(child.publicKey, testnet ? TEST_NETWORK : NETWORK).address;
    }
  };
}
export function parseDescriptorPair(receive, change, testnet) {
  const a = parseDescriptor(receive, testnet), b = parseDescriptor(change, testnet);
  if (a.branch !== 0 || b.branch !== 1 || a.xpub !== b.xpub || a.origin !== b.origin || a.account !== b.account) throw new Error('Receive and change descriptors must belong to the same account.');
  return [a,b];
}
