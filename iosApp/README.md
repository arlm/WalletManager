# WalletManager for iOS

Native SwiftUI app for iPhone and iPad, requiring iOS 17+ and Xcode 26+ to build the Liquid Glass controls. Liquid Glass is used on iOS 26+; earlier versions use standard bordered actions. Open `WalletManager.xcodeproj`, select the shared WalletManager scheme and an iOS Simulator, and Run. For a physical device select your own development team in Signing & Capabilities.

## Android feature parity

| Android feature | iOS implementation |
| --- | --- |
| Mnemonic entry | English, Portuguese and Spanish dictionaries copied in their original order from Android; prefix suggestions, paste, repeated words, word removal and reset |
| BIP39 validation | All five mnemonic lengths, dictionary validation, SHA256 checksum and Unicode normalization |
| In-memory wallet | Import locks entry; clear removes app references; no persistence or secret logging |
| BIP32 root keys | Expandable private/public roots, mainnet/testnet, selectable text and QR display |
| Navigation | All nine Android destinations available |
| QR mnemonic import | Camera and QR photo selection, local validation, detected dictionary and explicit import confirmation; see [native QR import](../docs/QR_IMPORT.md) |
| BIP85 | English, Portuguese and Spanish child mnemonics; 12/15/18/21/24 words and hardened index |
| BIP44, BIP49, BIP84 | Bitcoin mainnet/testnet accounts, receiving/change chains, batches of 1–100, account extended keys and optional WIF |
| BIP141 | Custom path, native/nested P2WPKH addresses, redeemScript, scriptPubKey and scriptSig |
| SeedQR creation | Standard numeric indices and Compact raw entropy bytes for English 12/24-word mnemonics; private QR sheet |
| Legacy HD account batch controls | Still unavailable on iOS |

### Derivation compatibility

Wallet import now uses standard BIP39 PBKDF2 with an optional original passphrase for every supported mnemonic length. Bitcoin accounts default to BIP84. Advanced tools share that session derivation. The old 24-word entropy root remains available only through explicit legacy recovery; it ignores passphrases. Account labels and indices persist in Application Support; secrets remain in memory. Export metadata before reinstalling. See [account workflows](../docs/ACCOUNT_METADATA.md).

Elliptic curve operations use the pinned [P256K package](https://github.com/21-DOT-DEV/swift-secp256k1). Hashing/HMAC use CryptoKit. Secrets remain in process memory; Swift value types do not guarantee memory zeroization. The UI obscures itself when inactive; screenshots taken while active are not prevented.

## Verification

```sh
swift test --package-path iosApp/WalletCore
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager -destination 'platform=iOS Simulator,name=iPhone 18 Pro' CODE_SIGNING_ALLOWED=NO test
```

Run from the repository root. Core tests cover dictionary integrity, public zero-entropy mnemonic vectors, invalid inputs, the Android entropy-length restriction, official BIP32 vector 1 private/public keys, network prefixes, and Base58Check. UI tests import the public 24-word zero-entropy vector, switch root-key networks, open and dismiss the QR sheet, exercise invalid input and reset confirmation, and check dark appearance with the largest Dynamic Type size. Only public test material belongs in tests or screenshots.

Initial parity baseline on 2026-12-01: eight core tests passed; the app built and the end-to-end UI test passed on the iPhone 18 Pro Simulator (iOS 27.0). No physical-device test was run. [Public-vector QR screenshot](docs/public-vector-root-qr.png).

## SwiftUI presentation

See [the Liquid Glass gap review](docs/swiftui-liquid-glass.md) for the adaptive navigation, persistent import action, accessibility fallbacks and implementation references. `WalletStore` owns session data; `WalletView`, `MnemonicView`, `RootKeysView`, and `QRSheet` own native presentation.

Latest presentation update: Simulator and signed device builds passed, and the update was installed and launched on the iPhone 13 mini (iOS 27.2.1). UI automation did not initialize on Simulator or the physical device; the new UI tests and accessibility audit remain unverified. See the [verification details](docs/swiftui-liquid-glass.md#verification-on-2026-12-01). The linked QR screenshot predates this presentation update.

SeedQR creation now matches web Standard and Compact outputs; see [formats and verification](../docs/SEEDQR.md). Native CompactSeedQR camera/photo import is supported through the full-screen camera scanner and image picker.

## Guided derived wallets

**Derived wallets** creates and recreates English 12-word BIP85 children using a
persistent parent-wide reservation registry. The normal flow exports only public
recovery context; revealing child words/QR requires an explicit action. Optional
child passphrases are independent of the parent passphrase and are never saved.
Compare indices 0–2 of the child's BIP84 account 0 in another app, then reopen the
parent and recreate from the saved reservation. Imported checks are session-local.
The BlueWallet qualified profile is mainnet without child passphrase; other guided
network/passphrase combinations are marked generic BIP39. Advanced manual tools keep
the other languages and word counts and do not allocate reservation indices.

See [plan](../docs/BIP85_GUIDED_PLAN.md) and
[verification](../docs/BIP85_GUIDED_VERIFICATION.md). The optional
`testBlueWalletPublicChildRehearsal` UI test requires BlueWallet from the App Store
on the physical iPhone and skips Simulator. It uses public fixtures only.

The guided `testBlueWalletPhysicalChildQRCode` verifies the result of a physical
BlueWallet scan of `docs/fixtures/bip85-optical-public.png` (public child index 2).
Manually open Import wallet → Scan with the field empty, confirm the live rear-camera
preview and aim at the QR on another physical screen before running the scoped test.
The test activates the existing BlueWallet session and compares three receive addresses;
it does not launch/reset the consumer or inject text, images, camera frames or scan results.
See the verification report for the manual/automated boundary and physical-device evidence.

## Projects, watch-only and travel

Bitcoin accounts now issue project invoices with optional integer satoshi amounts,
public payment QRs and cancellation that never releases the address index. Export
labels using BIP329 text and preserve invoice state using account metadata v2.
The **Watch-only / Travel** link is accessible without opening a mnemonic. It imports
public receive/change descriptors, previews public metadata, optionally queries a
configured HTTPS Esplora server and guides reversible travel archiving. Queries and
snapshots never require or persist a parent mnemonic. See the [common contract](../docs/PROJECTS_WATCH_METADATA.md)
and [verification](../docs/PROJECTS_WATCH_VERIFICATION.md).
