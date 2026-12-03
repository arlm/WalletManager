# Account workflows verification — 2026-12-03

Branch: `feat/wallet-account-workflows`. Signed ancestor:
`da7612518807960f59663e08ef3967e49ab38ad0` (original commit object and SSH
signature retained). `main` remains `1903584f1aa09324c6f6527385a93b4f69051bbd`.
The existing native/web/QR history was merged into this feature branch; no rebase,
amend, main merge or release tag was used.

## Android

- 23 JVM tests passed, including 78 shared BIP39 cases, 17 official BIP32 paths,
  BIP84 receiving vectors, legacy recovery, namespace/card parity, Unicode labels
  and retention beyond ten records.
- `:app:assembleDebug` and `:app:lintDebug` passed. The integrated existing toolchain
  is Kotlin 2.4.21 / Compose compiler 2.4.21 / AGP 9.5.3 / Gradle 9.9.3, using JDK 17
  and compile SDK 37.1. No additional dependency upgrade was introduced for this
  milestone.
- 19 instrumentation tests passed on **physical Galaxy S22 (SM-S901B, Android 16)**
  and separately on **API 35 emulator**. These include the account/address/QR/card
  comparison flow, on-device persistence/export/import validation, stale/corrupt
  metadata, failed writes, advanced derivations, scanner lifecycle, image import
  and native navigation selection. A subsequent scoped rerun of the three
  account/persistence tests also passed on both devices; Gradle replaces its
  connected-test report on each run.
- The earlier unattended `physicalCompactCameraScan` attempt timed out without an
  operator presenting the fixture. The guided physical rerun below **passed** and
  closes that pending check. Camera startup/image-import results remain distinct
  from the optical result.

Reproduce from repository root with the installed SDK/JDK configured:

```sh
./androidApp/gradlew -p androidApp :app:testDebugUnitTest :app:lintDebug :app:assembleDebug
./androidApp/gradlew -p androidApp :app:connectedDebugAndroidTest \
  '-Pandroid.testInstrumentationRunnerArguments.notClass=br.com.alexandremarcondes.walletmanager.MnemonicScanTest#physicalCompactCameraScan'
```


### Guided S22 optical rerun — 23:01 CET (Europe/Berlin)

On 2026-12-03, the operator confirmed **QR displayed on another physical screen**
(not a printed sheet) and aimed the **actual S22 rear camera** at the
[public CompactSeedQR fixture](fixtures/public-compact32.png). Only the physical
SM-S901B / Android 16 was selected; no emulator ran in this invocation.

| Test | Result | Device test time |
| --- | --- | --- |
| `physicalCompactCameraScan` | Passed | 3.556 s |
| `cameraStartsAndStopsOnDevice` | Passed | 1.766 s |

**2 tests, 0 failures, 0 errors, 0 skipped.** Gradle finished successfully in 14 s;
the combined device test time was 5.322 s. The
[JUnit evidence](evidence/s22-optical-2026-12-03.xml) retains the original test names,
timings and counts; only the hardware serial is redacted. Its source timestamp is
2026-12-03 22:01:45 UTC (23:01:45 CET).

The optical test hosts the production `ScanQRCodeScreen` with real CameraX
`DEFAULT_BACK_CAMERA`, preview and image analysis. It waits for validated English
24-word review, verifies no wallet is imported before confirmation, checks that
the camera guides disappear after detection, explicitly imports, and compares
**every recovered entropy byte** with the public vector. No camera frame, image
picker result, candidate or recovery words were injected. The separate preview
test confirms streaming readiness, visible guides and cancellation back to the
form. Full-width/full-height guide assertions in the optical test apply when the
preview is observed before detection; an immediate scan may bypass that branch.

Public entropy (32 bytes, QR BYTE mode):

```text
8091a2b3c4d5e6f708192a3b4c5d6e7f90a1b2c3d4e5f60718293a4b5c6d7e8f
```

This is the deterministic test pattern `(index * 17 + 128) & 255`, not a real
wallet secret. The PNG was independently decoded before the physical run and its
32-byte BYTE segment matched exactly. That file check is separate from the
passing camera acquisition.

| Artifact | SHA-256 |
| --- | --- |
| Public QR PNG | `aecd45d5c0ab5f01146bc15e6897ef30a371ad9168ae13126df12c1f1d746b97` |
| Debug app APK | `171cfa82367264d772a61e3b4767b23db9ba3ede734077b58564f3c91badc602` |
| Instrumentation APK | `3c33615f911155da37da78208031ba5ff15ed7d5371920394534c7636f77b226` |

Tested source commit: `d00f59d703c7fd624d9aec3bbb59fee7f6371b73`.
Raw local output: `/private/tmp/wallet-s22-optical-guided.log`; original JUnit:
`androidApp/app/build/outputs/androidTest-results/connected/debug/TEST-SM-S901B - 16.xml`.
No live camera frames are copied into the repository. Test teardown clears the
public wallet from memory; the debug app was stopped and relaunched afterward.

