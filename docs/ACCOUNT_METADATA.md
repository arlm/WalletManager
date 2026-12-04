# Account metadata and recovery

Account workflows use standard BIP39/BIP32/BIP84 on Android, iOS and web. Secrets
remain session-only. Account names, receive indices and address labels persist
locally, isolated by network and SHA-256(compressed root public key + chain code).
The four-byte root fingerprint is displayed for reference, not used as a unique
storage namespace.

## Portable format

Export **account metadata** as JSON with exactly these top-level fields:
`format: "walletmanager-accounts"`, `version: 1`, `walletId`,
`network: "mainnet" | "testnet"`, and `accounts`. Accounts with project invoices
export version 2 with an additional workflow field; see [v2 and public monitoring](PROJECTS_WATCH_METADATA.md).

Each account has `index`, `name`, `nextAddressIndex`, and `recent` (the field name
is retained for compatibility; it now contains all retained labels, not just ten).
Each receive record has `index` and `label`. Indices are integers from zero through
2147483647; that final value is treated as an exhausted next-receive cursor.
Names are nonempty, labels optional, both at most 60 Unicode scalars without control
characters. Accounts are limited to 1000, records per account to 100000 and imported
and saved states to 8 MB. Unknown fields, invalid records, duplicate indices and wallet/network
mismatches are rejected. Exported JSON contains no mnemonic, seed, passphrase,
private key or extended public key.

Import merges records, retains the local account name and takes the greater next
receive index. Conflicting labels at the same address index are rejected; import
never overwrites existing labels or rolls back an index. This cannot detect indices
issued in another app or absent from every available backup. Use one issuing app
per account; restore the highest previously issued index plus one.

Android continues to read the signed commit's original local JSON arrays. The
portable envelope is used for export/import. Existing records already discarded
by the original ten-record limit cannot be reconstructed. Android metadata remains
in noBackupFilesDir. iOS stores metadata in Application Support with native file
protection. Browser storage can be evicted or cleared; export before uninstalling
or clearing site data. A failed/corrupt read blocks creation instead of treating
existing metadata as empty.

Android uses AtomicFile plus a process-wide lock and stale-snapshot checks. iOS
uses atomic file replacement, a process-wide lock and stale-snapshot checks. Web
uses Web Locks across load/derive/save and verifies localStorage writes, including
cross-tab coordination. Address output appears only after the updated cursor is
persisted. These mechanisms do not coordinate with another device or another app.

## Recovery card

The plain-text card records account name, network, BIP84 path, root fingerprint,
first receiving address/path, next receive index and whether the original BIP39
passphrase is needed. It has no secrets but reveals wallet relationships. Keep it
private and update it after issuing addresses. It is not a replacement for the
recovery words and passphrase. Export labels separately using account metadata.

**Check recovery** compares the reference address from a trusted independent wallet
or signing device. A matching address verifies that reference derivation, not the
ability to spend, complete discovery or a complete backup. Some wallets stop at an
unused account or after 20 unused addresses: record the path and cursor so recovery
can be configured explicitly. Account creation and derivation remain offline;
optional public activity queries are described in PROJECTS_WATCH_METADATA.md.

## Legacy recovery and advanced tools

New accounts always use the standard session derivation. The previous native
24-word entropy root is available only through explicit legacy recovery, with a
warning before disclosure; passphrases were ignored by that old format. Web keeps
an explicitly selected legacy entropy mode in Advanced import options. Existing
BIP44/49/84 batches, SegWit inspection, SeedQR and BIP85 derivation tools remain in
Advanced. Guided BIP85 recovery and the later project/watch-only/travel flows
extend this baseline; see the linked milestone contracts below.

Public fixtures: `test-vectors/account-standards.json`, `account-metadata.json`,
`derivation.json` and `qr-mnemonics.json`. Never put a real wallet in tests.

## Later milestones

Guided BIP85 recovery was delivered separately (BIP85_GUIDED_PLAN.md). Project
invoices, BIP329 export, public descriptors and optional watch-only travel closure
now extend this baseline; see PROJECTS_WATCH_METADATA.md. The original milestone
limits above describe the offline account baseline, not the optional chain reader.
