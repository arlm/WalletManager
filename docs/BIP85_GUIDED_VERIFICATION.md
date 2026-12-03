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
- Web: 23 Node tests passed after adding the optical fixture regression; the Vite production build passed in the implementation milestone. 32 Playwright cases passed against the production preview, serially, at desktop 1280×900 and mobile 390×844, including light/dark guided flows. After the final guided-control ordering/card disclosure adjustment, all ten targeted BIP85 browser cases passed again (12.4 s). A prior parallel run completed its cases but hung during worker shutdown; the serial rerun exited successfully.
- iOS Simulator (iPhone 18 Pro, iOS 27.0): four UI regression methods passed: advanced derivation tools, accounts/restart, guided BIP85/restart, invalid words/reset. Xcode reported **TEST SUCCEEDED**. Actual iPhone results are separate above.

The final Android debug build was reinstalled after instrumentation removed its
package. Existing production data and unrelated BlueWallet wallets were not cleared.
The S22 public consumer wallet is labelled `PUBLIC BIP85 TEST - NEVER FUND`.

## Optical child-phrase QR rehearsal (physical devices)

This follow-up is separate from the typed-word rehearsals above. The QR was displayed
on the computer screen, and the user confirmed aiming each phone's rear camera at it.
Only public BIP39/BIP85 fixtures were used. No words were typed/pasted into the import
field; no Photos/file import, scanner custom input, injected camera frame or mocked
scan result was used. Camera permission was granted through the normal system prompt.
No camera preview frames or images of the surrounding room were retained.

The supplemental public fixture uses child index **2**, distinct from index 0 used by
the original typed-word rehearsals:

- Parent: public BIP39 zero-entropy 12-word mnemonic; no parent/child passphrase.
- Child path: `m/83696968'/39'/0'/12'/2'`, English, 12 words, mainnet.
- Child words: `comfort onion auto dizzy upgrade mutual banner announce section poet point pudding`.
- Encoding: literal BIP39 words separated by ASCII spaces, QR correction M, four-module
  margin, 1000-pixel PNG. Same text payload as the guided **Show child phrase QR** action.
- Canonical payload and expected references: `docs/fixtures/bip85-optical-public.json`.
- QR: `docs/fixtures/bip85-optical-public.png`.
- PNG SHA256: `c1735edf83511c35d005bf2335887f40b3dc2be235790087bd002725c5aab064`.
- A Node regression test independently decodes the PNG with ZXing, asserts the exact
  child mnemonic and verifies its BIP85 derivation and three references. **23 Node tests passed**.

| Receive index | Expected BIP84 address |
| --- | --- |
| 0 | `bc1q2fpngdcn744uujydh7dsjp4k6qav0vx6gy4jt9` |
| 1 | `bc1qdll5wzf6fvq264f90nncf7hx7d2vj4tttx5cjl` |
| 2 | `bc1qfh685nceh08repjmcstf4pmymvzw578ruxkq0l` |

### S22 optical result

**Passed.** BlueWallet 8.0.4 on physical SM-S901B / Android 16.
The Import wallet field was empty before tapping **Scan**. Camera service recorded
BlueWallet connecting to rear camera 0 on 2026-12-03 at 23:55:06 CET and disconnecting
at 23:55:09 CET. The normal scanner returned and BlueWallet created a new BIP84 wallet.
All three references above matched its **Show addresses → Receive** UI exactly.
The new test wallet was labelled `PUBLIC OPTICAL BIP85 2 - NEVER FUND`; the existing
index-0 test wallet and all other data were preserved.

Evidence:

- `docs/evidence/bluewallet-s22-optical-empty.xml`
- `docs/evidence/bluewallet-s22-optical-camera.txt`
- `docs/evidence/bluewallet-s22-optical-addresses.xml`
- `docs/evidence/bluewallet-s22-optical-result.json`

### iPhone 13 mini optical result

**Passed as a guided physical scan followed by automated reference verification.**
BlueWallet 8.0.4 (App Store build 6801904119981), physical iPhone 13 mini / iOS 27.2.1.
The user opened **Scan** manually from the empty Import wallet screen, confirmed seeing
the camera preview and aimed the rear camera at the same computer-displayed QR.
The consumer recognized/imported the public index-2 child. XCTest then activated the
existing consumer session (without relaunching/resetting or entering words) and
confirmed all three receive references in **Show addresses**. The resulting public
AX row labels exactly contain the expected addresses. **Xcode TEST SUCCEEDED**;
post-scan verification took **10.017 s**, finishing on 2026-12-04 at 00:07:23 CET.
That duration measures automated reference verification, not the human aiming time.

Three earlier attempts to automate the complete navigation failed in selecting/opening
controls or off-screen carousel cards. The user reported **Manage Wallets without a
scan**. Those runs are not counted as optical passes. The final result uses the
explicitly confirmed manual camera opening and the subsequent passing address check.
No test bypass or text/image injection was used to make the scan succeed.

Evidence:

- `docs/evidence/bluewallet-iphone-optical-result.json` (observed public AX rows)
- `docs/evidence/bluewallet-iphone-optical-tests.json` (physical-device XCTest result)
- `WalletManagerUITests.testBlueWalletPhysicalChildQRCode` (guided setup documented
  in the test; physical iPhone only; Simulator skips)

BlueWallet's screenshot protection remained enabled. No black screenshot is offered
as proof of QR decoding. The initial typed-word index-0 rehearsal remains a separate
result; this follow-up used a distinct, publicly reproducible index-2 child.

## Known limits

- Only English 12-word mainnet children without a child passphrase are qualified in
  BlueWallet 8.0.4 on both devices. Testnet/passphrase options are generic BIP39 profiles.
- Optical QR decoding is now confirmed on both physical phones for the public English/12-word/mainnet/no-child-passphrase profile. The iPhone run required manual scanner opening; only its subsequent reference verification was automated. The previous account-milestone S22 optical result remains a separate test.
- Session-local success is deliberately not exported as proof of recovery. No signing,
  funding, chain-history recovery or spending was tested.
- Local metadata is not a substitute for the parent backup and any independent child
  passphrase. Clearing local metadata can lose the allocation history; restore it first.


## Sources

- [BIP85 specification](https://github.com/bitcoin/bips/blob/master/bip-0085.mediawiki)
- [Official BlueWallet downloads](https://bluewallet.io/download/)
- [Import a wallet](https://bluewallet.io/docs/import-wallet/)
- [Show receive addresses](https://bluewallet.io/docs/show-addresses/)
