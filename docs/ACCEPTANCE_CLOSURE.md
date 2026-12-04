# PR #2: acceptance closure

Date: 2026-12-04. Branch: `codex/bip85-guided-recovery`. Parent baseline:
`4b6a71c6670071736972c8e2960a66976b8f3755`. No merge or release.

## Implementation

- Web clears invoice review when account/discovery settings change. Empty,
  fractional, exponential or malformed heights reject the complete scan.
- Native settings changes remove both the snapshot and displayed old balance.
  Android exposes a polite accessibility live region; iOS announces changed status
  when VoiceOver is active. Review controls expose their state.
- Public watch metadata v2 adds lookahead 1–100, migrates v1 in memory with default
  20 and preserves known issued indices. All three readers use the chosen value.
- Account metadata import validates/merges a preview and requires confirmation;
  cancellation does not write. The transactional store remains responsible for
  conflict and monotonic-index checks at confirmation.
- Rehearsals select the destination and actual version, invalidate changed
  references and export a public comparison record. No compatibility certificate
  is inferred from imported metadata or a user-entered application name.
- Planned funding and receive-side observed receipts are separate. Observation
  exports include provider, height, tip, time and a warning about self-transfers.
- Checked archival requires a fresh complete zero scan, no mempool, invoice review,
  actual watch metadata export and saved-backup/card confirmation. Unchecked
  archival still requires a reason. Reopening removes current confirmation.
- Web review controls and long Material buttons wrap at 200% text. Native fields
  retain visible labels and accessible names; backup confirmation is shown after
  export rather than as an unavailable control.

## Controlled chain acceptance

`test-vectors/chain-scenarios.json` is shared by web, Swift and Android. Cases cover
empty, partial, excess, pending, spent, reorg-removed, deposit-after-archive and
positive change-branch balance. Actual scanner tests reject a changing tip,
exhausted discovery and a cancelled late response; a later stable scan recomputes
observations. These are deterministic injected Esplora responses, not funded-chain
or live-mempool transactions. No funds or real secrets are required.

## Verification results

| Check | Current result | Evidence |
|---|---|---|
| Web core / production build | 31 tests passed; Vite build passed | `verification-summary.json` |
| Web UI | 46 passed, desktop 1280×900/mobile 390×844; light/dark, keyboard, 200% text | web screenshots below |
| Swift WalletCore | 32 passed | `verification-summary.json` |
| Android JVM / build / lint | 24 passed; APK and lint passed | `verification-summary.json` |
| Physical S22, Android 16 | 12 selected regression tests passed; affected core/UI rerun passed | `android-s22-12-tests.xml` |
| S22 text scale 2.0 | Travel workflow passed; actual dynamic color roles >=4.5; polite status/state semantics | `android-s22-large-text-a11y.xml` |
| Physical iPhone 13 mini, iOS 27.2.1 | Guided BIP85/restart, destination/version: passed 158.102 s | `iphone-guided-run-results.json` |
| iPhone actual HTTPS providers | Blockstream + mempool.space, root closed, passed 171.394 s | `iphone-live-observations.json`, `iphone-provider-run-results.json` |
| iPhone travel | Actual Files export, backup attestation, fresh Blockstream scan, checked archive/reopen: passed 245.624 s | `iphone-closure-mixed-run-summary.json`, captures |
| iPhone invoice/rootless screen | Passed 37.251 s in same physical run | `iphone-closure-mixed-run-summary.json` |
| iPhone largest text/dark audit | Contrast, clipping and hit regions passed 39.138 s, no exclusions | `iphone-largest-text-summary.json` |
| Spoken screen-reader operation | **TalkBack and VoiceOver passed**, reported by the operator on physical devices | `manual-screen-readers.json`; scoped manual checks, no audio recording |

Evidence files are under [evidence/acceptance-closure](evidence/acceptance-closure/).
Failed setup/navigation/audit attempts remain failures. In particular, the mixed
physical run had two passes and one contrast failure; the corrected caption
implementation passed the separate final audit. Earlier mixed runs are preserved
as individual outcomes, not relabeled as whole-suite passes. Xcode retention pruned
those earlier bundles, so their small result files are explicitly log-derived.

The S22 travel test uses the real UI, scanner and system document picker with
injected deterministic HTTP responses. The iPhone travel test uses actual HTTPS.
Normal and enlarged S22 flows include positive balance, pending transactions,
offline failure, zero closure, later deposit and changed-settings invalidation.
The original S22 system font scale was restored to 1.0; the final debug app was
installed/launched for the manual TalkBack check. The iPhone app remains installed.
The operator subsequently confirmed both TalkBack and VoiceOver without problems.
These are manual observations, distinct from the automated audits; they do not
constitute a comprehensive accessibility certification.

### Physical account import follow-up

Physical S22 on 2026-12-04: one selected instrumentation test passed, zero failures
and zero ignored (TestRunner log included in `android-import-preview-result.json`).
The test creates a uniquely named public JSON document in Downloads, chooses it
through the real system picker, checks the preview and original durable data,
cancels and checks no account was imported, then repeats the selection and confirms.
The imported account has the expected next receive index 7. Cleanup only removes
that public document and its unique fixture wallet metadata.

