import SwiftData
import SwiftUI

/// Picks the cardio machines at home and their top speed and incline.
struct CardioGearEditor: View {
    @Binding var gear: CardioGear
    var metric: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChipGrid(items: EquipmentKind.homeCardio.map(\.rawValue),
                     label: { EquipmentKind(rawValue: $0)?.label ?? $0 },
                     selected: Set(gear.machines)) { raw in
                var set = Set(gear.machines)
                set.toggle(raw)
                gear.machines = EquipmentKind.homeCardio.map(\.rawValue).filter(set.contains)
            }
            if gear.has(.walkingPad) {
                SpeedCard(title: "Walking pad top speed", mph: $gear.padMaxMph, range: 2...10, metric: metric)
            }
            if gear.has(.treadmill) {
                SpeedCard(title: "Treadmill top speed", mph: $gear.treadmillMaxMph, range: 4...12, metric: metric)
                HStack {
                    Text("Treadmill max incline").font(.subheadline.weight(.medium))
                    Spacer()
                    Stepper("\(Int(gear.treadmillMaxIncline))%", value: $gear.treadmillMaxIncline, in: 0...15, step: 1)
                        .fixedSize()
                }
                .card(padding: 14)
            }
            Text(gear.machines.isEmpty
                 ? "None is fine. You'll get outdoor and living-room walks."
                 : "Guided sessions only ask for speeds and settings your machines can do.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct SpeedCard: View {
    var title: String
    @Binding var mph: Double
    var range: ClosedRange<Double>
    var metric: Bool

    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.medium))
            Spacer()
            Stepper(WalkPrograms.speedText(mph, metric: metric), value: $mph, in: range, step: 0.5)
                .fixedSize()
        }
        .card(padding: 14)
    }
}

/// Settings and walking-hub screen for editing cardio machines any time.
struct CardioGearView: View {
    var metric: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var gear = CardioGear()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Cardio machines at home").font(.title2.weight(.bold))
                Text("Balance adds guided sessions for each one.").foregroundStyle(.secondary)
                CardioGearEditor(gear: $gear, metric: metric)
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 40)
        }
        .screenBackground()
        .navigationTitle("Cardio machines")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { gear = CardioGear.load(context) }
        .onChange(of: gear) { _, g in
            var saved = g
            saved.answered = true
            CardioGear.save(saved, context)
        }
    }
}
