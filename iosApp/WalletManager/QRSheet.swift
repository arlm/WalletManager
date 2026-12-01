import SwiftUI
import CoreImage.CIFilterBuiltins

struct QRPayload: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let privateKey: Bool
}

struct QRSheet: View {
    let payload: QRPayload
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Label(payload.privateKey ? "Secret — Keep Private" : payload.title, systemImage: payload.privateKey ? "lock.shield" : "key")
                        .font(.headline)
                    Text(payload.privateKey ? "Anyone with this secret can control the corresponding wallet. Only scan it with a device you trust." : "Scan this code to transfer the displayed value. Public keys and addresses can reveal wallet activity.")
                        .foregroundStyle(.secondary)
                    if let image = qrImage {
                        Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                            .padding(24).background(.white, in: RoundedRectangle(cornerRadius: 16))
                            .accessibilityLabel("\(payload.title) QR code")
                    } else {
                        Label("Unable to generate QR code.", systemImage: "exclamationmark.triangle")
                    }
                    Text(payload.value).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                }
                .frame(maxWidth: 560)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(payload.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }.walletAction(prominent: true)
                }
            }
        }
        .presentationDragIndicator(.visible)
        .privacySensitive()
    }
    private var qrImage: UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.value.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
