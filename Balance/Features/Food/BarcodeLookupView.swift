import SwiftData
import SwiftUI
import Vision
import VisionKit

/// Scan a barcode, then look it up (her saved foods first, then Open Food Facts).
struct BarcodeLookupView: View {
    var onFound: (FoodDraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var status: Status = .scanning
    @State private var manualCode = ""
    @State private var createFor: String?
    @State private var labelFor: String?

    enum Status: Equatable { case scanning, looking(String), failed(String, String) }

    private var scannerAvailable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if scannerAvailable {
                    BarcodeScanner { code in lookup(code) }
                        .ignoresSafeArea()
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(.white.opacity(0.9), lineWidth: 3)
                        .frame(width: 270, height: 150)
                } else {
                    Text("Scanning isn't available on this device. Type the barcode below.")
                        .foregroundStyle(.white).multilineTextAlignment(.center).padding()
                }
            }
            .safeAreaInset(edge: .bottom) { panel }
            .navigationTitle("Scan barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .sheet(item: Binding(get: { labelFor.map { IdentifiedCode(code: $0) } }, set: { labelFor = $0?.code })) { item in
                LabelScanView(barcode: item.code) { draft in
                    labelFor = nil
                    onFound(draft)
                }
            }
            .sheet(item: Binding(get: { createFor.map { IdentifiedCode(code: $0) } }, set: { createFor = $0?.code })) { item in
                CreateFoodView(initialName: "", barcode: item.code) { draft in
                    createFor = nil
                    onFound(draft)
                }
            }
        }
    }

    private var panel: some View {
        VStack(spacing: 12) {
            switch status {
            case .scanning:
                Text("Point the camera at the barcode").font(.subheadline.weight(.medium))
            case .looking(let code):
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Looking up \(code)…").font(.subheadline)
                }
            case .failed(let code, let message):
                Text(message).font(.subheadline).multilineTextAlignment(.center)
                HStack {
                    Button("Scan again") { status = .scanning }.buttonStyle(.soft)
                    Button("Scan the label") { labelFor = code }.buttonStyle(.soft)
                    Button("Type it in") { createFor = code }.buttonStyle(.soft)
                }
            }
            HStack {
                TextField("Or type the barcode number", text: $manualCode)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                Button("Look up") { lookup(manualCode) }
                    .buttonStyle(.soft)
                    .disabled(manualCode.count < 6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
        .padding(12)
    }

    private func lookup(_ raw: String) {
        let code = raw.filter(\.isNumber)
        guard !code.isEmpty else { return }
        if case .looking = status { return }
        Haptics.tap()
        // Already saved on the phone?
        let key = "barcode-\(code)"
        let localKey = "upc-\(code)"
        if let item = try? context.fetch(FetchDescriptor<FoodItem>(predicate: #Predicate { $0.key == key || $0.key == localKey })).first {
            onFound(FoodDraft(item))
            return
        }
        // Built-in USDA list: offline, nothing leaves the phone.
        if let food = BarcodeDatabase.shared.lookup(code) {
            onFound(food)
            return
        }
        guard BarcodeDatabase.onlineAllowed || !BarcodeDatabase.shared.isAvailable else {
            status = .failed(code, "This barcode isn't in Balance's built-in list. Snap the nutrition label or type it in, and it's saved for next time. (You can also turn on online lookup in Settings › Barcodes.)")
            Haptics.warning()
            return
        }
        status = .looking(code)
        Task {
            do {
                let food = try await OpenFoodFacts.lookup(barcode: code)
                onFound(food)
            } catch {
                status = .failed(code, error.localizedDescription)
                Haptics.warning()
            }
        }
    }
}

private struct IdentifiedCode: Identifiable {
    let code: String
    var id: String { code }
}

struct BarcodeScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
            qualityLevel: .balanced, recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var last: String?
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let value = barcode.payloadStringValue, value != last {
                    last = value
                    onCode(value)
                    return
                }
            }
        }
    }
}
