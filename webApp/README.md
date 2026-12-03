# Web WalletManager

The default import uses standard BIP39 PBKDF2 and an optional original passphrase.
Open **Bitcoin accounts** to create/restore a BIP84 account, issue labeled public
receiving addresses, export a recovery card and compare a reference address.
Account metadata persists in localStorage. Export it before clearing browser data;
words, seeds and passphrases remain session-only. Web Locks serialize issuance
across tabs. See [portable metadata](../docs/ACCOUNT_METADATA.md).

Legacy entropy recovery is an explicit advanced import
option and produces a different wallet. Existing derivation, batch, SeedQR and
BIP85 utilities remain in Advanced. This offline app does not query balances,
discover used accounts, sign or broadcast transactions.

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
