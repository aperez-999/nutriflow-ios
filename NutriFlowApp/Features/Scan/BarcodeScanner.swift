import AVFoundation
import SwiftUI
import Vision
import VisionKit

/// The live camera scanner (VisionKit). Reports the first product barcode it sees, once.
struct BarcodeScanner: UIViewControllerRepresentable {
    let onScan: (String) -> Void

    /// What the camera can do here: scan, or why not.
    enum Availability: Equatable {
        case ready
        /// No camera scanning on this device (the Simulator, or very old hardware).
        case unsupported
        /// The user said no to the camera, or a parent or company restricted it.
        case denied
    }

    /// Asks for the camera the first time; afterwards reports what the user chose.
    static func availability() async -> Availability {
        guard DataScannerViewController.isSupported else { return .unsupported }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { return .denied }
        default:
            return .denied
        }
        return DataScannerViewController.isAvailable ? .ready : .denied
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .itf14])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isPinchToZoomEnabled: true,
            isGuidanceEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onScan: (String) -> Void
        private var hasReported = false

        init(onScan: @escaping (String) -> Void) {
            self.onScan = onScan
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !hasReported else { return }
            for item in addedItems {
                // Product barcodes are 8 to 14 digits; anything else (a QR code, a shelf label) is skipped.
                guard case .barcode(let barcode) = item,
                      let code = barcode.payloadStringValue,
                      code.wholeMatch(of: /\d{8,14}/) != nil else { continue }
                hasReported = true
                dataScanner.stopScanning()
                onScan(code)
                return
            }
        }
    }
}
