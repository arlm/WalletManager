# Repository Guidelines

## Token Efficiency & Model Usage

- **Response Style:** Be concise. Output unified diffs or targeted edits; never rewrite whole files unless creating a new one. Skip conversational preambles and trailing summaries.
- **Scope Isolation:** Only read or modify files in the target platform (`androidApp/`, `iosApp/`, or `webApp/`) unless cross-platform parity is explicitly requested.
- **Ignore Paths (Do Not Scan or Read):** Never read or grep `**/wordlists/**`, `**/node_modules/**`, `**/.gradle/**`, `**/build/**`, `**/DerivedData/**`, `**/playwright-report/**`, `**/test-results/**`, `local.properties`, or lockfiles unless explicitly tagged with `@`.

### Recommended Model Routing (Switch via `/model` or Subagents)
- **GPT-6.2 Astra (`high`):** BIP32/BIP39 derivation logic, cryptographic edge cases, cross-platform parity audits, and security reviews.
- **GPT-6.2 Sol (`medium` — default):** Standard feature development, Compose/SwiftUI/Web UI implementation, and writing unit or Playwright tests.
- **GPT-6 Luna (`low`):** Porting finalized logic across platforms, UI boilerplate, resource/CSS token updates, and subagent test runners.

### Quiet Verification Overrides (Prefer Over Full Builds)
- **Android (`androidApp/`):** Run targeted tests with `./gradlew :app:testDebugUnitTest --tests "<ClassName>" --quiet`. Avoid `assembleDebug` or `lintDebug` unless verifying a final release or build config change.
- **iOS (`iosApp/`):** Run targeted `xcodebuild test` commands with `-quiet` (or pipe through `xcbeautify --quieter` if installed).
- **Web (`webApp/`):** Run `npx vitest run <file>` for unit tests and `npx playwright test <spec> --reporter=line` for browser checks.

## Native Platform Requirements

Develop WalletManager as paired native Android and iOS apps, keeping wallet features, validation rules, and derivation results consistent across platforms. Implement each feature on both platforms; document any temporary parity gaps explicitly.

- **Android:** use AndroidX, Jetpack Compose, and Material Design 3 Expressive with the latest stable Kotlin. Verify compatibility among Kotlin, the Compose compiler, Android Gradle Plugin, Gradle, and JDK before upgrading; manage versions through `androidApp/gradle/libs.versions.toml`. Use native Android navigation, accessibility, and interaction patterns.
- **iOS:** implement the app in `iosApp/` using SwiftUI and Apple's Liquid Glass design. Follow native navigation, typography, accessibility, and interaction conventions. Use availability checks and appropriate native fallbacks for supported OS versions without Liquid Glass.
- Keep platform presentation native while testing both implementations against the same public wallet test vectors. Verify features with unit tests and automated UI tests on each platform, and distinguish actual device results from simulator or emulator checks.

## WebApp Design Requirements

Use Material Design 3 for `webApp/`, including its color roles, typography, shapes, elevation, and component states. Define reusable design tokens in `src/style.css` and apply them consistently across screens. Support responsive layouts, light and dark themes, keyboard navigation, visible focus, and accessible contrast. Verify UI changes with Playwright at mobile and desktop widths.

## Project Structure & Module Organization

WalletManager is currently a Kotlin Android app using Jetpack Compose. Open `androidApp/` in Android Studio; it contains the Gradle project and single `app` module.

- `androidApp/app/src/main/java/br/com/alexandremarcondes/walletmanager/`: application code. Keep Bitcoin derivation in `bitcoin/`, state in `data/`, mnemonic dictionaries in `wordlists/`, and UI in `ui/screens/`, `ui/components/`, `ui/navigation/`, and `ui/theme/`.
- `androidApp/app/src/main/res/`: Android resources and launcher assets.
- `androidApp/app/src/test/` and `src/androidTest/`: local and device tests.
- `androidApp/gradle/libs.versions.toml`: dependency and plugin versions.
- `iosApp/`: SwiftUI app in `WalletManager/`, Xcode project in `WalletManager.xcodeproj/`, shared wallet logic and unit tests in `WalletCore/`, and UI tests in `WalletManagerUITests/`. See `iosApp/README.md` for build and test commands.
- `webApp/`: Vite browser app. Keep wallet logic in `src/wallet.js`, Material 3 UI in `src/main.js` and `src/style.css`, QR scanning in `src/scanner.js`, unit tests in `tests/`, and Playwright flows in `tests/browser/`. See `webApp/README.md` for feature parity and derivation compatibility.
- Web commands from `webApp/`: `npm ci`, `npm run dev`, `npm test`, `npm run build`, and `npm run test:ui` (after `npx playwright install chromium`).

## Build, Test, and Development Commands

Use JDK 17 and Android SDK 35. Configure the SDK through Android Studio or an untracked `androidApp/local.properties`. Run these commands from `androidApp/`:

- `./gradlew :app:assembleDebug`: build the debug APK.
- `./gradlew :app:installDebug`: install on a connected device or emulator; launch from its app launcher.
- `./gradlew :app:testDebugUnitTest`: run local JUnit tests.
- `./gradlew :app:connectedDebugAndroidTest`: run instrumentation tests on a device or emulator running API 24 or later.
- `./gradlew :app:lintDebug`: run Android Lint.

## Coding Style & Naming Conventions

Follow the configured official Kotlin style: four-space indentation, `UpperCamelCase` classes and composable functions, and `lowerCamelCase` properties and ordinary functions. Match filenames to their primary declaration; use names such as `BIP32Screen.kt` for screens. Use lowercase underscore-separated Android resource names. Format with Android Studio; no dedicated formatter or Kotlin lint plugin is configured. Add dependencies through the version catalog.

## Testing Guidelines

JUnit 4 supports local tests; AndroidJUnit4, Espresso, and Compose UI testing dependencies support instrumentation tests. Existing tests are scaffolding, and no coverage threshold is configured. Name test classes `*Test` and use descriptive behavior names. Add regression tests for changed logic, especially mnemonic validation and BIP32/BIP39 derivation, using public test vectors.

## Commit & Pull Request Guidelines

Work on feature branches, never directly on the default branch. Use descriptive names such as `codex/add-wallet-validation`. Split commits by semantic purpose; keep features, fixes, refactoring, and unrelated cleanup separate. Each commit should be coherent and buildable.

Use Conventional Commits: `<type>(<scope>): <description>`, such as `feat(wallet): validate mnemonic input` or `fix(qr): handle empty payloads`. Use `!` and a `BREAKING CHANGE:` footer for breaking changes. PRs should explain changes, link issues, report verification results, and include screenshots for UI changes.

## Versioning

Use Semantic Versioning (`MAJOR.MINOR.PATCH`): increment major for breaking changes, minor for backward-compatible features, and patch for backward-compatible fixes. For releases, update `versionName` in `androidApp/app/build.gradle.kts` and increment Android's integer `versionCode`. Tag releases as `vX.Y.Z`; group the version changes in a dedicated commit such as `chore(release): 1.1.0`.

## Security & Configuration

Never commit real mnemonics, seeds, private keys, signing credentials, or local SDK paths. Use public test vectors in tests and screenshots, and avoid logging wallet secrets.
