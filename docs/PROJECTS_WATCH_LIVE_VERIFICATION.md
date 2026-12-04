# Physical device, consumer wallets and live providers

Validation date: 2026-12-04 (Europe/Berlin). Work remains on PR #2's source
`codex/bip85-guided-recovery`, based on `feat/wallet-account-workflows`.
No merge or release. All wallets below are public test fixtures; never fund them.

## Physical iPhone

Device: iPhone 13 mini, iOS 27.2.1. XCTest runs against the installed signed native
app, with a unique metadata directory per test. Simulator results are reported
separately in [the milestone report](PROJECTS_WATCH_VERIFICATION.md).

The first run failed before tests while enabling automation. After the operator
unlocked the phone and enabled Settings → Developer → Enable UI Automation,
XCTest initialized successfully. Failed navigation attempts are not passes.

`testFreelasAccountsAddressesRecoveryAndRestart` passed in 87.617 seconds:
created a BIP84 account, issued distinct references, opened its public QR, restarted,
issued index 2 without reuse, and verified the recovery card's next index 3 and
matching reference address.
[Physical recovery screenshot](evidence/projects-watch/live/iphone-freelas-recovery.png).

`testProjectInvoicePersistsCancellationAndWatchOnlyNeedsNoRoot` passed again in
39.196 seconds: exact 1000-satoshi URI, cancellation persisted, and rootless watch
screen after process restart. [Invoice](evidence/projects-watch/live/project-invoice-cancelled.png)
and [rootless screen](evidence/projects-watch/live/watch-only-without-root.png).

`testPhysicalWatchOnlyLiveProviders` passed in 134.056 seconds in fresh public-only
sessions for each endpoint. Both Blockstream and mempool.space returned complete
snapshots at height 978740 with zero confirmed/unconfirmed sats. Highest issued
indices were 0/0, with 20-address lookahead on both branches. This physical scope
is separate from the wider 0–25 receive scan in the Node integration below.
[Native observations](evidence/projects-watch/live/iphone-live-provider-observations.json),
[Blockstream screen](evidence/projects-watch/live/iphone-live-blockstream.png),
[mempool.space screen](evidence/projects-watch/live/iphone-live-mempool.png).
[Mixed attempt summary](evidence/projects-watch/live/iphone-mixed-attempt-summary.json)
retains both failures in that run; only the named Freelas test passed.

`testGuidedDerivedWalletRecoveryAndRestart` passed in 106.282 seconds: recreated
the public index-0 BIP85 child after reopening the parent, with three BIP84
reference comparisons. [Recovery screen](evidence/projects-watch/live/bip85-guided-recovery.png).

`testPhysicalTravelClosureLiveProvider` passed in 71.101 seconds against actual
Blockstream: synchronized a public child, explicitly marked invoice review,
archived after checking the declared range, then reopened and required a fresh
synchronization. [Archive](evidence/projects-watch/live/iphone-travel-checked-archive.png),
[reopen](evidence/projects-watch/live/iphone-travel-reopened.png),
[successful two-test summary](evidence/projects-watch/live/iphone-recovery-travel-summary.json).
Earlier attempts tapped the multiline switch label instead of its trailing thumb;
the test now checks the switch value before archiving. The guard correctly refused
closure while it was unreviewed. The [provider case results](evidence/projects-watch/live/iphone-native-provider-case-results.json)
retain that separate failure alongside the passed two-provider test.

## External applications

### Sparrow 2.5.7 on macOS

Actual official application, isolated temporary profile. The release DMG SHA256
matched its official manifest:
`c4b7d4a2f7030950f79df47b3250d76b0c3519177fdf01c482780e1fc4fa6d7c`.
`codesign --verify --deep --strict` passed. No existing wallet was opened or changed.

Imported the production WalletManager receive descriptor through Sparrow's wallet
import UI. Sparrow identified a watch-only Native SegWit wallet, fingerprint
`bebcd9eb`, account path `m/84'/0'/0'`, and derived the corresponding change branch.
Exported the receive and change address tables from the consumer UI. All six
references (both branches, indices 0, 1 and 25) match the public fixture.

Imported production BIP329 JSON Lines through Sparrow's Labels importer. At its
default gap 20, labels for indices 0 and 1 appeared, while index 25 did not.
In Settings → Advanced, increased gap to 40, applied the wallet settings, then
reimported labels. All three labels, including index 25, appeared in the exported
consumer table. This demonstrates why retaining the highest issued index matters.
Simply editing the gap without applying settings was insufficient.

Sparrow also connected to its public Electrum server and displayed no transactions
for this public child. That observation does not establish a universal recovery
range or prove future deposits cannot occur.

Evidence: [result](evidence/projects-watch/live/sparrow-result.json),
[receive CSV](evidence/projects-watch/live/sparrow-receive-addresses.csv),
[change CSV](evidence/projects-watch/live/sparrow-change-addresses.csv),
[labels at gap 20](evidence/projects-watch/live/sparrow-labels-receive.csv),
[labels after applied gap 40](evidence/projects-watch/live/sparrow-labels-gap40-applied.csv).
Production export inputs: [receive](evidence/projects-watch/live/sparrow-input-receive.txt),
[change](evidence/projects-watch/live/sparrow-input-change.txt),
[BIP329](evidence/projects-watch/live/sparrow-input-labels.jsonl).

