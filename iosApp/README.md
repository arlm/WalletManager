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

Android calls mnemonic entropy `seed` and passes it directly to BIP32; it only accepts 32-byte entropy (24 words). This is **not standard BIP39 seed derivation**, which requires PBKDF2-HMAC-SHA512. iOS preserves those exact root outputs and clearly labels this mode. Other valid mnemonic lengths can be imported, but root derivation explains the restriction instead of crashing. The five derivation tools now separately offer explicit standard BIP39 PBKDF2 derivation with an optional passphrase, and entropy compatibility for every valid mnemonic length. The legacy HD root screen keeps its previous 24-word restriction. See [derivation tools](../docs/DERIVATION.md).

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
