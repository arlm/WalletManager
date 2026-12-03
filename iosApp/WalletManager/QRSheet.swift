import SwiftUI
import CoreImage.CIFilterBuiltins
import WalletCore

struct QRPayload: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let privateKey: Bool
    var bytes: Data? = nil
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
                    Button("Done", systemImage: "checkmark") { dismiss() }.walletAction(prominent: true).accessibilityIdentifier("closeQR")
                }
            }
        }
        .presentationDragIndicator(.visible)
        .privacySensitive()
    }
    private var qrImage: UIImage? {
        let output: CIImage
        if let bytes = payload.bytes {
            guard let codewords = try? SeedQR.compactCodewords(bytes),
                  let descriptor = CIQRCodeDescriptor(payload: codewords, symbolVersion: bytes.count == 16 ? 1 : 2,
                                                      maskPattern: 0, errorCorrectionLevel: .levelL) else { return nil }
            let filter = CIFilter.barcodeGenerator()
            filter.barcodeDescriptor = descriptor
            guard let image = filter.outputImage else { return nil }
            output = image
        } else {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(payload.value.utf8)
            filter.correctionLevel = "M"
            guard let image = filter.outputImage else { return nil }
            output = image
        }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}


struct SeedQRCreationView: View {
    let store: WalletStore
    @State private var compact = false
    @State private var qr: QRPayload?
    @State private var error = ""
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            if store.mnemonic == nil {
                Section { Text("Import a valid mnemonic first.") }
            } else {
                Section("Recovery Backup") {
                    Text("A SeedQR contains your recovery secret. Anyone who scans it can recover the mnemonic.")
                    Text("English 12- or 24-word mnemonics. The BIP39 passphrase is never included.")
                }
                Section("SeedQR Format") {
                    Picker("SeedQR format", selection: $compact) {
                        Text("Standard SeedQR · numeric indices").tag(false)
                        Text("CompactSeedQR · raw entropy bytes").tag(true)
                    }
                    Button("Show SeedQR", systemImage: "qrcode", action: create).walletAction(prominent: true)
                    if !error.isEmpty { Text(error).foregroundStyle(.red).accessibilityIdentifier("seedQRError") }
                }
            }
        }
        .navigationTitle("SeedQR Creation")
        .sheet(item: $qr) { QRSheet(payload: $0) }
        .onChange(of: compact) { _, _ in qr = nil; error = "" }
        .onChange(of: store.mnemonic == nil) { _, _ in qr = nil; error = "" }
        .onChange(of: scenePhase) { _, phase in if phase != .active { qr = nil } }
        .privacySensitive()
    }
    private func create() {
        error = ""
        do {
            guard let mnemonic = store.mnemonic else { return }
            if compact {
                qr = QRPayload(title: "CompactSeedQR", value: "Raw entropy bytes · \(mnemonic.words.count) recovery words",
                               privateKey: true, bytes: try SeedQR.compact(mnemonic, language: store.language))
            } else {
                qr = QRPayload(title: "Standard SeedQR", value: try SeedQR.standard(mnemonic, language: store.language), privateKey: true)
            }
        } catch { self.error = error.localizedDescription }
    }
}
