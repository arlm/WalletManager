import SwiftUI
import WalletCore
import AVFoundation
import PhotosUI
import Vision
import CoreML
import ImageIO

struct MnemonicScanView: View {
    @Bindable var store: WalletStore
    let onImported: () -> Void
    @State private var camera = false
    @State private var photo: PhotosPickerItem?
    @State private var candidate: MnemonicQR?
    @State private var message = ""
    @State private var busy = false
    @State private var showSettings = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            Section {
                Label("Import Recovery Words", systemImage: "qrcode.viewfinder").font(.headline)
                Text("Scan mnemonic text, Standard SeedQR or CompactSeedQR. Codes are processed on this device. Review before importing.")
            }
            if store.mnemonic != nil {
                Section { Text("A wallet is already imported. Clear it before importing another mnemonic.") }
            } else {
                Section {
                    Button("Start Camera", systemImage: "camera") { requestCamera() }
                        .disabled(busy || candidate != nil).walletAction(prominent: true)
                    PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                        Label("Choose QR Image", systemImage: "photo")
                    }.disabled(busy).accessibilityIdentifier("qrPhotoPicker")
                    if busy { ProgressView("Reading QR image") }
                }
                if !message.isEmpty {
                    Section {
                        Label(message, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                            .accessibilityIdentifier("scanError")
                        if showSettings {
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                        }
                    }
                }
                if let candidate {
                    Section("Valid Mnemonic") {
                        Text("\(candidate.mnemonic.words.count) words • \(candidate.language.title) • checksum verified")
                            .accessibilityIdentifier("scanReview")
                        SecureField("BIP39 passphrase (if used)", text: $store.passphraseEntry)
                        Text("The QR does not include a BIP39 passphrase. Leave blank only if none was used.").font(.footnote)
                        Text("Import only if you trust the source of this QR code.")
                        Button("Import Mnemonic", systemImage: "checkmark") {
                            store.importScanned(candidate)
                            self.candidate = nil
                            onImported()
                        }.walletAction(prominent: true).accessibilityIdentifier("confirmScanImport")
                        Button("Cancel", role: .cancel) { self.candidate = nil; store.passphraseEntry = "" }
                    }
                }
            }
        }
        .navigationTitle("Scan QR-Code")
        .privacySensitive()
        .fullScreenCover(isPresented: $camera) {
            ZStack {
                MnemonicCameraView { value in camera = false; accept(value) } onFailure: {
                    camera = false; message = "Camera unavailable. Try again or choose a QR image."
                }.ignoresSafeArea()
                RecoveryViewfinder().allowsHitTesting(false)
            }
            .background(.black)
            .safeAreaInset(edge: .top) {
                VStack(spacing: 8) {
                    Text("Scan Recovery QR").font(.title2.bold())
                    Text("Align one QR code inside the guides").font(.body)
                }.foregroundStyle(.white).padding().frame(maxWidth: .infinity).background(.black.opacity(0.75))
            }
            .safeAreaInset(edge: .bottom) {
                Button("Cancel", systemImage: "xmark") { camera = false }
                    .walletAction(prominent: true).padding().frame(maxWidth: .infinity).background(.black.opacity(0.75))
            }
            .privacySensitive()
        }
        .onChange(of: photo) { _, selected in
            guard let selected else { return }
            candidate = nil; message = ""; busy = true
            Task {
                defer { busy = false; photo = nil }
                do {
                    guard let data = try await selected.loadTransferable(type: Data.self), data.count <= 20 * 1024 * 1024 else { throw MnemonicQRError.invalid }
                    let payload = try await Task.detached(priority: .userInitiated) { try MnemonicImageDecoder.decode(data) }.value
                    accept(payload)
                } catch {
                    message = "No readable mnemonic QR found. Choose a clear image containing mnemonic text, Standard SeedQR or CompactSeedQR."
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { camera = false } }
    }
    private func accept(_ value: MnemonicQR) {
        candidate = value; showSettings = false; message = ""
    }
    private func requestCamera() {
        message = ""; showSettings = false
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: camera = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted { camera = true }
                    else { message = "Camera permission was denied. Allow it in Settings or choose a QR image."; showSettings = true }
                }
            }
        default: message = "Camera permission was denied. Allow it in Settings or choose a QR image."; showSettings = true
        }
    }
}

enum MnemonicImageDecoder {
    static func decode(descriptor: CIQRCodeDescriptor?, text: String?) throws -> MnemonicQR {
        if let descriptor, let compact = try? MnemonicQR(compactCodewords: descriptor.errorCorrectedPayload, version: descriptor.symbolVersion) {
            return compact
        }
        guard let text else { throw MnemonicQRError.invalid }
        return try MnemonicQR(payload: text)
    }

