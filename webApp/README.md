# Web WalletManager

The default import uses standard BIP39 PBKDF2 and an optional original passphrase.
Open **Bitcoin accounts** to create/restore a BIP84 account, issue labeled public
receiving addresses, export a recovery card and compare a reference address.
Account metadata persists in localStorage. Export it before clearing browser data;
words, seeds and passphrases remain session-only. Web Locks serialize issuance
across tabs. See [portable metadata](../docs/ACCOUNT_METADATA.md).

Legacy entropy recovery is an explicit advanced import
option and produces a different wallet. Existing derivation, batch, SeedQR and
BIP85 utilities remain in Advanced. Derivation stays offline. Optional Watch-only / Travel queries a user-selected
HTTPS Esplora server for a declared public account range. It does not sign or
broadcast transactions or automatically discover all accounts.

## Commands

```sh
npm ci
npm test
npm run build
npx playwright install chromium
npm run test:ui
```

If using an installed Chrome: `PLAYWRIGHT_CHANNEL=chrome npm run test:ui`.
Use `WEBAPP_TEST_PREVIEW=1` to exercise the production build. Playwright covers
mobile/desktop, light/dark, keyboard navigation, public QR, account persistence,
metadata restore and concurrent-tab issuance. Camera fixtures simulate streams or
import images; they do not prove physical camera operation.

### Guided derived wallets

Open **Derived wallets** for the BIP85 guided workflow: review recovery, reserve an
index, reveal only the child phrase, export a recovery card and compare three BIP84
receive addresses in another app. The parent stays open in WalletManager. Reopen
that same parent later and choose **Recreate** on the saved reservation.

English/12 words/mainnet/no child passphrase is the BlueWallet 8.0.4 qualified
profile. Testnet or an independent child passphrase uses a generic BIP39 profile.
All other existing BIP85 formats remain in Advanced manual derivation; it does not
reserve indices. Export derived metadata before moving devices or clearing browser
storage. A card documents the context and does not replace recovery backups.

See [the milestone contract](../docs/BIP85_GUIDED_PLAN.md) and
[verification evidence](../docs/BIP85_GUIDED_VERIFICATION.md).

## Projects and public monitoring

The project invoice, watch-only and travel flows match Android and iOS. Project
invoices migrate account exports to v2 without replacing v1 imports. Watch-only
metadata is a separate public format and works without a mnemonic session. The
initial selection is one public account per network; export before replacing it.
See [contracts and discovery limits](../docs/PROJECTS_WATCH_METADATA.md) and
[verification](../docs/PROJECTS_WATCH_VERIFICATION.md).
