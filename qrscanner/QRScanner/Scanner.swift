import AVFoundation
import SwiftUI
import Vision
import VisionKit

/// Live camera scanner (VisionKit). Reports the first code it sees.
struct LiveScanner: UIViewControllerRepresentable {
    var isActive: Bool
    let onFound: (String, String) -> Void

    static var isAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: true,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {
        context.coordinator.onFound = onFound
        if isActive, !vc.isScanning {
            context.coordinator.locked = false
            try? vc.startScanning()
        } else if !isActive, vc.isScanning {
            vc.stopScanning()
        }
    }

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onFound: (String, String) -> Void
        var locked = false
        init(onFound: @escaping (String, String) -> Void) { self.onFound = onFound }

        private func handle(_ items: [RecognizedItem]) {
            guard !locked else { return }
            for item in items {
                if case .barcode(let code) = item, let value = code.payloadStringValue, !value.isEmpty {
                    locked = true
                    onFound(value, code.observation.symbology.rawValue)
                    return
                }
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) { handle(addedItems) }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) { handle([item]) }
    }
}

enum Torch {
    static var isAvailable: Bool { AVCaptureDevice.default(for: .video)?.hasTorch ?? false }

    static func set(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        try? device.lockForConfiguration()
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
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