    static func decode(_ data: Data) throws -> MnemonicQR {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2048, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { throw MnemonicQRError.invalid }
        // A quiet zone also makes tightly cropped codes readable.
        let sourceImage = CIImage(cgImage: image)
        let border = CGFloat(max(image.width, image.height)) * 0.1
        let bounds = sourceImage.extent.insetBy(dx: -border, dy: -border)
        let padded = sourceImage.composited(over: CIImage(color: .white).cropped(to: bounds))
        var codes = (try? visionCodes(in: padded)) ?? []
        if codes.isEmpty {
            // Some runtimes cannot initialize Vision's compute pipeline. Keep decoding local.
            let detector = CIDetector(ofType: CIDetectorTypeQRCode,
                context: CIContext(options: [.useSoftwareRenderer: true]),
                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
            let features = (detector?.features(in: padded) ?? []).compactMap { $0 as? CIQRCodeFeature }
            guard features.count == 1, let qr = features.first else { throw MnemonicQRError.invalid }
            codes = [try decode(descriptor: qr.symbolDescriptor as? CIQRCodeDescriptor, text: qr.messageString)]
        }
        guard codes.count == 1, let candidate = codes.first else { throw MnemonicQRError.invalid }
        return candidate
    }
    private static func visionCodes(in image: CIImage) throws -> [MnemonicQR] {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        #if targetEnvironment(simulator)
        for (stage, devices) in try request.supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                request.setComputeDevice(cpu, for: stage)
            }
        }
        #endif
        try VNImageRequestHandler(ciImage: image).perform([request])
        guard let results = request.results, results.count == 1, let qr = results.first else { throw MnemonicQRError.invalid }
        return [try decode(descriptor: qr.barcodeDescriptor as? CIQRCodeDescriptor, text: qr.payloadStringValue)]
    }
}

private struct MnemonicCameraView: UIViewControllerRepresentable {
    let onResult: (MnemonicQR) -> Void
    let onFailure: () -> Void
    func makeUIViewController(context: Context) -> MnemonicCameraController {
        let controller = MnemonicCameraController()
        controller.onResult = onResult; controller.onFailure = onFailure
        return controller
    }
    func updateUIViewController(_ controller: MnemonicCameraController, context: Context) { }
    static func dismantleUIViewController(_ controller: MnemonicCameraController, coordinator: ()) { controller.stop() }
}

private final class MnemonicCameraController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onResult: ((MnemonicQR) -> Void)?
    var onFailure: (() -> Void)?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "wallet.qr.camera")
    private var preview: AVCaptureVideoPreviewLayer?
    private var delivered = false
    private var visible = true // Read and written only on the capture queue.
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview); self.preview = preview
        view.accessibilityLabel = "Live recovery QR camera preview"
        view.accessibilityIdentifier = "cameraPreview"
        view.isAccessibilityElement = true
        queue.async { [weak self] in self?.configure() }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
        let angle: CGFloat
        switch view.window?.windowScene?.interfaceOrientation {
        case .landscapeRight: angle = 0
        case .landscapeLeft: angle = 180
        case .portraitUpsideDown: angle = 270
        default: angle = 90
        }
        if let connection = preview?.connection, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }
    private func configure() {
        guard visible else { return }
        session.beginConfiguration()
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            session.commitConfiguration(); fail(); return
        }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { session.commitConfiguration(); fail(); return }
        session.addOutput(output)
        guard output.availableMetadataObjectTypes.contains(.qr) else { session.commitConfiguration(); fail(); return }
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        session.commitConfiguration()
        DispatchQueue.main.async { [weak self] in self?.view.setNeedsLayout() }
        if visible { session.startRunning() }
    }
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !delivered, objects.count == 1, let code = objects.first as? AVMetadataMachineReadableCodeObject,
              let candidate = try? MnemonicImageDecoder.decode(descriptor: code.descriptor as? CIQRCodeDescriptor, text: code.stringValue) else { return }
        delivered = true; stop(); onResult?(candidate)
    }
    private func fail() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.delivered else { return }
            self.delivered = true
            self.onFailure?()
        }
    }
    func stop() {
        delivered = true
        queue.async { [self] in visible = false; if session.isRunning { session.stopRunning() } }
    }
}


private struct RecoveryViewfinder: View {
    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width * 0.78, geometry.size.height * 0.48)
            let rect = CGRect(x: (geometry.size.width - side) / 2, y: (geometry.size.height - side) / 2, width: side, height: side)
            Path { path in
                path.addRect(CGRect(origin: .zero, size: geometry.size))
                path.addRect(rect)
            }.fill(.black.opacity(0.5), style: FillStyle(eoFill: true))
            Path { path in path.addRect(rect) }.stroke(.white.opacity(0.45), lineWidth: 1)
            Path { path in
                let arm = side * 0.12
                for x in [rect.minX, rect.maxX] {
                    for y in [rect.minY, rect.maxY] {
                        path.move(to: CGPoint(x: x, y: y + (y == rect.minY ? arm : -arm)))
                        path.addLine(to: CGPoint(x: x, y: y))
                        path.addLine(to: CGPoint(x: x + (x == rect.minX ? arm : -arm), y: y))
                    }
                }
            }.stroke(.white, lineWidth: 4)
        }.accessibilityLabel("QR viewfinder guides").accessibilityIdentifier("recoveryViewfinder")
    }
}
