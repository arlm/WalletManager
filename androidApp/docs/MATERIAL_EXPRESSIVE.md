# Android Material 3 Expressive

## Implemented gaps

- Material 3 1.5.0 with `MaterialExpressiveTheme` supplies Expressive typography and shape defaults, plus `MotionScheme.expressive()` for shared motion. Dynamic Android 12+ colors and the existing light/dark fallback palettes remain supported.
- Expandable cards use theme shapes, spatial motion, a minimum 64 dp header, saved expansion state, and accessible expansion actions. Only the header toggles the card so key selection and QR actions remain independent.
- Modal navigation provides a scrim, Back dismissal, scrollable destinations, current-route selection, and single-top navigation with state restoration.
- Mnemonic fields fill available width, the form supports IME insets, actions wrap at larger text sizes, Import uses Expressive button shapes, and Reset uses secondary emphasis.
- Word chips flow with available width and expose one full-size removal action. Disabled chips cannot remove words.
- Suggestions use scrollable lazy content, theme surface colors, typography, shapes, and spatial motion.
- Key text uses monospaced typography. QR dialogs fit narrow displays and provide a Close action; QR contrast remains black on white for scanning.
- System bar icons follow the selected light/dark theme.

## Build compatibility

Version catalog: Kotlin/Compose compiler 2.4.21, AGP 9.5.3, Compose UI/Foundation 1.13.0, Material 3 1.5.0. Gradle wrapper 9.9.3, JDK 17, compile SDK 37.1; target SDK 37 and minimum SDK 24. AGP uses built-in Kotlin, with the Kotlin Gradle plugin version pinned in the root buildscript. Unused KSP and Safe Args plugins were removed.

Debug builds use `.debug` to allow testing alongside an installed release without replacing wallet data.

Sources: https://developer.android.com/jetpack/androidx/releases/compose-material3 and https://developer.android.com/build/releases/agp-9-5-0-release-notes

## Scope and parity

This change concerns Android presentation. Wallet derivation and validation are unchanged. iOS now has a runnable SwiftUI app; see `iosApp/README.md` for current parity. Web Material 3 implementation remains separate. Several wallet destinations and BIP32 account generation still have pre-existing placeholder implementations; an Expressive UI does not make those features functional.

## Verification

Run with JDK 17 and `ANDROID_HOME` pointing at an installed Android SDK:

```
./gradlew :app:assembleDebug :app:testDebugUnitTest :app:lintDebug
./gradlew :app:connectedDebugAndroidTest
```

Instrumentation covers drawer navigation, card expansion in dark mode at 200% font scale, and disabled chip behavior, using the Compose v2 test rule.

Galaxy S22 (SM-S901B), Android 16: all four instrumentation tests passed (three UI regressions plus application context). The dark card test uses 200% font scale locally within the test. No emulator or iOS tests were run. Debug APK installed alongside the release and the mnemonic form was visually inspected with the keyboard open. Screenshot: [S22 mnemonic form](material-expressive-s22.png).

Final verification on 2026-12-01: `assembleDebug`, `testDebugUnitTest` (one existing JVM smoke test), `lintDebug`, and `connectedDebugAndroidTest` all passed with the updated dependency catalog. Lint reports **No issues found** (zero errors and zero warnings). All four instrumentation tests passed on the physical Galaxy S22 running Android 16. The final debug APK was installed successfully alongside the existing release. Target SDK 37 behavior on an Android 17 device has not been exercised. The local SDK still reports incomplete NDK metadata; APK packaging succeeds with the affected native library left unstripped.

QR mnemonic import is now implemented on both native platforms; see [QR import](../../docs/QR_IMPORT.md).
