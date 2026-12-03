# Guided BIP85 verification

Branch: `codex/bip85-guided-recovery`, based on account milestone `ac3802c`.
This branch preserves signed ancestor `da7612518807960f59663e08ef3967e49ab38ad0`.
No merge into main was performed.

## Implemented behavior

Android Compose, iOS SwiftUI and web offer the same guided child-wallet workflow:
review recovery, permanently reserve an index, explicitly reveal only the child phrase,
export a public recovery card, recreate an existing child and compare three references.
Standard BIP39 parent roots only. Parent and child passphrases are separate.

Registry reservations are scoped to the complete parent root identity, across networks.
Writes precede reveal; corruption, stale native writes and failed writes block allocation.
Web Locks serialize allocations between tabs. Import merges monotonically and rejects
conflicts and unknown fields. Metadata has a 1 MB / 1000-record limit. Imported checks
are not trusted; external reference checks are session-local and require locally
recreating the child first. Secrets and QR displays are cleared on leaving/backgrounding.

The guided profile is English 12 words. Existing advanced tools retain English,
Spanish and Portuguese, 12/15/18/21/24 words and manual index selection. The advanced
manual tools do not reserve indices. New children should use the guided registry.

## Public fixtures

- `test-vectors/bip85-guided.json`: BIP39 public zero-entropy parent (`abandon` × 11,
  `about`); 16 cases covering parent passphrase `TREZOR` or empty, independent child
  passphrase `public-child-passphrase` or empty, indices 0/1 and mainnet/testnet.
  Native Kotlin and Swift independently match the web-generated mnemonics,
  child fingerprints and three BIP84 receive references.
- `test-vectors/bip85-metadata.json`: the same portable registry imported and
  recreated on all platforms, including a protected testnet child.
- Existing official BIP39/BIP32/BIP84 and BIP85 published vectors remain in the
  regression suites. The new composed workflow cases are public regression fixtures,
  not misrepresented as published BIP85 specification vectors.

## BlueWallet on physical S22

BlueWallet 8.0.4, Android build 1793805164, official release APK. Device SM-S901B,
Android 16. The app was newly installed without clearing another application's data.
Only the public child mnemonic was typed into Import wallet, using the normal UI.
No parent mnemonic, parent seed or private root was transferred.

Public child at `m/83696968'/39'/0'/12'/0'`:
`prosper short ramp prepare exchange stove life snack client enough purpose fold`.
BlueWallet imported it as **HD SegWit (BIP84 Bech32 Native)**. Its normal
Wallet details → Show addresses → Receive screen displayed:

| Index | BIP84 path | Observed BlueWallet address |
| --- | --- | --- |
| 0 | `m/84'/0'/0'/0/0` | `bc1qgt7wkrnz232usu755nn3e7g0glu7tje74cq42w` |
| 1 | `m/84'/0'/0'/0/1` | `bc1q9cd5r8uutpdxwc9g9x2f58qy66e02020rrkdf6` |
| 2 | `m/84'/0'/0'/0/2` | `bc1q6n7vyae7c7ymsc3l27medxauyk5cr38sqjrtxl` |

All three match WalletManager. The producer root session was destroyed, reopened
from the same public parent and the child recreated: same mnemonic, fingerprint
and all three addresses, compared again to the captured BlueWallet UI.
Web UI tests also reload the app and restore metadata into an empty registry before
allocating the next index. Native persistence tests construct a new repository and
recreate the saved child. SwiftUI UI tests terminate/relaunch the app and reopen parent.

Evidence: `docs/evidence/bluewallet-s22-bip85-addresses.xml` and
`docs/evidence/bluewallet-s22-bip85-recreation.json`.
This was a typed-word external app rehearsal, **not an optical QR scan**. No transaction
was signed, sent or funded. The consumer may query its own network during discovery.
A reference match checks derivation, not spending capability or complete backup recovery.

## BlueWallet on physical iPhone

BlueWallet 8.0.4 (App Store build 6801904119981), iPhone 13 mini running iOS 27.2.1.
The user installed and opened the official App Store app. XCTest imported only the
same public child phrase, opened its wallet details and verified that the three
receive references exist in the consumer UI. The test then opened a fresh
WalletManager session, reopened the public parent, recreated child index 0 and
compared the three BlueWallet references in the guided UI. **Passed, 78.018 s**.
The normal guided flow also independently passed on this physical iPhone with a
full app terminate/relaunch and parent reimport (**104.255 s**).

The consumer screenshot is black because BlueWallet protects screen capture;
that protection was left enabled. Evidence is the passing XCTest result and the
WalletManager comparison screenshot, not a claimed optical or readable consumer image:

- `docs/evidence/bluewallet-iphone-bip85-tests.json`
- `docs/evidence/bip85-iphone-reference-comparison.png`

Earlier attempts exposed a test selector mismatch (the consumer wallet card is a
button rather than static text); this was corrected and the consumer test rerun
successfully. An initial device runner automation startup timed out before tests
started; the next run initialized successfully. No real wallet data was imported.

## Platform test results

- Android: 24 JVM tests, debug APK build and Lint passed. Ten S22 regression methods
  covering accounts, derivation and BIP85 passed; the final focused suite contains
  three BIP85 methods (flow/reveal/compare/background hiding, portable metadata,
  persistence/stale writes/corruption/import), all passed on the physical S22.
- Swift WalletCore: 27 tests passed, including all 16 guided public cases and the
  shared portable metadata. Native derivation independently matches Kotlin and web.
- Web: 22 Node tests and Vite production build passed. 32 Playwright cases passed against the production preview, serially, at desktop 1280×900 and mobile 390×844, including light/dark guided flows. After the final guided-control ordering/card disclosure adjustment, all ten targeted BIP85 browser cases passed again (12.4 s). A prior parallel run completed its cases but hung during worker shutdown; the serial rerun exited successfully.
- iOS Simulator (iPhone 18 Pro, iOS 27.0): four UI regression methods passed: advanced derivation tools, accounts/restart, guided BIP85/restart, invalid words/reset. Xcode reported **TEST SUCCEEDED**. Actual iPhone results are separate above.

The final Android debug build was reinstalled after instrumentation removed its
package. Existing production data and unrelated BlueWallet wallets were not cleared.
The S22 public consumer wallet is labelled `PUBLIC BIP85 TEST - NEVER FUND`.

## Known limits

- Only English 12-word mainnet children without a child passphrase are qualified in
  BlueWallet 8.0.4 on both devices. Testnet/passphrase options are generic BIP39 profiles.
- No BlueWallet optical QR test was performed; both external rehearsals typed public
  child words. The previous account-milestone S22 optical result is a separate test.
- Session-local success is deliberately not exported as proof of recovery. No signing,
  funding, chain-history recovery or spending was tested.
- Local metadata is not a substitute for the parent backup and any independent child
  passphrase. Clearing local metadata can lose the allocation history; restore it first.


## Sources

- [BIP85 specification](https://github.com/bitcoin/bips/blob/master/bip-0085.mediawiki)
- [Official BlueWallet downloads](https://bluewallet.io/download/)
- [Import a wallet](https://bluewallet.io/docs/import-wallet/)
- [Show receive addresses](https://bluewallet.io/docs/show-addresses/)
