import SwiftUI

/// Glass belongs to the floating action layer; recovery words and keys stay on opaque surfaces.
struct WalletActionStyle: ViewModifier {
    var prominent = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduceTransparency, contrast != .increased {
            if prominent { content.buttonStyle(.glassProminent) }
            else { content.buttonStyle(.glass) }
        } else {
            if prominent { content.buttonStyle(.borderedProminent) }
            else { content.buttonStyle(.bordered) }
        }
    }
}

extension View {
    func walletAction(prominent: Bool = false) -> some View {
        modifier(WalletActionStyle(prominent: prominent))
    }
}

struct WalletStatus: View {
    let imported: Bool
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(imported ? "Wallet Ready" : "Your Keys, Your Control", systemImage: imported ? "checkmark.shield.fill" : "key.horizontal.fill")
                .font(.title2.bold())
            Text(imported ? "\(count) recovery words · In memory only" : "Import recovery words to inspect your wallet’s root keys.")
                .foregroundStyle(.secondary)
            Label("Stored only for this session", systemImage: "lock.shield")
                .font(.subheadline)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
