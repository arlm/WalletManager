# Guided derived wallets and recovery

Branch: `codex/bip85-guided-recovery`, based on `feat/wallet-account-workflows`.
Do not merge main or rewrite signed ancestors.

## Delivery

1. Specify the common metadata contract and public recovery fixtures.
2. Implement BIP85 child derivation and a durable index registry on Android, iOS and web.
3. Deliver native guided creation, explicit child-only reveal, recovery card and recreation.
4. Compare three BIP84 receive addresses in BlueWallet using only public fixtures.
5. Run core and UI tests on each platform; record actual device and simulator evidence separately.

## Contract

Default: English, 12 words, mainnet, BIP84 account 0, receive indices 0–2.
The existing advanced derivation tools retain all supported BIP85 languages and word counts.
A destination profile must only claim compatibility for combinations actually rehearsed.
Root passphrase and optional child BIP39 passphrase are independent and never stored.

A registry is scoped to the SHA256 identity of the complete public parent root, across all
networks. It reserves a monotonically increasing BIP85 index before revealing words.
Cancellation never frees a reserved index. Failed/corrupt or stale writes block creation.
Recreation uses an existing immutable tuple; it is not creation at a reused index.
Offline indices used elsewhere cannot be discovered automatically.

Recovery metadata is versioned JSON containing parent identity, index, language, word count,
name, network, passphrase-required flags, profile, child fingerprint and three public references.
It contains no mnemonic, seed, private key or passphrase. Import merges reservations without
lowering the cursor; conflicting records are rejected. Imported comparison history does not
count as a fresh external comparison. Keep this metadata private: it links related wallets.

The guided flow is: name and destination → review recovery → reserve → reveal child only →
import into BlueWallet → compare three addresses → end session → reopen parent → recreate
from metadata → compare again. A match verifies references, not spending or a full backup.
Legacy entropy roots remain explicit advanced recovery tools, outside this flow.

## Verification

Use shared public fixtures including parent passphrase, child passphrase and negative variants.
Exercise concurrent allocation, corruption, stale writes, export/import and recreation.
Android uses Compose instrumentation, iOS SwiftUI UI tests and web Playwright at desktop/mobile
sizes with light/dark themes. Record any unmet acceptance criterion explicitly.

No signing, broadcasting, balances, watch-only descriptors or real wallet data are in scope.

## Qualified destination profiles

- `bluewallet-bip84-en12-v1`: English 12-word BIP39 child, mainnet, no child
  passphrase, BIP84 account 0. Qualified against BlueWallet 8.0.4 on the physical S22.
- `generic-bip39-bip84-en12-v1`: same mnemonic format with testnet and/or an
  independent child passphrase. Derived and tested identically on all three platforms,
  but not claimed as a qualified BlueWallet combination.
- Other BIP85 languages/counts remain available in advanced manual derivation. Those
  explicit tools do not allocate registry indices; use the guided flow for new children.

External reference checks are session-local and must be repeated after metadata import.
The current registry stores reservations and references, never a trusted imported success flag.