Reproduce with the public QR visible to the rear camera, selecting only the S22:

```sh
ANDROID_SERIAL=<S22_SERIAL> ./androidApp/gradlew -p androidApp :app:connectedDebugAndroidTest \
  '-Pandroid.testInstrumentationRunnerArguments.class=br.com.alexandremarcondes.walletmanager.MnemonicScanTest#cameraStartsAndStopsOnDevice,br.com.alexandremarcondes.walletmanager.MnemonicScanTest#physicalCompactCameraScan'
```

## iOS

- 24 Swift core tests passed on macOS, including the same public derivation and
  metadata fixtures, persistence/reload, failed writes, conflicting/stale records,
  wallet/network isolation and Unicode limits.
- SwiftUI Simulator build passed with Xcode 27.1; deployment target remains iOS 17.
  Liquid Glass uses the existing availability/accessibility fallback style.
- Five scoped UI tests passed on **iPhone 18 Pro Simulator (iOS 27.0)** across
  targeted runs: Freelas account/addresses/relaunch/reference comparison, standard
  public-root network/QR, all five advanced derivation tools with QR, invalid input
  and reset cancellation/confirmation, and dark appearance with largest Dynamic
  Type plus text-clipping/hit-region accessibility audit. No physical iPhone run
  is claimed for this milestone.
- The final Freelas rerun also opened/closed the public receive QR, restored the
  session after process relaunch, issued the expected third address and compared
  the recovery reference successfully.
- [iOS recovery comparison](account-recovery-ios.png).
- Debug configuration explicitly defines `DEBUG`; UI tests use a unique test-only
  metadata directory and preserve it across relaunch. They do not erase the normal
  account namespace. Recovery confirmation dismisses the keyboard so its result
  is readable. Reset uses an explicit native alert with cancellation.

```sh
swift test --package-path iosApp/WalletCore
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' CODE_SIGNING_ALLOWED=NO test \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testFreelasAccountsAddressesRecoveryAndRestart \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testImportPublicMnemonicAndShowRootQR \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testAllDerivationToolsWithPublicMnemonic \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testInvalidWordsAndResetConfirmation \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testDarkAppearanceAndLargestTextEmptyState
```

## Web

- 19 Node tests and Vite production build passed.
- 22 Playwright tests passed at desktop (1280×900) and mobile (390×844) widths.
  Development-server and production-preview runs were exercised with installed
  Chrome. The final production run includes light/dark account workflows, reload,
  export followed by restoring into **empty** storage, reference mismatch/match,
  two-tab allocation, corruption blocking, keyboard navigation and QR decoding
  outside the app. No production-only source imports are used by the QR test.
- [Desktop light](../webApp/screenshots/desktop-accounts-light.png),
  [desktop dark](../webApp/screenshots/desktop-accounts-dark.png),
  [mobile light](../webApp/screenshots/mobile-accounts-light.png),
  [mobile dark](../webApp/screenshots/mobile-accounts-dark.png).

```sh
cd webApp
npm test
npm run build
CI=1 WEBAPP_TEST_PREVIEW=1 PLAYWRIGHT_CHANNEL=chrome npm run test:ui
```

## Independent recovery rehearsal

Opened the public BIP39 `abandon … about` vector in the independent
[Ian Coleman BIP39 tool](https://iancoleman.io/bip39/) v0.5.6. Selected Bitcoin,
BIP84, account 0, receiving chain 0, blank passphrase. The visible address table
matched the app/card and shared fixtures:

| Path | Address |
| --- | --- |
| `m/84'/0'/0'/0/0` | `bc1qcr8te4kr609gcawutmrza0j4xv80jy8z306fyu` |
| `m/84'/0'/0'/0/1` | `bc1qnjg0jd8228aq7egyzacy8cys3knf9xvrerkf9g` |
| `m/84'/0'/0'/0/2` | `bc1qp59yckz4ae5c4efgw2s5wfyvrz0ala7rgvuz8z` |

This is an independent derivation rehearsal using public test data, not a consumer
wallet onboarding study, signing/spending test or proof of complete fund discovery.
No real mnemonic or funds were used. Native system file-picker round trips are
not automated here; their encoding, import validation and persistence are covered
by core/device tests. Web download/file-picker restore is exercised end to end.

## Scope

New account, restore account, new receive address/public QR, complete retained
labels, metadata export/import, recovery card and reference comparison are
implemented on all three platforms. New account derivation is always standard
BIP39/BIP84. Legacy entropy recovery is explicit; existing advanced utilities stay
available. Guided BIP85 wallets, descriptor watching, BIP329 and travel-wallet
closure remain outside this milestone.
