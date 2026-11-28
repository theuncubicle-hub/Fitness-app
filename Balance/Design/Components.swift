import SwiftUI

/// Circular progress ring with rounded ends. Goes past 100% in a deeper tone.
struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 14
    var tint: Color = Color.brand

    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .brightness(-0.18)
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.smooth(duration: 0.6), value: progress)
    }
}

/// Thin labeled bar for a macro.
struct MacroBar: View {
    var label: String
    var value: Double
    var target: Int
    var color: Color
    var showsChevron = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if showsChevron {
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value.whole).font(.number(17))
                Text("/ \(target)g").font(.caption).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15))
                    Capsule().fill(color)
                        .frame(width: geo.size.width * min(1, target > 0 ? value / Double(target) : 0))
                }
            }
            .frame(height: 6)
            .animation(.smooth, value: value)
        }
        .frame(maxWidth: .infinity)
    }
}

struct SectionTitle: View {
    var title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(title).font(.title3.weight(.semibold))
            Spacer()
            if let trailing, let action {
                Button(trailing, action: action).font(.subheadline.weight(.semibold))
            }
        }
        .padding(.top, 8)
    }
}

/// Small rounded label used for muscles, equipment and set types.
struct Chip: View {
    var text: String
    var tint: Color = .secondary
    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.cardRaised, in: Capsule())
    }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(Color.brand)
                .frame(width: 64, height: 64)
                .background(Color.brand.opacity(0.12), in: Circle())
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
    }
}

/// A number with a small caption beneath it.
struct StatValue: View {
    var value: String
    var caption: String
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(value).font(.number(20)).contentTransition(.numericText())
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Text field for decimal numbers that edits a Double directly.
struct DecimalField: View {
    var placeholder: String
    @Binding var value: Double
    var suffix: String? = nil
    var font: Font = .number(17, weight: .medium)
    var alignment: TextAlignment = .trailing
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(alignment)
                .focused($focused)
                .font(font)
                .onChange(of: text) { _, new in
                    if let v = Double(new.replacingOccurrences(of: ",", with: ".")) { value = v }
                    else if new.isEmpty { value = 0 }
                }
            if let suffix { Text(suffix).foregroundStyle(.secondary) }
        }
        .onAppear { text = value == 0 ? "" : value.clean }
        .onChange(of: value) { _, new in
            if !focused { text = new == 0 ? "" : new.clean }
        }
    }
}
