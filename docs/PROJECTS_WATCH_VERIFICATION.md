# Projects, public monitoring and travel: verification

Date: 2026-12-04. Base: PR #2 source branch `codex/bip85-guided-recovery`,
starting at `6ea9283bf5bb52222812bdbd650f3c738e61220e`. No default-branch merge.

## Delivered behavior

Android, iOS and web now share project invoices backed by the existing BIP84
account transaction, metadata v2 with v1 import, cancellation without index reuse,
exact public payment QRs and BIP329 label export. Public receive/change descriptors
can be exported from a private session and imported into a separate watch-only
screen that needs no mnemonic. Watch metadata import is a preview until saved.

An optional, explicitly configured HTTPS Esplora reader checks network genesis,
receive/change discovery ranges, aggregate confirmed/mempool statistics and a stable
server-reported tip. Errors never produce a zero-balance snapshot. Cancel/navigation
stop synchronization; changing network or settings invalidates evidence. Snapshots
are session-local and checked closure expires after 60 seconds.

Guided BIP85 includes a travel template and parent/child separation instructions.
Travel budgeting is an annotation; spending remains external. Reversible archival
records either a checked declared range plus user invoice review or a reason for
archiving without verification. Old recovery-card and BIP85 recreation behavior
remains covered by the pre-existing regression suites.

## Web checks

- `npm test`: 27 tests passed, including invoice migration, conflict handling,
  exact satoshis, public descriptors on both networks and discovery past a gap of 25.
- `npm run build`: passed.
- `WEBAPP_TEST_PREVIEW=1 CI=1 PLAYWRIGHT_CHANNEL=chrome npm run test:ui -- --workers=2`:
  40 tests passed against the production build at desktop 1280×900 and mobile
  390×844. Includes project persistence/cancellation/QR/export, rootless public
  monitoring, checked closure, partial-payment reconciliation after cancellation, restart invalidation, existing BIP85 recovery,
  keyboard/navigation and light/dark regressions.
- Reviewed screenshots: [desktop projects](evidence/projects-watch/web-desktop-projects-light.png),
  [mobile projects](evidence/projects-watch/web-mobile-projects-dark.png),
  [desktop watch/travel](evidence/projects-watch/web-desktop-watch-travel.png),
  [mobile watch/travel](evidence/projects-watch/web-mobile-watch-travel.png).
- Initial development-server runs were discarded after HMR/session reset and a
  reused server shutting down during another run. The production-preview run above
  is the completed regression result. Chrome was used because the pinned Playwright
  Chromium binary was not installed.

## Android checks

- JDK 17; existing repository toolchain retained. No dependency/toolchain upgrade.
- `:app:testDebugUnitTest`: 24 JVM tests passed.
- `:app:assembleDebug` and `:app:lintDebug`: passed.
- Physical Galaxy S22 (SM-S901B, Android 16), connected serial ending `ZWVD`:
  `ProjectWorkflowTest` (two tests) and `ProjectInvoiceFlowTest` (one UI test) passed.
  [JUnit evidence](evidence/projects-watch/android-s22-tests.xml).
- Shared public fixture checks invoice amounts/migration, receive/change descriptor
  derivation, wrong network, independent public address derivation, isolated atomic
  stores, stale writes and a received payment beyond an unused gap. UI creates an
  invoice, renders its public payment QR, cancels and verifies the durable cursor.
- This UI test uses a public mnemonic and a unique public fixture passphrase. Cleanup
  removes only that fixture's account file. Core storage tests use an isolated
  ContextWrapper directory; no existing wallet metadata is cleared.
- Rendering a QR in this test is not a physical optical scan or a consumer-wallet
  import. No real funds were sent and no spending was tested.

## Swift and iOS checks

- `swift test --package-path iosApp/WalletCore`: 29 tests passed, including the same
  public invoice/descriptor fixture, atomic watch store, wrong network, discovery
  beyond a gap, stale snapshots, pending transactions and offline failure.
- Simulator app build passed with signing disabled.
- `testProjectInvoicePersistsCancellationAndWatchOnlyNeedsNoRoot` passed on the
  iPhone 18 Pro Simulator, iOS 27.0. It creates a 1000-satoshi invoice, verifies the
  exact public URI, cancels it and opens public monitoring after process restart
  without reopening the root. The test uses an isolated metadata directory.
- Final Xcode run used `-collect-test-diagnostics never` and completed with
  `TEST SUCCEEDED`. Earlier runs passed assertions but stalled collecting diagnostics.
  Screenshots: [invoice](evidence/projects-watch/ios-simulator-invoice.png),
  [rootless public screen](evidence/projects-watch/ios-simulator-watch.png),
  [machine-readable result](evidence/projects-watch/ios-simulator-summary.json).
  Xcode records an “Invalid frame dimension” runtime warning; scoped assertions passed.
  A full native accessibility audit was not run.
- No physical iPhone test or new BlueWallet/other consumer-wallet qualification was
  run for this milestone. Historical BIP85 evidence remains in BIP85_GUIDED_VERIFICATION.md;
  it is not evidence of these new workflows or complete fund recovery.

## Practical limits and remaining plan coverage

- One selected public account per network. Export metadata before replacing it.
- Project identity is the dedicated named BIP84 account, rather than a separate
  project table. Payment observations are shown by address index in public monitoring and reconciled
  by invoice in the optional project query. The offline list retains “Payment unknown”
  until queried. Transaction-by-transaction history is not delivered here.
- Administrative cancellation, manual expiry and archival are available in the
  invoice UI. Due-date scheduling and automatic expiry are not implemented. Open-invoice review at travel closure is an explicit user attestation across
  issuing apps, not automatic discovery of invoices in every external app.
- Public descriptor support is intentionally BIP84 wpkh, xpub/tpub and separate 0/1
  branches. No new external BIP329 or descriptor consumer/version was qualified.
- Network checks use deterministic Esplora fixtures and mocked browser HTTP. No live
  provider, regtest node, funded wallet, transfer of remaining funds or full spending
  rehearsal was exercised. A server-reported snapshot is not independent chain validation.
- A declared range and 20-address lookahead cannot rule out activity beyond the
  declaration or future deposits. Exhausting the scan cap fails instead of approving
  closure. No background payment alerts, key revocation or cryptographic budget limit.

The product flows are implemented on all three platforms. External consumer
qualification, live-provider checks and physical iPhone verification above remain
unverified acceptance checks; automated fixture results do not replace them.
