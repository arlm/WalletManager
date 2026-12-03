# Account workflows milestone

Delivery branch: `feat/wallet-account-workflows`. Preserve signed commit
`da7612518807960f59663e08ef3967e49ab38ad0` and never modify `main`.

## Sequence and acceptance

1. Reconcile existing QR, native design and cross-platform history without losing
   the signed account implementation. Commit integration separately.
2. Verify standard BIP39/BIP32/BIP84 against shared public vectors, including
   Unicode and passphrases. Keep previous entropy-based recovery explicit.
3. Persist accounts and every issued address label, wallet/network isolated.
   Commit an index before revealing its address. Reject stale concurrent writes,
   corrupted state and decreasing restored indices. Export/import versioned public
   metadata so reinstalling need not lose labels or reissue addresses.
4. Provide New account, Restore existing account, New receive address/public QR,
   recovery card and reference-address comparison on Android, iOS and web.
   Default to BIP39/BIP84; put derivation tools, private exports and batches in
   Advanced. Keep existing advanced BIP85 tools separate from this milestone;
   a guided derived-wallet product flow and external BIP85 rehearsal are deferred.
5. Run unit/build/lint and automated UI checks on each platform. Exercise web at
   mobile/desktop widths and both themes. Record physical versus simulated tests,
   screenshots and any unavailable independent-wallet rehearsal honestly.

## Recovery rules

The app is offline: next free indices are local allocations, never evidence of
on-chain activity. Explain discovery/gap-limit limitations. A recovery card is
public metadata with privacy implications, not a backup of words or passphrase.
Never store secrets in metadata. Only public test fixtures belong in tests.

## Final usability scenario

Open a public BIP39 vector, create Freelas, issue two labeled addresses, restart,
restore the session and issue the next address. Export and restore metadata;
compare the card reference against an independently derived compatible-wallet
address. Wrong wallet/network/reference and invalid metadata must fail safely.

## Commits

Separate planning, integration, shared derivation tests, Android persistence/UI,
iOS workflows, web workflows and verification documentation by purpose. New
commits use Conventional Commits; do not amend or rebase the signed ancestor.

## Delivery record

Implementation and scoped verification are recorded in
[ACCOUNT_WORKFLOWS_VERIFICATION.md](ACCOUNT_WORKFLOWS_VERIFICATION.md). Portable
metadata and recovery behavior are specified in
[ACCOUNT_METADATA.md](ACCOUNT_METADATA.md). Guided optical testing and consumer
wallet usability/signing studies are explicitly distinguished from automated
derivation and UI evidence.

The guided optical S22 check was completed on 2026-12-03 using the public
CompactSeedQR on another physical screen; both optical and preview/cancel tests
passed. See the verification report for the exact timings and JUnit evidence.
