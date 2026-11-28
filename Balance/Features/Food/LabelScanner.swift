import PhotosUI
import SwiftData
import SwiftUI
import Vision

// MARK: - Camera

/// Takes a photo with the camera (falls back to the photo library on devices without one).
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    /// Smaller copy for on-device processing.
    func scaled(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide else { return self }
        let scale = maxSide / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: target).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}

// MARK: - Reading text from a photo (on device)

enum LabelOCR {
    /// Text lines from top to bottom, with words on the same row joined.
    static func lines(in image: UIImage) async -> [String] {
        let image = image.scaled(maxSide: 2400)
        guard let cg = image.cgImage else { return [] }
        let orientation = image.cgOrientation
        return await withCheckedContinuation { cont in
            let request = VNRecognizeTextRequest { request, _ in
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                cont.resume(returning: group(observations))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request])
                } catch {
                    cont.resume(returning: [])
                }
            }
        }
    }

    private static func group(_ observations: [VNRecognizedTextObservation]) -> [String] {
        struct Piece { let text: String; let midY: CGFloat; let minX: CGFloat; let height: CGFloat }
        let pieces = observations.compactMap { o -> Piece? in
            guard let text = o.topCandidates(1).first?.string else { return nil }
            return Piece(text: text, midY: o.boundingBox.midY, minX: o.boundingBox.minX, height: o.boundingBox.height)
        }.sorted { $0.midY > $1.midY }
        var rows: [[Piece]] = []
        for p in pieces {
            if let last = rows.last?.first, abs(last.midY - p.midY) < max(last.height, p.height) * 0.5 {
                rows[rows.count - 1].append(p)
            } else {
                rows.append([p])
            }
        }
        return rows.map { $0.sorted { $0.minX < $1.minX }.map(\.text).joined(separator: " ") }
    }
}

// MARK: - Understanding a Nutrition Facts panel

struct ParsedLabel: Equatable {
    var servingLabel: String?
    var servingGrams: Double?
    var servingsPerContainer: Double?
    var kcal: Double?
    var fat: Double?
    var carbs: Double?
    var protein: Double?
    var fiber: Double?
    var sugar: Double?
    var sodiumMg: Double?

    var foundCount: Int { [kcal, fat, carbs, protein].compactMap { $0 }.count }
    var looksValid: Bool { kcal != nil && foundCount >= 3 }

    /// Calories from macros, to sanity-check what was read.
    var macroCalories: Double? {
        guard let p = protein, let c = carbs, let f = fat else { return nil }
        return p * 4 + c * 4 + f * 9
    }
}

