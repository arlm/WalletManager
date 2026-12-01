# SwiftUI and Liquid Glass review

## Scope and design

WalletManager is a recovery-word and root-key inspection utility. Its UI should make the order of recovery words clear, keep private material behind disclosure, and keep the next action reachable. This update addresses presentation and interaction gaps; the tools that are placeholders in Android retain their unavailable state.

The previous app was already SwiftUI. The gaps were a single compact navigation layout, import below a potentially long word list, minimal empty states, immediate clearing, no explicit glass action styles, and all state, navigation and rendering in one file.

## Changes

| Gap | Implementation |
| --- | --- |
| Adaptive navigation | `NavigationSplitView` with grouped destinations and a detail `NavigationStack`; collapses on compact widths and supplies a sidebar on larger widths |
| Primary action visibility | Import stays in the system toolbar, followed by View Keys after a successful import |
| Liquid Glass | Standard navigation and sheet chrome; `.glassProminent` and `.glass` button styles on iOS 26+; no custom blur or glass behind recovery words or keys |
| Accessibility | Semantic system colors, Dynamic Type text styles, labeled symbols, word-removal hit areas of at least 44×44 points, and bordered action fallbacks for Reduce Transparency or Increase Contrast |
| Recovery | Confirmation before reset or clearing an imported wallet; explicit empty state with an action to enter words |
| Private material | Recovery words collapse after import; private and public extended key QR sheets explain their different implications |
| State organization | Observable session store caches the selected dictionary and root keys; screen files own their presentation state |
| Earlier OS support | iOS 17 remains the minimum; availability checks select bordered actions before iOS 26 |

## Visual system

Use semantic `primary`, `secondary`, `systemBackground`, grouped form surfaces, and the system accent. These intentionally follow OS appearance, contrast, and glass preferences instead of freezing a palette. SF title2 bold gives the wallet status its hierarchy; body text carries words and explanations; monospaced body text carries serialized keys. No custom animation, display font, tint across every control, or decorative glass card is added.

Compact: navigation list → selected tool → QR sheet. Regular: navigation sidebar | selected tool → QR sheet. The wallet-ready status and numbered recovery words carry the product identity; navigation remains standard. This keeps 24-word entry practical without imposing a fixed screen width.

## Review evidence

The Apple design skill references used for this review:

- `hig/liquid-glass.md`, “The two layers”: glass is for the functional layer; word lists, QR images, and keys remain content.
- `hig/liquid-glass.md`, “Review checklist”: restrained primary actions and accessibility states.
- `hig/accessibility.md`, “Vision”: “Support larger text sizes” and “Prefer system-defined colors.”
- `hig/accessibility.md`, “Mobility”: recommended mobile controls are 44×44 points.
- `hig/layout.md`, “Visual hierarchy”: progressive disclosure and grouping.
- `hig/split-views.md`: adaptive navigation and detail organization.
- `hig/buttons.md` and `hig/toolbars.md`: primary actions in standard system controls.
- `hig/materials.md`, `hig/color.md`, `hig/typography.md`, and `hig/designing-for-ios.md`: standard surfaces, semantic color, scalable type, and platform navigation.

Official implementation references: [Adopting Liquid Glass](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass), [glassProminent](https://developer.apple.com/documentation/swiftui/primitivebuttonstyle/glassprominent), and [glass](https://developer.apple.com/documentation/swiftui/primitivebuttonstyle/glass).

Recovery words and keys use standard content surfaces. No custom motion is added: system navigation handles transitions and system accessibility preferences. System colors have dynamic variants; no claim of fixed contrast ratios is made from source code alone.

## Verification on 2026-12-01

- Simulator build: passed with Xcode 27.1 targeting iOS 17 and later.
- Signed iPhone build: passed. Installed and launched on the paired iPhone 13 mini running iOS 27.2.1.
- UI test target: compiled and signed. The new tests cover toolbar import, network switching, QR dismissal, invalid input, reset confirmation, dark appearance and the largest Dynamic Type size.
- Automated UI execution: **not completed**. The existing Simulator test runner stalled; a fresh isolated Simulator remained in OS startup. The physical-device runner reported `Timed out while enabling automation mode` before starting tests. A concurrent retry also encountered the occupied build database and was stopped. No new UI test pass or accessibility audit pass is claimed.
- The eight passing core tests and previous public-vector screenshot documented in the initial parity implementation are baseline evidence, not a fresh verification of this presentation update. WalletCore cryptography is unchanged.
- Visual QA of the running updated screens, iPad layout, Reduce Transparency and Increase Contrast remains pending because automation did not initialize.
