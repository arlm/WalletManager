# SeedQR creation

Android, iOS and web provide SeedQR Creation after importing a valid mnemonic. Choose the format and select Show SeedQR. Close the dialog/sheet to hide it. All processing stays on the device; no export file or photo is saved.

| Format | QR payload |
| --- | --- |
| Standard SeedQR | Each English BIP39 word's zero-based index as four decimal digits, concatenated without spaces; 48 digits for 12 words or 96 for 24 |
| CompactSeedQR | Exactly 16 or 32 raw entropy bytes in QR BYTE mode; no hexadecimal, Base64, UTF-8 conversion, checksum bits or text prefix |

Creation accepts English mnemonics with 12 or 24 words, matching the existing web implementation. It rejects 15/18/21-word mnemonics and other languages with an explanatory error. A BIP39 passphrase is never included. Creation uses mnemonic entropy, independent of wallet derivation mode, paths and network.

A SeedQR is recovery material: anyone who scans it can recover the mnemonic. The QR does not include a separately chosen BIP39 passphrase. The UI warns before displaying it; no secret is logged or persisted. Managed memory cannot guarantee erasure of every copy.

Native QR presentation uses black square modules on white with a minimum four-module quiet zone. Android aligns modules to whole display pixels to avoid rasterization seams. Android uses ZXing numeric encoding for Standard and a small adapter in ZXing's encoder package to force BYTE mode for Compact, including digit-only binary entropy. The adapter uses the pinned ZXing internals, error correction L and version 1/2 for 16/32 bytes. Keep its regression tests when upgrading ZXing. iOS creates an explicit BYTE-mode Core Image descriptor to prevent digit-only entropy being optimized to numeric mode; web passes an explicit byte segment to qrcode.

Native camera and photo scanners now support CompactSeedQR as well as Standard SeedQR and mnemonic text. See [native scanning](QR_IMPORT.md) for the full-screen viewfinders, binary decoding and current verification.

Reference: [SeedSigner SeedQR specification](https://github.com/SeedSigner/seedsigner/blob/dev/docs/seed_qr/README.md).

## Verification

- Android unit tests check 12/24-word numeric vectors, rejection of unsupported inputs, QR decoding, and binary round trips with zero, high and digit-only byte patterns.
- Swift core tests check the same public numeric vectors, entropy payloads and rejected lengths/languages.
- Native UI tests open and dismiss both formats and decode rendered QR pixels; Android also checks missing-wallet and unsupported-length states.
- Web's existing unit and desktop/mobile UI tests cover both reference formats.

Verification for this update on 2026-12-01: Android debug build, lint and all 11 JVM tests passed. Three UI tests passed on the physical Galaxy S22 (Android 16), including decoding Standard and Compact codes from the actual device display. All 17 Swift core tests passed; the iOS app built and the SeedQR UI test decoded both formats from iPhone 18 Pro Simulator screenshots (iOS 27.0). Both desktop/mobile Chrome SeedQR creation flows passed. No physical iPhone test or optical camera-to-screen scan was run for this update.
