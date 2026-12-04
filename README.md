# WalletManager

Native Android, SwiftUI iOS and Material 3 web Bitcoin key and receive-address utility. It derives addresses offline. Optional public watch-only accounts query an explicitly configured Esplora server; the app does not sign transactions or send payments.

## Accounts and receiving

1. Open a wallet using its BIP39 words and, if applicable, the original BIP39 passphrase. Repeated words are valid.
2. On **Bitcoin accounts**, select the correct network. Use **New account** for an unused slot or **Restore existing account** if the words have already been used with BIP84. The app cannot detect accounts already used elsewhere.
3. Pick **New receive address**. Add an optional local label, e.g. “Invoice 12”. The app shows a public address and QR. It keeps issued address labels and persists the next index before displaying a new address.
4. Save the **Recovery card** somewhere private. It records the network, path, next receive index, fingerprint and a reference address, not the recovery words or passphrase. Update it after issuing more addresses. **Check recovery** compares an independently derived reference address, not access to funds or the validity of a complete backup.

Account metadata is local, separated by wallet and network, and excluded from Android backup and transfer. Export/restore the versioned metadata file to preserve labels and indices across installations; restoration never lowers an existing index. On another installation, restore the original account index and use the highest previously issued address index plus one to avoid reissuing a receive address. Other wallets may fail to discover accounts or funds past unused indices; be prepared to specify the path and adjust scanning in the compatible target wallet. Verify addresses independently before funding.

### Previous versions

Early WalletManager builds used the raw 32 bytes of entropy from 24-word phrases as the BIP32 seed. That is not how BIP39 works. **Advanced → Derivation and legacy recovery** can explicitly reveal the old root for recovery. Never deposit new funds into that old format or disclose a private root. New accounts always use standard BIP39/BIP32/BIP84. Guided BIP85 derived wallets include recovery cards and reference rehearsal. Advanced manual derivation remains available.

## Tests

From `androidApp`, run `./gradlew :app:testDebugUnitTest :app:assembleDebug` with the SDK configured by the current build (37.1 after integration). With a connected device or emulator, run `./gradlew :app:connectedDebugAndroidTest` to exercise the screen flow. The tests use public test vectors only; do not send funds to any test address.

See [verification results](docs/ACCOUNT_WORKFLOWS_VERIFICATION.md), [milestone plan](docs/ACCOUNT_WORKFLOWS_PLAN.md), [portable metadata and recovery](docs/ACCOUNT_METADATA.md), [iOS commands](iosApp/README.md) and [web commands](webApp/README.md).

## Projects and travel

Use a named BIP84 account such as **Freelas** as a project. **New invoice** reserves
one public address and an optional exact satoshi amount together. Cancelled invoices
retain their addresses. Export account metadata to preserve invoices and cursors;
**Export labels (BIP329)** transfers address labels separately.

**Public account descriptors** exports receive and change descriptors. Open
**Watch-only / Travel** without importing a mnemonic (inside Bitcoin accounts on
native platforms, or directly from web navigation), review both descriptors and
network, declare the highest issued indices, and optionally configure an HTTPS
Esplora endpoint. Sharing descriptors exposes account history; queries expose
addresses to that server. No service is contacted until synchronization is requested.

For travel, create and rehearse a derived wallet in the offline parent environment,
import only the child into the travel phone, and fund the intended budget. The
budget is not a spending restriction. Checked closure requires a fresh zero-balance
scan of the declared receive/change range, no mempool activity and explicit review
of outstanding invoices. Archiving remains reversible and does not revoke keys or
prevent future deposits. Transfer remaining funds in the external spending wallet.

See the [implementation contract](docs/PROJECTS_WATCH_METADATA.md) and
[verification and limits](docs/PROJECTS_WATCH_VERIFICATION.md).
