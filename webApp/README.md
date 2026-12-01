# WalletManager web

A local browser wallet toolkit with Material Design 3. Requires Node.js 20.19+ or 22.12+.

```sh
cd webApp
npm ci
npm run dev
```

Open the printed local URL. `npm run build` produces `dist/` for static HTTP(S) hosting, including subdirectories. All runtime libraries, Roboto fonts and icons are bundled locally. No runtime APIs, analytics, cloud uploads or wallet persistence are used.

## Implemented workflows

| Tool | Features |
| --- | --- |
| Mnemonic import | English, Portuguese and Spanish; suggestions, repeated words, remove/reset/paste, BIP39 count/checksum validation |
| QR import | Camera, local image or pasted data; plain mnemonic, numeric Standard SeedQR and binary CompactSeedQR; review before import |
| SeedQR | Standard and Compact creation for English 12/24-word mnemonics |
| HD wallet | Mainnet/testnet root keys, QR dialogs and non-hardened account batches at `m/account/change/address` |
| Accounts · BIP44 | Hardened account paths, P2PKH addresses, account xpub/xprv or tpub/tprv, compressed public keys and WIF |
| Nested SegWit · BIP49 | P2SH-P2WPKH, ypub/yprv or upub/uprv |
| Native SegWit · BIP84 | Bech32 P2WPKH, zpub/zprv or vpub/vprv |
| SegWit keys · BIP141 | Custom derivation path, native/nested outputs, witness output/redeemScript, nested scriptPubKey/scriptSig, public key and WIF |
| Child mnemonic · BIP85 | All three languages, 12/15/18/21/24 words, hardened deterministic child index |

Batches are limited to 100 items; indices are validated against BIP32 bounds. Receiving and internal/change chains are supported. These tools derive addresses locally; they do not query balances, scan chain history, sign transactions or broadcast payments.

## Material Design 3

Material Web 2.5 supplies real filled/outlined/text buttons, outlined text fields, switches, ripple and focus states. The shell uses M3 color roles, tonal navigation selection, Roboto type, outlined cards, 48px interaction targets and dialog styling. A modal drawer replaces permanent navigation below 1000px, with Escape, focus trapping and focus restoration. Light/dark system themes and reduced-motion preferences are respected. Native language selectors and the mnemonic word combobox retain browser accessibility and autocomplete.

Reference: [Material Web](https://github.com/material-components/material-web) and [Material 3](https://m3.material.io/).

## Seed derivation

**Android compatible** remains the default. Android passes mnemonic entropy directly into BIP32; this mode deliberately preserves its key derivation. It differs from typical BIP39 wallets. The web app supports all valid word counts; The legacy Android/iOS HD root screens reject entropy shorter than 32 bytes; the new five-standard native tools accept all valid lengths.

**Standard BIP39** is an explicit choice at import and applies PBKDF2-HMAC-SHA512, with an optional case-sensitive BIP39 passphrase. Choose the same mode and passphrase as the original wallet. Changing modes produces different keys. Clearing the wallet is required to change this choice. SeedQR includes the mnemonic only, not its passphrase or derivation mode.

References: [BIP39](https://github.com/bitcoin/bips/blob/master/bip-0039.mediawiki), [BIP49](https://github.com/bitcoin/bips/blob/master/bip-0049.mediawiki), [BIP84](https://github.com/bitcoin/bips/blob/master/bip-0084.mediawiki), [BIP85](https://github.com/bitcoin/bips/blob/master/bip-0085.mediawiki), [SeedQR](https://github.com/SeedSigner/seedsigner/blob/dev/docs/seed_qr/README.md).

## Session and camera lifecycle

Wallet data stays in JavaScript memory and clears on explicit Clear wallet, reload or page exit. Clear zeroes entropy/seed buffers and removes generated UI and QR data. Temporary HD private material is wiped after derivation. JavaScript strings cannot be reliably zeroed, so this is not a guarantee of secure memory erasure. Never commit or screenshot real wallet secrets.

Camera use begins only after pressing Start camera. HTTPS or localhost and camera permission are required. Tracks stop on successful scan, error, Stop camera, navigation or page exit, including when a permission request resolves after navigation. Uploaded images are decoded locally and their object URLs revoked. Camera/image results are validated and sent to mnemonic review; an imported wallet cannot be overwritten by scanning.

## Verification

```sh
npm test
npm run build
npx playwright install chromium
npm run test:ui
# Or use an installed Google Chrome:
PLAYWRIGHT_CHANNEL=chrome npm run test:ui
# Exercise the built production bundle after npm run build:
WEBAPP_TEST_PREVIEW=1 PLAYWRIGHT_CHANNEL=chrome npm run test:ui
```

Unit tests cover Android dictionary ordering, official BIP32/BIP39/BIP49/BIP84/BIP85 vectors, SeedSigner payloads, network serialization, Unicode, invalid input, batch bounds and clearing. Browser tests run on desktop and narrow mobile viewports: Material controls, import, all derived account types, change addresses, batches, child mnemonics, QR rendering, image scanning, camera denial and simulated video streams, navigation, clearing, dark mode and keyboard drawer behavior. Simulated camera tests do not establish physical-device camera performance. Empty-wallet screenshots are in `screenshots/`.

Cross-platform derivation fixtures and scope are documented in [derivation tools](../docs/DERIVATION.md). Browser camera coverage uses simulated video streams.

Standard and Compact SeedQR creation are also available on Android and iOS. See [cross-platform SeedQR creation](../docs/SEEDQR.md) for payload details, supported mnemonics and native scanning behavior.