Physical iPhone 13 mini, iOS 27.2.1: the corresponding XCTest passed with one test,
zero failures and no skipped tests. It exports real public account metadata through
Files, creates a newer invoice, selects the older exported document through the
real Files picker, reviews the preview, cancels and restarts. The newer invoice is
retained. Confirming the same older document also preserves that invoice. A second,
empty isolated destination proves cancel does not persist the incoming account
across restart; explicit confirmation persists it across another restart.

See `iphone-import-preview-summary.json` and the five `iphone-account-import-*.png`
captures. The final xcodebuild command exited 0; its session took 146.215 seconds
including runner setup. The earlier stale runner lost its connection after waiting
for unlock; the first fresh attempt failed only on a button-vs-cell picker query.
That failure remains recorded in `iphone-import-picker-failed-attempt.json`, with
private picker listings removed. After correcting the selector, the initial flow
passed; the strengthened full scenario above then passed too. Only test selectors
and assertions changed; production import behavior was unchanged.

### Acceptance matrix

| Plan criterion | Implementation and validation |
|---|---|
| Recovery card without secrets; restart; wrong network/passphrase/path | Existing shared vectors and guided regressions retained. Rehearsal now requires destination/version and exports public results. |
| Independent consumer rehearsal | Previous physical BlueWallet 8.0.4 fixtures on both phones and Sparrow 2.5.7 descriptor/BIP329 results retained in the linked live report; this follow-up does not claim another optical scan. |
| Invoice allocation, cancellation and no index reuse | Core/transaction tests plus web and physical native invoice flows pass. |
| Metadata import preview/confirm/cancel and conflicts | Implemented on all three platforms; web preview/cancel UI and core atomic/conflict tests pass. Physical S22 `AccountImportPreviewFlowTest` passed using the actual OpenDocument picker: preview does not write, cancel preserves data, and explicit confirmation imports the account at index 7. Physical iPhone XCTest also passed: real Files export/selection, cancel and confirm with restart, an empty destination and preservation of newer invoice records. |
| Discovery configuration and bounds | Watch v1 migration/default20 and strict v2 lookahead1–100 tested in all cores. Both receive/change branches and cap failure tested. |
| Partial/excess/reorg/change/late deposit | Shared deterministic cases pass in all three readers; web and S22 exercise travel transitions. No regtest node or funded transactions claimed. |
| Checked closure blocks positive/pending/offline/incomplete | Scanner and closure regression tests pass. Actual metadata export and saved-backup/card attestation gate the action. |
| Funding planned vs observed | Distinct UI and public export on all platforms; web download assertions pass. Observation is historical receive-side receipts, not net funding. |
| Large text, contrast, keyboard and native navigation | Web desktop/mobile 200%, S22 scale2.0 and iPhone largest text audit pass. Spoken VoiceOver/TalkBack checks passed according to the operator; see the scoped manual record. |

### Captures

- iPhone import: [preview](evidence/acceptance-closure/iphone-account-import-preview.png), [cancel/restart with empty destination](evidence/acceptance-closure/iphone-account-import-cancel-empty-after-restart.png), [confirmed import persisted](evidence/acceptance-closure/iphone-account-import-confirm-persisted.png), [newer invoice preserved](evidence/acceptance-closure/iphone-account-import-confirm-monotonic.png).


- [Web mobile 200%](evidence/acceptance-closure/web-mobile-200-percent.png), [desktop 200%](evidence/acceptance-closure/web-desktop-200-percent.png).
- [S22 checked archive](evidence/acceptance-closure/android-s22-archived.png), [scale2.0](evidence/acceptance-closure/android-s22-large-archived.png), [settings invalidated](evidence/acceptance-closure/android-s22-invalidated.png).
- [iPhone checked archive](evidence/acceptance-closure/iphone-travel-checked-archive.png), [reopened](evidence/acceptance-closure/iphone-travel-reopened.png), [largest text/dark](evidence/acceptance-closure/iphone-largest-text-dark.png).

### Reproduction

- Web: `npm test`, `npm run build`, then `WEBAPP_TEST_PREVIEW=1 CI=1 PLAYWRIGHT_CHANNEL=chrome npm run test:ui -- --workers=2` from `webApp/`.
- Swift: `swift test --package-path iosApp/WalletCore`.
- Android: JDK17, SDK35; `:app:testDebugUnitTest :app:lintDebug :app:assembleDebug` and selected connected tests (`ChainAcceptanceTest`, `WatchTravelFlowTest`, guided/project/expressive regressions). Test-only public fixtures and isolated stores.
- iPhone: Xcode27.1, physical destination; `xcodebuild ... -collect-test-diagnostics never -only-testing:WalletManagerUITests/WalletManagerUITests/<test> test`. Scoped test names appear in attached summaries. No developer-mode/device identifier is required in published evidence.


## Acceptance limits

Public provider snapshots remain server-reported observations. A declared range
and finite lookahead cannot rule out activity outside that range or future deposits.
Archival does not revoke a wallet. No signing, spending, funded transfer, background
payment alert or cryptographic spending budget is claimed.