### BlueWallet 8.0.4 on the physical iPhone

**Passed on the physical iPhone, 23.498 seconds.** After failed automated
navigation attempts, the operator opened the normal Add wallet → Import wallet
screen and left its phrase field empty. `testBlueWalletPreparedPublicChildImport`
activated the unmodified App Store app without restarting it, checked the empty
field, entered only the public index-31122026 child phrase and imported it.
The parent phrase was not entered into BlueWallet. Qualified profile: English,
12 words, mainnet, BIP84 account 0, no child passphrase; receive indices 0–2.

Opened Wallet details → Show addresses in the external app and observed exact
matches for receive indices 0, 1 and 2. The attachment records the actual public
accessibility rows, separately from expected references. [Observed addresses](evidence/projects-watch/live/bluewallet-iphone-public-import.json)
and [XCTest summary](evidence/projects-watch/live/bluewallet-iphone-summary.json).
Existing consumer wallets were not deleted to reset the test. The app's screenshot
protection remained enabled; black captures are not evidence of address matches.

Earlier automatic attempts failed or were interrupted and do not count as passes.
The successful run includes manual screen preparation; 23.498 seconds excludes
that operator step. This was normal phrase input, not a new optical scan. The
separate native BIP85 recreation test above uses the public index-0 child; the
new BlueWallet child uses the same public fixture as Sparrow and live providers.
No funded recovery or spending result is claimed.

## Live providers

Ran the production web `scanAccount` against actual HTTPS Blockstream and
mempool.space Esplora services, with no mocked HTTP. Fixture:
[test-vectors/live-public-watch.json](../test-vectors/live-public-watch.json),
BIP85 index 31122026 from the public BIP39 zero-entropy 12-word vector.
The script spaces requests by 1250 ms and records each actual status.

| Provider | Result | Snapshot height | Requests | HTTP 429 |
| --- | --- | --- | --- | --- |
| Blockstream | Complete snapshot, passed | 978739 | 51 | 0 |
| mempool.space | Complete snapshot, passed | 978739 | 52 | 1, recovered |

Receive indices 0–25 and change indices 0–19 were checked. Both returned zero
confirmed/unconfirmed balance and no pending activity for this public child.
The separate, widely used public BIP84 vector address returned nonzero historical
received value (4,084,249 sats), so response parsing was also checked against a used
address. No funds were sent, signed or spent.

A live HTTP 429 initially failed correctly as “balance unknown”. Added bounded,
cancelable retry handling to all three production readers: at most three attempts,
respecting numeric Retry-After with a maximum wait of 60 seconds per retry and
30/60-second fallback. Permanent failure still rejects the snapshot. A regression
test covers recovery and permanent 429 failure. A server-reported tip is not an
independently validated Bitcoin node.

[Raw provider evidence](evidence/projects-watch/live/providers.json).
Reproduce from `webApp/`: `node scripts/verify-live-providers.mjs`.
This queries only public addresses, does not transmit a seed or full descriptor,
and writes a new dated report; results and chain heights will change.

## Regression and limits

After the rate-limit change: web 28 core tests and production build passed;
Swift WalletCore 29 tests passed; Android 24 JVM tests, debug build and lint passed.
All 40 Playwright flows passed again against the production preview at desktop and
mobile widths (49.5 seconds).
The deterministic fixtures retain partial payment, pending, reorg, discovery-gap
and failure coverage. These are distinct from live-provider observations.

No funded wallet, transfer of remaining funds, signing or spending rehearsal was
performed. No claim is made for native accessibility audit, complete discovery
outside declared ranges, future deposit prevention, or key revocation by archival.

## Reproduction

From the repository root, select the connected physical iPhone and configured
signing team, then use the shared WalletManager scheme:

```sh
xcodebuild -project iosApp/WalletManager.xcodeproj -scheme WalletManager \
  -destination 'platform=iOS,id=<physical-iPhone-UDID>' \
  DEVELOPMENT_TEAM=<configured-team> -allowProvisioningUpdates \
  -collect-test-diagnostics never \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testFreelasAccountsAddressesRecoveryAndRestart \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testProjectInvoicePersistsCancellationAndWatchOnlyNeedsNoRoot \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testPhysicalWatchOnlyLiveProviders \
  -only-testing:WalletManagerUITests/WalletManagerUITests/testPhysicalTravelClosureLiveProvider test
```

Live results require internet access and may correctly fail if a provider is
unavailable or the chain tip changes. Check the named test result, not screenshots
alone. The BlueWallet prepared-import test is a separate operator-assisted test;
open its normal Import wallet screen with an empty input before running it. It
uses ordinary public phrase input, not a backdoor, scanner injection or patched
consumer application. Never clear existing consumer wallets to prepare a test.

[Regression result summary](evidence/projects-watch/live/regression-results.json).

For the prepared external-app run, after opening its empty normal import screen,
use the same Xcode command with only
`-only-testing:WalletManagerUITests/WalletManagerUITests/testBlueWalletPreparedPublicChildImport`.
The script's `--fixtures-only` option validates all public reference addresses
without making network requests.

## Acceptance follow-up, 2026-12-04

Subsequent implementation changes and fresh physical/live results are recorded in
[ACCEPTANCE_CLOSURE.md](ACCEPTANCE_CLOSURE.md). Consumer results above remain
scoped to the tested versions and fixtures; no new optical or spending claim is made.
