# Wallet derivation tools

Android, iOS and web expose the same offline Bitcoin derivation tools:

| Standard | Supported workflow |
| --- | --- |
| BIP44 | P2PKH at `m/44'/coin'/account'/change/index`; xpub/xprv or tpub/tprv |
| BIP49 | P2SH-P2WPKH at purpose 49; ypub/yprv or upub/uprv |
| BIP84 | Bech32 P2WPKH at purpose 84; zpub/zprv or vpub/vprv |
| BIP141 | Native and nested P2WPKH from a custom BIP32 path, compressed public key, native scriptPubKey/redeemScript (`0014…`), nested scriptPubKey (`a914…87`) and nested scriptSig (`160014…`) |
| BIP85 | BIP39 child mnemonic application at `m/83696968'/39'/language'/words'/index'`; English (0), Spanish (3), Portuguese (9); 12, 15, 18, 21 or 24 words |

Mainnet uses coin 0, testnet coin 1. Account and address indices are 0–2147483647; change is 0 (receiving) or 1 (internal). Batches contain 1–100 consecutive addresses, without crossing into hardened indices. Custom paths allow at most ten levels and use an apostrophe for hardening. Invalid BIP32 scalar derivations fail explicitly rather than displaying a different path's key.

These are offline derivation and inspection tools. They do not discover used accounts, implement BIP44 history scanning/gap-limit enforcement, query balances, sign or broadcast transactions, validate BIP141 blocks/transactions, generate arbitrary P2WSH scripts, or expose the other BIP85 applications (WIF, XPRV, HEX and passwords).

## Seed mode

The existing app used mnemonic entropy directly as its BIP32 seed. **Android compatibility** preserves those results, including support for every valid mnemonic entropy length in the new tools. **Standard BIP39** uses PBKDF2-HMAC-SHA512, 2048 iterations, a 64-byte result, NFKD text normalization and an optional case-sensitive passphrase. The same words produce different keys in the two modes.

On web the mode/passphrase are chosen at import. On native apps they are chosen in each derivation tool; changing a field clears the previous output. Native private extended keys and WIFs are hidden until requested. A generated child mnemonic is secret and is displayed only after the generation action. No seed mode or passphrase is encoded in the child mnemonic itself. Legacy native HD root screens retain their previous 24-word entropy restriction.

Keep the mode, passphrase, network, account, chain, index, and child language/length to reproduce outputs. Native tools use system forms/Compose Material 3 and selectable output; there is no persistence or secret logging. Managed strings/value types cannot guarantee memory zeroization.

## Shared verification

`test-vectors/derivation.json` contains only the public `abandon … about` BIP39 test mnemonic and its public seed. All three unit suites read the same fixture. It covers twelve account cases (three purposes × two networks × two chains), account extended private/public keys, address/WIF/public-key serialization, native/nested scripts, and thirty child cases (three languages × five lengths × two indices). Expected interoperability values were generated using the pinned web scure implementation. The BIP84 mainnet and BIP49 testnet first-account values match their official specification vectors. Web additionally exercises the official BIP85 master-XPRV examples directly. Native suites also test invalid paths, overflow, counts, passphrase normalization and the public BIP39 TREZOR vector. Swift tests include independent RIPEMD-160 hash vectors.

Commands:

```sh
cd webApp && npm test && npm run build
PLAYWRIGHT_CHANNEL=chrome npm run test:ui
# From repository root:
swift test --package-path iosApp/WalletCore
# From androidApp:
./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug
./gradlew :app:connectedDebugAndroidTest -Pandroid.testInstrumentationRunnerArguments.class=br.com.alexandremarcondes.walletmanager.DerivationUiTest
# From repository root:
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager -destination 'platform=iOS Simulator,name=iPhone 18 Pro' CODE_SIGNING_ALLOWED=NO -only-testing:WalletManagerUITests/WalletManagerUITests/testAllDerivationToolsWithPublicMnemonic test
```

References: [BIP44](https://bips.dev/44/), [BIP49](https://bips.dev/49/), [BIP84](https://bips.dev/84/), [BIP85](https://bips.dev/85/), [BIP141](https://github.com/bitcoin/bips/blob/master/bip-0141.mediawiki), [BIP173](https://bips.dev/173/).

## Verification on 2026-12-01

| Platform | Result |
| --- | --- |
| Android JVM | 8 tests passed, including the shared derivation fixture; debug APK built; lint found no issues |
| Android physical device | Five new derivation UI tests passed on Galaxy S22 (SM-S901B), Android 16; the final debug app was installed and launched |
| iOS core on macOS | 15 Swift package tests passed, including the shared fixture and RIPEMD-160 vectors |
| iOS simulator | App built; one complete UI test passed through all five tools on iPhone 18 Pro / iOS 27.0 |
| iOS physical device | Updated app signed with the existing development team, installed and launched on the connected iPhone 13 mini; derivation UI automation was verified on simulator |
| Web | 14 unit tests, production build and 14 desktop/mobile Chrome flows passed; four focused screenshot flows also passed |

Public-vector web captures are in `webApp/screenshots/{desktop,mobile}-bip{85,141}.png`. The native UI flow captures public-vector screenshots in its Xcode result bundle. Existing QR/photo tests were outside this targeted native UI run.

## QR output parity

Every result in the five tools has a labeled Show QR action on Android, iOS and web: child mnemonics, account extended keys, addresses, compressed public keys, optional private WIFs, derivation paths, and all three SegWit scripts. QR payloads contain the exact displayed text (scripts and public keys use hexadecimal text). They do not encode seed mode, passphrase or network metadata. Private key QR actions follow the existing private-key reveal control; child mnemonics remain secret recovery material.

Changing derivation settings clears previous results and dismisses the result QR. Native apps use their existing Compose dialog and SwiftUI sheet; web renders integer-scaled QR modules with a four-module quiet zone. Browser regressions decode every displayed result QR and compare it with the original output at desktop and mobile widths.

QR update verification: Android debug build, lint and JVM tests passed; all five derivation instrumentation tests passed on the physical Galaxy S22 (Android 16), including child mnemonic/path and account/address QR open/dismiss checks. The 15 Swift core tests and 14 web unit tests passed. The production web build and all 16 desktop/mobile Chrome tests passed, including decoding every QR result.

The iOS app built and the complete five-tool UI flow passed on iPhone 18 Pro Simulator, including opening/dismissing account, SegWit path and child mnemonic QR sheets. No physical iPhone test was run for this QR update.
