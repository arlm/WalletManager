# Project invoices and public account metadata

Implemented on `codex/bip85-guided-recovery`, the source branch of PR #2.
Android, Swift and web use `test-vectors/projects-watch.json` as a portable public
fixture. No mnemonic, seed, private key or passphrase belongs in either format.

## Accounts v2

The existing `walletmanager-accounts` envelope and storage identity remain unchanged.
Accounts without project data still export v1. The first invoice upgrades the
envelope to version 2 and adds `workflow` to the corresponding account:

```json
{
  "project": true,
  "invoices": [
    {"index": 0, "label": "Invoice 1", "amountSats": 1000,
     "createdAt": 1700000000000, "state": "open"}
  ]
}
```

A project is a dedicated named BIP84 account in this delivery. Its identity is
the existing wallet ID, network and account index; an invoice additionally uses
its immutable receive index. There is no second account cursor or separate invoice
database that can get out of step. Each invoice references the same index and label
in `recent`. Account cursor, label and invoice commit together before address/QR
disclosure. Both ordinary receive-address issuance and invoice issuance share the cursor.

Amounts are null for unspecified amounts or integer satoshis in
0…2100000000000000. Creation time is an integer Unix timestamp in milliseconds,
bounded to JavaScript's safe integer range. Administrative states are `open`,
`cancelled`, `expired`, `archived`; the UI exposes creation, cancellation, manual expiry and invoice archival.
These are not payment states. Cancellation never frees an address or prevents payment.
An invoice QR is a public bitcoin payment URI with an exact decimal BTC amount;
no floating-point conversion is used. Reopening its QR preserves the address.

Migration is lazy and idempotent: v1 remains readable and becomes v2 only when
workflow data is added. Storage replacement, stale-write rejection and verification
reuse the existing account transaction. Existing labels, indices and derivation
modes are preserved. Saves cannot remove invoices or change index, label, amount or
creation time. Import merges reservations monotonically and rejects conflicting
invoice contents, including conflicting administrative states, rather than silently
choosing a winner. Unknown fields and mismatched versions are rejected.

Label export emits UTF-8 BIP329 JSON Lines with `type: addr`, `ref: address` and
`label`. Web downloads a `.jsonl` file; native share sheets export the text.
The optional per-project query reconciles each invoice against confirmed and pending
received amounts, independently of its administrative state. Results remain session-local;
failed or cancelled queries leave payment status unknown.
The account JSON remains the authoritative backup of invoice structure and cursors.
BIP329 is a label interchange format, not a backup of this structure.

## Public watch account v2 (reads v1)

Separate `walletmanager-watch` envelopes contain exactly:

- `format`, `version: 2`, `network: mainnet | testnet` (testnet3).
- `receive`, `change`: checksummed public BIP84 account descriptors.
- `through`: highest declared issued indices for receive and change, respectively.
- `lookahead`: integer 1–100, default 20. A v1 import is previewed with lookahead 20; saving/exporting writes v2. Older readers reject v2 instead of silently ignoring discovery settings.
- `budget`: null or a string of integer satoshis, for a voluntary travel allocation.
- `endpoint`: empty or an explicit HTTPS Esplora base URL without credentials,
  query or fragment.
- `archived`, `archiveReason`: reversible administrative state and an explanation.

The initial UI keeps one selected public account per network. Export before
replacing that selection to retain its local budget/archive context. Public
metadata import populates a preview; saving is a separate action. Known discovery indices cannot decrease when saving or importing the same descriptor pair.
Limits are 10 KB for watch metadata, 8 MB for account metadata, 1000 accounts and 100000
receive/invoice records per account. Failed or corrupt reads block writes.

Only `wpkh([fingerprint/84'/coin'/account']xpub/branch/*)#checksum` is supported,
using xpub on mainnet and tpub on testnet3. `h` hardened notation is accepted.
Key depth and hardened account index must match the declared account. Receive and
change must use the same origin and account key and branches 0/1 respectively.
Private keys, zpub/vpub, multipath and other scripts are not accepted by this MVP.
Public child derivation is available without a mnemonic on all three platforms.
The checksum follows BIP380 and the expression follows BIP382.

## Optional chain queries and closure

Queries send individual addresses, not descriptors, to the explicitly configured
server. No provider is selected automatically. Network genesis and server-reported
tip are checked. The selected server remains a trust dependency; this is not an
SPV proof or an independently validated node connection.

The scanner visits both branches from index 0 through the declared indices and
continues until the configured lookahead of consecutive unused addresses. An activity past an earlier gap
is included when its index is covered by the declaration. Declared indices are
0…1979, with at most 2000 queried addresses per branch. Exhausting the cap, network
failure, invalid response or changing tip rejects the entire snapshot. There is
no partial zero balance. Aggregate Esplora address statistics cover full confirmed
history without transaction-list pagination. Individual transaction history and
confirmation-depth policy are not implemented.

Snapshots are session-local and include source, tip, height, time, balances and
observed receive/change activity. Changing settings clears displayed balances, confirmation and backup attestations. Importing metadata, leaving
the screen or cancelling a query invalidates/cancels the relevant work. Imported
archive state never becomes current chain evidence. No background monitoring or
future-payment alert is promised. Re-synchronizing an archived account highlights
observed activity, including deposits received after archiving.

Checked closure requires a snapshot younger than 60 seconds with zero confirmed
and unconfirmed balances, no mempool activity, explicit review of outstanding
invoices/expected payments, successful metadata export and confirmation that the
metadata and separate recovery card were saved. The review is a user attestation across issuing apps,
not an automatic discovery of all external invoices. The UI says **checked declared
range**: activity beyond the declaration and future deposits cannot be ruled out.
Archiving without verification requires a reason. Archiving does not revoke keys;
remaining funds are transferred using the external spending wallet.

Funding is shown in two distinct fields: the planned allocation (`budget`) and
server-observed receive-side historical receipts with source/height/time. Receipts
can include self-transfers; they are not net external funding or current balance.
An explicit funding-observation export records those values and its limitations;
it cannot be imported as current chain evidence or as approval for closure.

Account/fatura metadata import first validates and previews incoming account and
invoice counts, then requires explicit confirmation before monotonic merge. Cancel
does not write data. Recovery rehearsals require the actual destination and version
and can export a public, session-local comparison record without words or keys.

The travel template reuses guided BIP85 creation and rehearsal. The parent stays
in its offline source environment; only the child goes to the travel phone.
No device is certified as having never held the parent, and clearing a session
does not prove removal of prior copies. The budget is an annotation, not a spending
restriction. Existing recovery cards and passphrase requirements remain in effect.
