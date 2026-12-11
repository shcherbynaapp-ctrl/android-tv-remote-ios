import AVFoundation
import SwiftUI
import Vision

/// Live camera scanner on its own AVCaptureSession, so the flashlight, zoom and
/// scanning all use one device and never fight over its configuration.
final class CameraScanner: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "camera.session")
    private var device: AVCaptureDevice?
    private var configured = false
    private var locked = false
    private var startZoom: CGFloat = 1
    var onFound: ((String, String) -> Void)?

    static var isAvailable: Bool { AVCaptureDevice.default(for: .video) != nil }
    @Published private(set) var hasTorch = false

    private static let types: [AVMetadataObject.ObjectType] = [
        .qr, .ean8, .ean13, .upce, .code39, .code39Mod43, .code93, .code128, .pdf417, .aztec,
        .dataMatrix, .itf14, .interleaved2of5, .codabar, .gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited, .microQR,
        .microPDF417,
    ]

    private func configure() {
        guard !configured, let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return }
        session.beginConfiguration()
        session.sessionPreset = .high
        if session.canAddInput(input) { session.addInput(input) }
        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            output.metadataObjectTypes = Self.types.filter { output.availableMetadataObjectTypes.contains($0) }
        }
        session.commitConfiguration()
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            device.unlockForConfiguration()
        }
        self.device = device
        configured = true
        let torch = device.hasTorch
        DispatchQueue.main.async { self.hasTorch = torch }
    }

    func start() {
        locked = false
        queue.async {
            self.configure()
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func setTorch(_ on: Bool) {
        queue.async {
            guard let d = self.device, d.hasTorch, d.isTorchAvailable, (try? d.lockForConfiguration()) != nil else { return }
            if on { try? d.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel) } else { d.torchMode = .off }
            d.unlockForConfiguration()
        }
    }

    func zoom(_ scale: CGFloat, ended: Bool) {
        queue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            let maxZoom = min(d.activeFormat.videoMaxZoomFactor, 8)
            d.videoZoomFactor = max(1, min(self.startZoom * scale, maxZoom))
            if ended { self.startZoom = d.videoZoomFactor }
            d.unlockForConfiguration()
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard !locked else { return }
        for case let code as AVMetadataMachineReadableCodeObject in objects {
            if let value = code.stringValue, !value.isEmpty {
                locked = true
                onFound?(value, code.type.rawValue)
                return
            }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let scanner: CameraScanner

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = scanner.session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:)))
        view.addGestureRecognizer(pinch)
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(scanner: scanner) }

    final class Coordinator: NSObject {
        let scanner: CameraScanner
        init(scanner: CameraScanner) { self.scanner = scanner }
        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            scanner.zoom(g.scale, ended: g.state == .ended || g.state == .cancelled)
        }
    }
}

enum ImageDecoder {
    /// Finds the first QR code or barcode in a picture.
    static func decode(_ data: Data) async -> (String, String)? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data), let cg = image.cgImage else { return nil }
            let request = VNDetectBarcodesRequest()
            try? VNImageRequestHandler(cgImage: cg, orientation: image.cgOrientation).perform([request])
            guard let hit = request.results?.first(where: { ($0.payloadStringValue ?? "").isEmpty == false })
            else { return nil }
            return (hit.payloadStringValue ?? "", hit.symbology.rawValue)
        }.value
    }
}

extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}

enum CodeImage {
    /// Draws a QR code (used for the screenshot backdrop and the "share as QR" picture).
    static func qr(_ text: String, size: CGFloat = 600) -> UIImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let out = filter.outputImage else { return nil }
        let scale = size / out.extent.width
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
