import Charts
import SwiftData
import SwiftUI

/// The eight body measurement spots, stored in centimeters.
enum MeasureSpot: String, CaseIterable, Identifiable {
    case neck, chest, waist, hips, leftArm, rightArm, leftThigh, rightThigh
    var id: String { rawValue }
    var label: String {
        switch self {
        case .neck: return "Neck"
        case .chest: return "Chest"
        case .waist: return "Waist"
        case .hips: return "Hips"
        case .leftArm: return "Left arm"
        case .rightArm: return "Right arm"
        case .leftThigh: return "Left thigh"
        case .rightThigh: return "Right thigh"
        }
    }
    var keyPath: ReferenceWritableKeyPath<BodyMeasurement, Double?> {
        switch self {
        case .neck: return \.neckCm
        case .chest: return \.chestCm
        case .waist: return \.waistCm
        case .hips: return \.hipsCm
        case .leftArm: return \.leftArmCm
        case .rightArm: return \.rightArmCm
        case .leftThigh: return \.leftThighCm
        case .rightThigh: return \.rightThighCm
        }
    }
}

private func lengthText(_ cm: Double, metric: Bool) -> String {
    metric ? String(format: "%.1f cm", cm) : String(format: "%.1f in", cm / 2.54)
}

/// Progress tab card: latest waist (or first spot logged) and a link to all measurements.
struct MeasurementsCard: View {
    var metric: Bool
    @Query(sort: \BodyMeasurement.date) private var entries: [BodyMeasurement]
    @State private var logging = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Body measurements").font(.headline)
                Spacer()
                Button("Log") { logging = true }.font(.subheadline.weight(.semibold))
            }
            if let last = entries.last {
                let spot = MeasureSpot.allCases.first { last[keyPath: $0.keyPath] != nil } ?? .waist
                if let value = last[keyPath: spot.keyPath] {
                    let first = entries.first { $0[keyPath: spot.keyPath] != nil }?[keyPath: spot.keyPath] ?? value
                    let change = value - first
                    Text("\(spot.label): \(lengthText(value, metric: metric))").font(.title3.weight(.bold))
                    if entries.count > 1 {
                        Text("\(change <= 0 ? "−" : "+")\(lengthText(abs(change), metric: metric)) since \(entries.first!.date.formatted(.dateTime.month(.abbreviated).day()))")
                            .font(.subheadline).foregroundStyle(change <= 0 ? Color.brand : .secondary)
                    }
                }
                NavigationLink { MeasurementsView(metric: metric) } label: {
                    Label("All measurements", systemImage: "ruler").font(.subheadline.weight(.semibold))
                }
            } else {
                Text("Track neck, chest, waist, hips, arms and thighs. Progress shows up here even when the scale doesn't move.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .card()
        .sheet(isPresented: $logging) { LogMeasurementsView(metric: metric) }
    }
}

struct MeasurementsView: View {
    var metric: Bool
    @Environment(\.modelContext) private var context
    @Query(sort: \BodyMeasurement.date) private var entries: [BodyMeasurement]
    @State private var spot: MeasureSpot = .waist
    @State private var logging = false

    struct Point: Identifiable { let id = UUID(); let date: Date; let value: Double }

    private var points: [Point] {
        entries.compactMap { e in e[keyPath: spot.keyPath].map { Point(date: e.date, value: metric ? $0 : $0 / 2.54) } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Spot", selection: $spot) {
                    ForEach(MeasureSpot.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
                VStack(alignment: .leading, spacing: 8) {
                    Text(spot.label).font(.headline)
                    if points.count >= 2 {
                        Chart(points) { p in
                            LineMark(x: .value("Date", p.date), y: .value(metric ? "cm" : "in", p.value)).foregroundStyle(Color.brand)
                            PointMark(x: .value("Date", p.date), y: .value(metric ? "cm" : "in", p.value)).foregroundStyle(Color.brand)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 180)
                    } else {
                        Text("Log this spot at least twice to see a trend.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .card()
                if let last = entries.last {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Latest · \(last.date.formatted(date: .abbreviated, time: .omitted))").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(MeasureSpot.allCases) { s in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.label).font(.caption).foregroundStyle(.secondary)
                                    Text(last[keyPath: s.keyPath].map { lengthText($0, metric: metric) } ?? "—").font(.headline)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                    .card()
                }
                Label("Measure at the same time of day, relaxed, with the tape snug but not tight.", systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
                if !entries.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(entries.reversed()) { e in
                            HStack {
                                Text(e.date.formatted(date: .abbreviated, time: .omitted))
                                Spacer()
                                Text("\(MeasureSpot.allCases.filter { e[keyPath: $0.keyPath] != nil }.count) spots").foregroundStyle(.secondary)
                            }
                            .font(.subheadline).padding(.vertical, 8)
                            .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { context.delete(e) } }
                            Divider()
                        }
                    }
                    .card()
                }
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("Measurements")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Log") { logging = true } } }
        .sheet(isPresented: $logging) { LogMeasurementsView(metric: metric) }
    }
}

struct LogMeasurementsView: View {
    var metric: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var values: [MeasureSpot: String] = [:]

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                Section {
                    ForEach(MeasureSpot.allCases) { s in
                        HStack {
                            Text(s.label)
                            Spacer()
                            TextField("—", text: Binding(get: { values[s] ?? "" }, set: { values[s] = $0 }))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
                            Text(metric ? "cm" : "in").foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Fill in any spots you measured. Skipped ones stay blank.")
                }
            }
            .navigationTitle("Log measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.fontWeight(.semibold).disabled(parsed.isEmpty) }
            }
        }
    }

    private var parsed: [MeasureSpot: Double] {
        var out: [MeasureSpot: Double] = [:]
        for (k, v) in values {
            if let d = Double(v.replacingOccurrences(of: ",", with: ".")), d > 0, d < 300 { out[k] = metric ? d : d * 2.54 }
        }
        return out
    }

    private func save() {
        let m = BodyMeasurement(date: date)
        for (k, v) in parsed { m[keyPath: k.keyPath] = v }
        context.insert(m)
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