enum NutritionLabelParser {
    static func parse(_ rawLines: [String]) -> ParsedLabel {
        let lines = rawLines.map(normalize)
        var out = ParsedLabel()

        // Serving size, e.g. "Serving size 2/3 cup (55g)"
        if let i = lines.firstIndex(where: { $0.contains("serving size") }) {
            var text = lines[i].components(separatedBy: "serving size").last ?? lines[i]
            if text.trimmingCharacters(in: .whitespaces).isEmpty, i + 1 < lines.count { text = lines[i + 1] }
            out.servingGrams = firstMatch(#"\(?\s*(\d+(?:\.\d+)?)\s*(?:g|grams?|ml)\b"#, in: text)
                ?? (i + 1 < lines.count ? firstMatch(#"\(\s*(\d+(?:\.\d+)?)\s*(?:g|ml)\s*\)"#, in: lines[i + 1]) : nil)
            let label = text.components(separatedBy: "(").first?.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) ?? ""
            if !label.isEmpty && label.count < 40 { out.servingLabel = label }
        }

        // Servings per container
        out.servingsPerContainer = lines.lazy.compactMap { line -> Double? in
            guard line.contains("per container") || line.contains("servings") else { return nil }
            return firstMatch(#"(\d+(?:\.\d+)?)\s*servings?\s*per"#, in: line)
                ?? firstMatch(#"per container\D{0,12}(\d+(?:\.\d+)?)"#, in: line)
        }.first

        // Calories: the number on the "Calories" row, or the big number just below it.
        if let i = lines.firstIndex(where: { ($0.contains("calories") || $0.contains("energy")) && !$0.contains("from fat") && !$0.contains("per day") && !$0.contains("a day") && !$0.contains("diet") }) {
            let after = lines[i].components(separatedBy: lines[i].contains("calories") ? "calories" : "energy").dropFirst().joined()
            out.kcal = firstMatch(#"(\d{1,4})\s*kcal"#, in: after) ?? firstMatch(#"(\d{1,4})"#, in: after)
            if out.kcal == nil {
                for j in (i + 1)..<min(i + 3, lines.count) {
                    if let v = firstMatch(#"^\D{0,3}(\d{1,4})\b"#, in: lines[j]) { out.kcal = v; break }
                }
            }
            if let k = out.kcal, k > 3000 { out.kcal = nil }
        }

        out.fat = value(for: ["total fat", "fat"], excluding: ["saturated", "trans", "calories from", "sat."], in: lines, unit: "g")
        out.carbs = value(for: ["total carbohydrate", "total carb", "carbohydrate", "carbs"], excluding: [], in: lines, unit: "g")
        out.protein = value(for: ["protein"], excluding: [], in: lines, unit: "g")
        out.fiber = value(for: ["dietary fiber", "fiber", "fibre"], excluding: [], in: lines, unit: "g")
        out.sugar = value(for: ["total sugars", "sugars", "sugar"], excluding: ["added", "incl", "alcohol"], in: lines, unit: "g")
        out.sodiumMg = value(for: ["sodium"], excluding: [], in: lines, unit: "mg")
        if out.sodiumMg == nil, let saltG = value(for: ["salt"], excluding: [], in: lines, unit: "g") { out.sodiumMg = saltG * 400 }

        if out.kcal == nil, let k = out.macroCalories { out.kcal = k.rounded() }
        return out
    }

    /// Fixes common OCR slips: letter O read for zero, commas for decimals.
    private static func normalize(_ s: String) -> String {
        var t = s.lowercased()
        t = t.replacingOccurrences(of: #"(?<=\d)o"#, with: "0", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\bo(?=\s?m?g\b)"#, with: "0", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?<=\d),(?=\d)"#, with: ".", options: .regularExpression)
        t = t.replacingOccurrences(of: "less than 1", with: "0.5")
        t = t.replacingOccurrences(of: "<1", with: "0.5")
        return t
    }

    private static func value(for keys: [String], excluding: [String], in lines: [String], unit: String) -> Double? {
        for (i, line) in lines.enumerated() {
            guard let key = keys.first(where: { line.contains($0) }), !excluding.contains(where: { line.contains($0) }) else { continue }
            let after = line.components(separatedBy: key).dropFirst().joined(separator: key)
            let pattern = unit == "mg" ? #"(\d+(?:\.\d+)?)\s*mg"# : #"(\d+(?:\.\d+)?)\s*g\b"#
            if let v = firstMatch(pattern, in: after) { return v }
            // OCR sometimes drops the "g": take a bare number as long as it isn't a % Daily Value.
            if unit == "g", let v = firstMatch(#"^\s*(\d+(?:\.\d+)?)(?![\d.])(?!\s*%)"#, in: after) { return v }
            if i + 1 < lines.count, let v = firstMatch(pattern, in: lines[i + 1]) { return v }
        }
        return nil
    }

    private static func firstMatch(_ pattern: String, in text: String) -> Double? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)), m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return Double(text[r])
    }
}

// MARK: - Scan flow

/// Photograph a Nutrition Facts label, review what was read, fix anything, save.
struct LabelScanView: View {
    /// Food being corrected (from a barcode), if any.
    var prefill: FoodDraft? = nil
    var barcode: String? = nil
    var onSaved: (FoodDraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var photoItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var reading = false
    @State private var parsed: ParsedLabel?

    @State private var name = ""
    @State private var brand = ""
    @State private var servingLabel = "1 serving"
    @State private var servingGrams: Double = 0
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0
    @State private var fiber: Double = 0
    @State private var sugar: Double = 0
    @State private var sodium: Double = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: Metrics.smallCorner, style: .continuous))
                            .frame(maxWidth: .infinity)
                    }
                    if reading {
                        HStack(spacing: 10) { ProgressView(); Text("Reading the label…") }.card()
                    } else if let parsed {
                        review(parsed)
                    } else {
                        intro
                    }
                }
                .padding(Metrics.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle("Scan nutrition label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if parsed != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }.fontWeight(.semibold).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || kcal <= 0)
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in Task { await read(img) } }.ignoresSafeArea()
            }
            .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) { await read(img) }
                    photoItem = nil
                }
            }
            .onAppear {
                // She chooses camera or photos herself; nothing opens on its own.
                if let prefill { name = prefill.name; brand = prefill.brand }
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "doc.text.viewfinder").font(.largeTitle).foregroundStyle(Color.brand)
            Text("Add from a Nutrition Facts label").font(.headline)
            Text("Use a photo of the whole panel. It's read on your iPhone, and you check the numbers before saving.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button { showCamera = true } label: {
                Label("Take a photo", systemImage: "camera").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            Button { showPhotos = true } label: {
                Label("Choose from my photos", systemImage: "photo.on.rectangle").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.brand)
            .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .card()
    }

    private func review(_ p: ParsedLabel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if !p.looksValid {
                Label("Some numbers couldn't be read. Fill in or fix anything that's missing, or retake the photo.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.orange).card(padding: 12)
            } else if let macro = p.macroCalories, let k = p.kcal, k > 0, abs(macro - k) / k > 0.25 {
                Label("The calories don't quite match the protein, carbs and fat. Double-check the numbers against the label.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.orange).card(padding: 12)
            } else {
                Label("Label read. Check the numbers match, then save.", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(Color.positive)
            }

            VStack(spacing: 0) {
                TextField("Food name", text: $name).font(.headline).padding(.vertical, 10)
                Divider()
                TextField("Brand (optional)", text: $brand).padding(.vertical, 10)
            }
            .card(padding: 14)

            VStack(alignment: .leading, spacing: 0) {
                Text("Serving size").font(.headline).padding(.bottom, 6)
                TextField("e.g. 2/3 cup, 1 bar", text: $servingLabel).padding(.vertical, 10)
                Divider()
                row("Grams per serving", $servingGrams, "g", found: p.servingGrams != nil)
                if let per = p.servingsPerContainer {
                    Text("\(per.clean) servings per container").font(.caption).foregroundStyle(.secondary).padding(.top, 6)
                }
                Text("You can log any amount later: servings, grams or ounces.").font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            }
            .card(padding: 14)

            VStack(spacing: 0) {
                Text("Per serving").font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 6)
                row("Calories", $kcal, "cal", found: p.kcal != nil)
                Divider()
                row("Protein", $protein, "g", found: p.protein != nil)
                Divider()
                row("Carbs", $carbs, "g", found: p.carbs != nil)
                Divider()
                row("Fat", $fat, "g", found: p.fat != nil)
                Divider()
                row("Fiber", $fiber, "g", found: p.fiber != nil)
                Divider()
                row("Sugar", $sugar, "g", found: p.sugar != nil)
                Divider()
                row("Sodium", $sodium, "mg", found: p.sodiumMg != nil)
            }
            .card(padding: 14)

            HStack {
                Button("Retake photo") { showCamera = true }.buttonStyle(.soft)
                Button("Pick another photo") { showPhotos = true }.buttonStyle(.soft)
            }
            .frame(maxWidth: .infinity)
            Button("Save food") { save() }
                .buttonStyle(.primary)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || kcal <= 0)
            if barcode != nil || prefill?.barcode != nil {
                Text("Saved to this barcode, so next time you scan it these numbers are used.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ title: String, _ value: Binding<Double>, _ unit: String, found: Bool) -> some View {
        HStack {
            Image(systemName: found ? "checkmark.circle.fill" : "questionmark.circle")
                .foregroundStyle(found ? Color.positive : Color.orange)
                .font(.footnote)
            Text(title)
            Spacer()
            DecimalField(placeholder: "0", value: value, suffix: unit).frame(maxWidth: 130)
        }
        .padding(.vertical, 8)
    }

    private func read(_ img: UIImage) async {
        image = img
        reading = true
        let lines = await LabelOCR.lines(in: img)
        let p = NutritionLabelParser.parse(lines)
        reading = false
        parsed = p
        if let v = p.servingLabel { servingLabel = v }
        servingGrams = p.servingGrams ?? 0
        kcal = p.kcal ?? 0
        protein = p.protein ?? 0
        carbs = p.carbs ?? 0
        fat = p.fat ?? 0
        fiber = p.fiber ?? 0
        sugar = p.sugar ?? 0
        sodium = p.sodiumMg ?? 0
        Haptics.success()
    }

    private func save() {
        let code = barcode ?? prefill?.barcode
        let key = code.map { "barcode-\($0)" } ?? "custom-\(UUID().uuidString)"
        let label = servingLabel.trimmingCharacters(in: .whitespaces)
        let draft = FoodDraft(key: key, name: name.trimmingCharacters(in: .whitespaces), brand: brand, source: .custom, barcode: code,
                              baseLabel: label.isEmpty ? "1 serving" : (servingGrams > 0 && !label.contains("g)") ? "\(label) (\(servingGrams.clean) g)" : label),
                              baseGrams: servingGrams > 0 ? servingGrams : nil,
                              kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: fiber, sugar: sugar, sodiumMg: sodium)
        draft.upsert(in: context)
        try? context.save()
        Haptics.success()
        onSaved(draft)
    }
}
