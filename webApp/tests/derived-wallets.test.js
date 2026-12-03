import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { importMnemonic } from "../src/wallet.js";
import { identity } from "../src/accounts.js";
import {
  recreateChild,
  decodeRegistry,
  mergeRegistries,
  compareReferences,
  DerivedWalletStore,
  recoveryCard,
} from "../src/derived-wallets.js";
const fixtures = JSON.parse(
  readFileSync(
    new URL("../../test-vectors/bip85-guided.json", import.meta.url),
  ),
);
test("shared public BIP85 guided vectors: parent/child passphrases, indices and networks", () => {
  for (const c of fixtures.cases) {
    const parent = importMnemonic(fixtures.parentMnemonic, "English", {
      passphrase: c.rootPassphrase,
    });
    const record = {
      index: c.index,
      testnet: c.testnet,
      childPassphraseRequired: !!c.childPassphrase,
    };
    const child = recreateChild(parent, record, c.childPassphrase);
    assert.equal(child.mnemonic, c.mnemonic);
    assert.equal(child.childFingerprint, c.fingerprint);
    assert.deepEqual(child.references, c.references);
    assert.equal(
      compareReferences(
        { references: c.references },
        c.references.map((a) => a.toUpperCase()),
      ),
      true,
    );
    assert.equal(
      compareReferences(
        { references: c.references },
        [...c.references].reverse(),
      ),
      false,
    );
  }
});
test("registry merges monotonically and rejects wrong parent, conflicts, corruption and secret fields", async () => {
  const parent = importMnemonic(fixtures.parentMnemonic, "English");
  const values = new Map();
  const storage = {
    getItem: (k) => values.get(k) ?? null,
    setItem: (k, v) => values.set(k, v),
  };
  Object.defineProperty(globalThis, "navigator", {
    value: { locks: { request: async (k, fn) => fn() } },
    configurable: true,
  });
  const store = new DerivedWalletStore(parent, storage);
  const first = await store.reserve("Viagem", false);
  const second = await store.reserve("Test", true);
  assert.equal(second.records[1].index, 1);
  assert.equal(mergeRegistries(second, first).nextIndex, 2);
  const imported = await store.import(JSON.stringify(first));
  assert.equal(imported.nextIndex, 2);
  const conflict = structuredClone(first);
  conflict.records[0].name = "Other";
  assert.throws(() => mergeRegistries(second, conflict));
  assert.throws(() => decodeRegistry(JSON.stringify(first), "0".repeat(64)));
  const secret = structuredClone(first);
  secret.mnemonic = "secret";
  assert.throws(() =>
    decodeRegistry(JSON.stringify(secret), identity(parent).walletId),
  );
  const card = recoveryCard(parent, first.records[0]);
  assert.ok(!card.includes(fixtures.cases[0].mnemonic));
  values.set(store.key, "{}");
  await assert.rejects(store.reserve("Blocked", false));
});
test("portable registry shared with Android and Swift rejects schema drift", () => {
  const raw = readFileSync(
    new URL("../../test-vectors/bip85-metadata.json", import.meta.url),
    "utf8",
  );
  const parent = importMnemonic(fixtures.parentMnemonic, "English");
  const d = decodeRegistry(raw, identity(parent).walletId);
  assert.equal(d.nextIndex, 2);
  for (const r of d.records) {
    const child = recreateChild(
      parent,
      r,
      r.childPassphraseRequired ? "public-child-passphrase" : "",
    );
    assert.deepEqual(child.references, r.references);
  }
  for (const mutate of [
    (d) => (d.records[0].index = -1),
    (d) => (d.records[0].testnet = 0),
    (d) => (d.records[0].profile = "unknown"),
    (d) => (d.nextIndex = 1),
    (d) => (d.records[0].references = ["secret"]),
  ]) {
    const bad = structuredClone(d);
    mutate(bad);
    assert.throws(() => decodeRegistry(JSON.stringify(bad), d.walletId));
  }
});

test("public optical fixture derives the child and independently decodes exact QR words", async () => {
  const { PNG } = await import("pngjs");
  const { createRequire } = await import("node:module");
  const { RGBLuminanceSource, HybridBinarizer, BinaryBitmap, QRCodeReader } =
    createRequire(import.meta.url)("@zxing/library");
  const fixture = JSON.parse(
    readFileSync(
      new URL("../../docs/fixtures/bip85-optical-public.json", import.meta.url),
    ),
  );
  const parent = importMnemonic(fixture.parentMnemonic, "English");
  const child = recreateChild(parent, {
    index: fixture.index,
    testnet: fixture.testnet,
    childPassphraseRequired: false,
  });
  assert.equal(child.mnemonic, fixture.mnemonic);
  assert.deepEqual(child.references, fixture.references);
  const png = PNG.sync.read(
    readFileSync(
      new URL("../../docs/fixtures/bip85-optical-public.png", import.meta.url),
    ),
  );
  const luminance = new Uint8ClampedArray(png.width * png.height);
  for (let i = 0; i < luminance.length; i++)
    luminance[i] =
      (png.data[i * 4] + 2 * png.data[i * 4 + 1] + png.data[i * 4 + 2]) / 4;
  const decoded = new QRCodeReader()
    .decode(
      new BinaryBitmap(
        new HybridBinarizer(
          new RGBLuminanceSource(luminance, png.width, png.height),
        ),
      ),
    )
    .getText();
  assert.equal(decoded, fixture.mnemonic);
});
