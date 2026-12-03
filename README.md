# WalletManager

Native Android, SwiftUI iOS and Material 3 web Bitcoin key and receive-address utility. It derives addresses offline and does not check balances, discover prior activity, sign transactions, or send payments.

## Accounts and receiving

1. Open a wallet using its BIP39 words and, if applicable, the original BIP39 passphrase. Repeated words are valid.
2. On **Bitcoin accounts**, select the correct network. Use **New account** for an unused slot or **Restore existing account** if the words have already been used with BIP84. The app cannot detect accounts already used elsewhere.
3. Pick **New receive address**. Add an optional local label, e.g. “Invoice 12”. The app shows a public address and QR. It keeps issued address labels and persists the next index before displaying a new address.
4. Save the **Recovery card** somewhere private. It records the network, path, next receive index, fingerprint and a reference address, not the recovery words or passphrase. Update it after issuing more addresses. **Check recovery** compares an independently derived reference address, not access to funds or the validity of a complete backup.

Account metadata is local, separated by wallet and network, and excluded from Android backup and transfer. Export/restore the versioned metadata file to preserve labels and indices across installations; restoration never lowers an existing index. On another installation, restore the original account index and use the highest previously issued address index plus one to avoid reissuing a receive address. Other wallets may fail to discover accounts or funds past unused indices; be prepared to specify the path and adjust scanning in the compatible target wallet. Verify addresses independently before funding.

### Previous versions

Early WalletManager builds used the raw 32 bytes of entropy from 24-word phrases as the BIP32 seed. That is not how BIP39 works. **Advanced → Derivation and legacy recovery** can explicitly reveal the old root for recovery. Never deposit new funds into that old format or disclose a private root. New accounts always use standard BIP39/BIP32/BIP84. Existing BIP85 derivation tools remain in Advanced; a guided derived-wallet workflow is deferred.

## Tests

From `androidApp`, run `./gradlew :app:testDebugUnitTest :app:assembleDebug` with the SDK configured by the current build (37.1 after integration). With a connected device or emulator, run `./gradlew :app:connectedDebugAndroidTest` to exercise the screen flow. The tests use public test vectors only; do not send funds to any test address.

See [verification results](docs/ACCOUNT_WORKFLOWS_VERIFICATION.md), [milestone plan](docs/ACCOUNT_WORKFLOWS_PLAN.md), [portable metadata and recovery](docs/ACCOUNT_METADATA.md), [iOS commands](iosApp/README.md) and [web commands](webApp/README.md).
