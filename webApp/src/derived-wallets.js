import {
  childMnemonic,
  importMnemonic,
  destroyWallet,
  deriveKey,
} from "./wallet.js";
import { identity, cleanLabel, matchesReferenceAddress } from "./accounts.js";
export const childPath = (index) => `m/83696968'/39'/0'/12'/${index}'`;
export const referencePath = (testnet, index) =>
  `m/84'/${testnet ? 1 : 0}'/0'/0/${index}`;
export function recreateChild(parent, record, passphrase = "") {
  identity(parent);
  if (record.childPassphraseRequired !== passphrase.length > 0)
    throw new Error("Supply the original child passphrase when required.");
  const child = childMnemonic(parent, { index: record.index });
  const wallet = importMnemonic(child.mnemonic, "English", { passphrase });
  try {
    return {
      ...child,
      childFingerprint: identity(wallet).fingerprint,
      references: [0, 1, 2].map(
        (i) =>
          deriveKey(wallet, referencePath(record.testnet, i), record.testnet)
            .native,
      ),
    };
  } finally {
    destroyWallet(wallet);
  }
}
const fields = (obj, expected) => {
  if (
    !obj ||
    typeof obj !== "object" ||
    Array.isArray(obj) ||
    Object.keys(obj).sort().join() !== [...expected].sort().join()
  )
    throw new Error("Unexpected derived wallet metadata.");
};
export function decodeRegistry(raw, walletId) {
  if (new TextEncoder().encode(raw).length > 1_000_000)
    throw new Error("Metadata too large.");
  const doc = JSON.parse(raw);
  fields(doc, ["format", "version", "walletId", "nextIndex", "records"]);
  if (
    doc.format !== "walletmanager-bip85" ||
    doc.version !== 1 ||
    doc.walletId !== walletId ||
    !/^[0-9a-f]{64}$/.test(walletId) ||
    !Number.isInteger(doc.nextIndex) ||
    doc.nextIndex < 0 ||
    doc.nextIndex > 0x80000000 ||
    !Array.isArray(doc.records) ||
    doc.records.length > 1000
  )
    throw new Error("Wrong parent, passphrase or metadata format.");
  const seen = new Set();
  for (const r of doc.records) {
    fields(r, [
      "index",
      "name",
      "testnet",
      "rootPassphraseRequired",
      "childPassphraseRequired",
      "profile",
      "childFingerprint",
      "references",
    ]);
    if (
      !Number.isInteger(r.index) ||
      r.index < 0 ||
      r.index >= doc.nextIndex ||
      seen.has(r.index) ||
      typeof r.name !== "string" ||
      !r.name ||
      r.name !== cleanLabel(r.name) ||
      r.profile !==
        (r.testnet || r.childPassphraseRequired
          ? "generic-bip39-bip84-en12-v1"
          : "bluewallet-bip84-en12-v1") ||
      !/^[0-9a-f]{8}$/.test(r.childFingerprint) ||
      !["testnet", "rootPassphraseRequired", "childPassphraseRequired"].every(
        (k) => typeof r[k] === "boolean",
      ) ||
      !Array.isArray(r.references) ||
      r.references.length !== 3 ||
      !r.references.every(
        (a) =>
          typeof a === "string" &&
          new RegExp(
            `^${r.testnet ? "tb" : "bc"}1q[023456789acdefghjklmnpqrstuvwxyz]{38}$`,
          ).test(a),
      )
    )
      throw new Error("Invalid derived wallet record.");
    seen.add(r.index);
  }
  return doc;
}
export function mergeRegistries(current, incoming) {
  if (current.walletId !== incoming.walletId) throw new Error("Wrong parent.");
  const records = new Map(current.records.map((r) => [r.index, r]));
  for (const r of incoming.records) {
    const old = records.get(r.index);
    if (
      (old &&
        [
          "name",
          "testnet",
          "rootPassphraseRequired",
          "childPassphraseRequired",
          "profile",
          "childFingerprint",
        ].some((k) => old[k] !== r[k])) ||
      (old && old.references.join() !== r.references.join())
    )
      throw new Error("Conflicting reservation.");
    records.set(r.index, r);
  }
  return decodeRegistry(
    JSON.stringify({
      ...current,
      nextIndex: Math.max(current.nextIndex, incoming.nextIndex),
      records: [...records.values()].sort((a, b) => a.index - b.index),
    }),
    current.walletId,
  );
}
export class DerivedWalletStore {
  constructor(parent, storage = localStorage) {
    this.parent = parent;
    this.walletId = identity(parent).walletId;
    this.storage = storage;
    this.key = `walletmanager-bip85-v1-${this.walletId}`;
  }
  load() {
    const raw = this.storage.getItem(this.key);
    return raw === null
      ? {
          format: "walletmanager-bip85",
          version: 1,
          walletId: this.walletId,
          nextIndex: 0,
          records: [],
        }
      : decodeRegistry(raw, this.walletId);
  }
  async update(operation) {
    if (!globalThis.navigator?.locks)
      throw new Error(
        "This browser needs Web Locks for safe index allocation.",
      );
    return navigator.locks.request(this.key, () => {
      const before = this.load();
      const next = operation(structuredClone(before));
      const raw = JSON.stringify(
        decodeRegistry(JSON.stringify(next), this.walletId),
      );
      if (JSON.stringify(this.load()) !== JSON.stringify(before))
        throw new Error("Metadata changed; reopen this screen.");
      this.storage.setItem(this.key, raw);
      if (this.storage.getItem(this.key) !== raw)
        throw new Error("Could not verify metadata write.");
      return next;
    });
  }
  reserve(name, testnet, passphrase = "") {
    return this.update((doc) => {
      if (
        doc.nextIndex > 0x7fffffff ||
        doc.records.length >= 1000 ||
        !cleanLabel(name)
      )
        throw new Error("Choose a name or restore existing metadata.");
      const r = {
        index: doc.nextIndex,
        name: cleanLabel(name),
        testnet,
        rootPassphraseRequired: !!this.parent.usesPassphrase,
        childPassphraseRequired: !!passphrase,
        profile:
          testnet || passphrase
            ? "generic-bip39-bip84-en12-v1"
            : "bluewallet-bip84-en12-v1",
      };
      const child = recreateChild(this.parent, r, passphrase);
      doc.records.push({
        ...r,
        childFingerprint: child.childFingerprint,
        references: child.references,
      });
      doc.nextIndex++;
      return doc;
    });
  }
  import(raw) {
    const incoming = decodeRegistry(raw, this.walletId);
    return this.update((doc) => mergeRegistries(doc, incoming));
  }
}
export function recoveryCard(parent, record) {
  return `WalletManager derived wallet recovery card\n${record.name}\nParent fingerprint: ${identity(parent).fingerprint}\nParent passphrase required: ${record.rootPassphraseRequired}\n${childPath(record.index)} · English · 12 words\n${record.testnet ? "Testnet" : "Mainnet"} · BIP84 account 0\nChild fingerprint: ${record.childFingerprint}\nChild passphrase required (independent): ${record.childPassphraseRequired}\n${record.references.map((a, i) => `${referencePath(record.testnet, i)} ${a}`).join("\n")}\nProfile: ${record.profile}\nKeep private. No words or passphrases included. Does not replace backups. Parent and parameters can recreate this child. Archiving does not revoke it.`;
}
export function compareReferences(record, candidates) {
  return (
    candidates.length === 3 &&
    candidates.every((a, i) => matchesReferenceAddress(record.references[i], a))
  );
}
