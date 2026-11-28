import PhotosUI
import SwiftUI

/// A seasonal or holiday look: soft background wash plus simple flat artwork drawn from SF Symbols.
/// Themes never change her main color; that's picked separately.
struct SeasonTheme: Identifiable, Hashable {
    let id: String
    let name: String
    let symbols: [String]
    /// Decoration colors (light mode); dark mode uses brighter versions automatically.
    let colors: [UInt32]
    /// Background wash behind the header.
    let wash: UInt32

    var washColor: Color { Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor(hex: wash).withAlphaComponent(0.22) : UIColor(hex: wash)
    }) }
    func decoration(_ i: Int) -> Color { Color(uiColor: UIColor(hex: colors[i % colors.count])) }
}

enum ThemeCatalog {
    static let winter = SeasonTheme(id: "winter", name: "Winter", symbols: ["snowflake", "cloud.snow", "sparkle"], colors: [0x5B8DB8, 0x8DB3D6], wash: 0xEAF2F8)
    static let spring = SeasonTheme(id: "spring", name: "Spring", symbols: ["camera.macro", "leaf", "sun.max"], colors: [0x5F9E6E, 0xD98BA7, 0xE0B23A], wash: 0xEEF6EC)
    static let summer = SeasonTheme(id: "summer", name: "Summer", symbols: ["sun.max.fill", "beach.umbrella", "water.waves"], colors: [0xE0A21B, 0x2B8FB3], wash: 0xFFF6E2)
    static let fall = SeasonTheme(id: "fall", name: "Fall", symbols: ["leaf.fill", "wind", "cloud.sun"], colors: [0xB8632A, 0xC9952B, 0x8A5A3C], wash: 0xF8EEE4)

    static let holidays: [SeasonTheme] = [
        SeasonTheme(id: "newyear", name: "New Year's", symbols: ["sparkles", "party.popper", "star.fill"], colors: [0xC9A227, 0x3C4A6B], wash: 0xF4F1E6),
        SeasonTheme(id: "lunarnewyear", name: "Lunar New Year", symbols: ["seal.fill", "sparkle", "star.fill"], colors: [0xC23B32, 0xD9A621], wash: 0xFBEDE9),
        SeasonTheme(id: "valentines", name: "Valentine's Day", symbols: ["heart.fill", "heart", "sparkles"], colors: [0xD6456E, 0xF08DA8], wash: 0xFCEDF1),
        SeasonTheme(id: "stpatricks", name: "St. Patrick's Day", symbols: ["leaf.fill", "rainbow", "star.fill"], colors: [0x2E8B57, 0x6FBF73, 0xD4A82A], wash: 0xEAF5EC),
        SeasonTheme(id: "easter", name: "Easter", symbols: ["hare.fill", "oval.fill", "camera.macro"], colors: [0xB59BD9, 0x8ED1C6, 0xF2C46D], wash: 0xF4F0FA),
        SeasonTheme(id: "cincodemayo", name: "Cinco de Mayo", symbols: ["music.note", "sun.max.fill", "party.popper"], colors: [0x2F8F5B, 0xD1453B, 0xE2B42C], wash: 0xF1F7EE),
        SeasonTheme(id: "mothersday", name: "Mother's Day", symbols: ["heart.fill", "camera.macro", "gift.fill"], colors: [0xD77A9B, 0x9B7BC7], wash: 0xFAEFF4),
        SeasonTheme(id: "memorialday", name: "Memorial Day", symbols: ["star.fill", "flag.fill", "heart"], colors: [0x2C4A7A, 0xB53A3A], wash: 0xEEF1F7),
        SeasonTheme(id: "fathersday", name: "Father's Day", symbols: ["star.fill", "trophy.fill", "heart.fill"], colors: [0x2F5D8C, 0x5E8F6B], wash: 0xEDF2F7),
        SeasonTheme(id: "juneteenth", name: "Juneteenth", symbols: ["star.fill", "sparkles", "sun.max.fill"], colors: [0xB53A3A, 0x2C4A7A, 0xD9A621], wash: 0xF6EFEA),
        SeasonTheme(id: "july4", name: "Fourth of July", symbols: ["star.fill", "sparkles", "flag.fill"], colors: [0xB53A3A, 0x2C4A7A], wash: 0xF1F2F8),
        SeasonTheme(id: "halloween", name: "Halloween", symbols: ["moon.stars.fill", "cloud.moon.fill", "sparkles"], colors: [0x6B4BA1, 0xD9822B], wash: 0xF3EEF8),
        SeasonTheme(id: "diadelosmuertos", name: "Día de los Muertos", symbols: ["camera.macro", "flame.fill", "heart.fill"], colors: [0xE08A1E, 0xC2417B, 0x6B4BA1], wash: 0xFDF1E3),
        SeasonTheme(id: "thanksgiving", name: "Thanksgiving", symbols: ["leaf.fill", "fork.knife", "heart.fill"], colors: [0xB8632A, 0x8A5A3C, 0xC9952B], wash: 0xF8EEE4),
        SeasonTheme(id: "hanukkah", name: "Hanukkah", symbols: ["star.fill", "flame.fill", "sparkles"], colors: [0x2F5FA8, 0x8FA9CF, 0xC9A227], wash: 0xEDF2FA),
        SeasonTheme(id: "christmas", name: "Christmas", symbols: ["gift.fill", "snowflake", "star.fill"], colors: [0xB53A3A, 0x2E7D4F, 0xC9A227], wash: 0xF4F1EC),
        SeasonTheme(id: "kwanzaa", name: "Kwanzaa", symbols: ["flame.fill", "star.fill", "heart.fill"], colors: [0xB53A3A, 0x2E7D4F, 0x333333], wash: 0xF3F0EA),
        SeasonTheme(id: "diwali", name: "Diwali", symbols: ["flame.fill", "sparkles", "star.fill"], colors: [0xD9A621, 0xC2417B, 0xE08A1E], wash: 0xFCF3E2),
    ]

    static var seasons: [SeasonTheme] { [winter, spring, summer, fall] }
    static var all: [SeasonTheme] { seasons + holidays }
    static func theme(_ id: String) -> SeasonTheme? { all.first { $0.id == id } }

    // MARK: Which theme is on today

    static func automatic(on date: Date = Date()) -> SeasonTheme {
        let cal = Calendar(identifier: .gregorian)
        let y = cal.component(.year, from: date)
        let day = cal.startOfDay(for: date)
        func d(_ m: Int, _ dd: Int, _ year: Int = y) -> Date { cal.date(from: DateComponents(year: year, month: m, day: dd))! }
        func within(_ start: Date, _ end: Date) -> Bool { day >= cal.startOfDay(for: start) && day <= cal.startOfDay(for: end) }
        func plus(_ base: Date, _ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: base)! }
        func nth(_ weekday: Int, _ n: Int, month: Int) -> Date {
            cal.date(from: DateComponents(year: y, month: month, weekday: weekday, weekdayOrdinal: n))!
        }
        func lastMonday(_ month: Int) -> Date {
            var day = cal.date(from: DateComponents(year: y, month: month + 1, day: 1))!
            repeat { day = cal.date(byAdding: .day, value: -1, to: day)! } while cal.component(.weekday, from: day) != 2
            return day
        }

        var windows: [(String, Date, Date)] = [
            ("newyear", d(12, 31, y - 1), d(1, 2)), ("newyear", d(12, 31), d(12, 31)),
            ("valentines", d(2, 10), d(2, 14)),
            ("stpatricks", d(3, 14), d(3, 17)),
            ("cincodemayo", d(5, 3), d(5, 5)),
            ("juneteenth", d(6, 17), d(6, 19)),
            ("july4", d(7, 1), d(7, 4)),
            ("halloween", d(10, 24), d(10, 31)),
            ("diadelosmuertos", d(11, 1), d(11, 2)),
            ("christmas", d(12, 20), d(12, 25)),
            ("kwanzaa", d(12, 26), d(12, 30)),
        ]
        let easter = easterSunday(y, cal)
        windows.append(("easter", plus(easter, -3), easter))
        let mothers = nth(1, 2, month: 5)
        windows.append(("mothersday", plus(mothers, -3), mothers))
        let memorial = lastMonday(5)
        windows.append(("memorialday", plus(memorial, -2), memorial))
        let fathers = nth(1, 3, month: 6)
        windows.append(("fathersday", plus(fathers, -3), fathers))
        let thanks = nth(5, 4, month: 11)
        windows.append(("thanksgiving", plus(thanks, -3), plus(thanks, 1)))
        // Lunar calendar holidays, listed through 2030.
        let lunar: [Int: (Int, Int)] = [2026: (2, 17), 2027: (2, 6), 2028: (1, 26), 2029: (2, 13), 2030: (2, 3)]
        if let l = lunar[y] { let base = d(l.0, l.1); windows.append(("lunarnewyear", plus(base, -1), plus(base, 3))) }
        let hanukkah: [Int: (Int, Int)] = [2026: (12, 4), 2027: (12, 24), 2028: (12, 12), 2029: (12, 1), 2030: (12, 20)]
        if let h = hanukkah[y] { let base = d(h.0, h.1); windows.append(("hanukkah", base, plus(base, 7))) }
        let diwali: [Int: (Int, Int)] = [2026: (11, 8), 2027: (10, 29), 2028: (10, 17), 2029: (11, 5), 2030: (10, 26)]
        if let w = diwali[y] { let base = d(w.0, w.1); windows.append(("diwali", plus(base, -2), plus(base, 1))) }

        // The shortest matching window wins, so a one-day holiday beats a week-long one.
        let hits = windows.filter { within($0.1, $0.2) }
            .sorted { $0.2.timeIntervalSince($0.1) < $1.2.timeIntervalSince($1.1) }
        if let hit = hits.first, let t = theme(hit.0) { return t }

        switch cal.component(.month, from: date) {
        case 3, 4, 5: return spring
        case 6, 7, 8: return summer
        case 9, 10, 11: return fall
        default: return winter
        }
    }

    /// Western Easter (Anonymous Gregorian algorithm).
    static func easterSunday(_ y: Int, _ cal: Calendar) -> Date {
        let a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4
        let f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31, day = ((h + l - 7 * m + 114) % 31) + 1
        return cal.date(from: DateComponents(year: y, month: month, day: day))!
    }
}

/// Her theme choice, saved on the phone.
@Observable
final class ThemeSettings {
    static let shared = ThemeSettings()

    enum Mode: String { case automatic, pinned, photo, off }

    var mode: Mode { didSet { save() } }
    var pinnedID: String { didSet { save() } }
    /// Bumped when she picks a new photo so views reload it.
    var photoVersion = 0

    private init() {
        let d = UserDefaults.standard
        mode = Mode(rawValue: d.string(forKey: "themeMode") ?? "") ?? .automatic
        pinnedID = d.string(forKey: "themePinned") ?? "spring"
    }

    private func save() {
        UserDefaults.standard.set(mode.rawValue, forKey: "themeMode")
        UserDefaults.standard.set(pinnedID, forKey: "themePinned")
    }

    var current: SeasonTheme? {
        switch mode {
        case .automatic: return ThemeCatalog.automatic()
        case .pinned: return ThemeCatalog.theme(pinnedID) ?? ThemeCatalog.automatic()
        case .photo, .off: return nil
        }
    }

    static var photoURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("theme-photo.jpg")
    }

    var photo: UIImage? {
        _ = photoVersion
        return UIImage(contentsOfFile: Self.photoURL.path)
    }

    func setPhoto(_ image: UIImage) {
        let maxSide: CGFloat = 1400
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        if let data = resized.jpegData(compressionQuality: 0.85) {
            try? data.write(to: Self.photoURL, options: .completeFileProtection)
            photoVersion += 1
            mode = .photo
        }
    }
}

/// The themed band at the top of Today: seasonal artwork, her photo, or nothing.
struct ThemeBanner: View {
    var title: String
    var subtitle: String
    private let settings = ThemeSettings.shared

    var body: some View {
        let theme = settings.current
        let photo = settings.mode == .photo ? settings.photo : nil
        ZStack(alignment: .bottomLeading) {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 120).clipped()
                    .overlay(Color.black.opacity(0.38))
            } else if let theme {
                theme.washColor
                ThemeArtwork(theme: theme).allowsHitTesting(false)
            } else {
                Color.card
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.bold))
                Text(subtitle).font(.subheadline.weight(.medium)).opacity(0.8)
            }
            .foregroundStyle(photo != nil ? Color.white : Color.primary)
            .padding(16)
        }
        .frame(height: 120)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Symbols placed at fixed spots on the right side, so text on the left stays readable.
struct ThemeArtwork: View {
    let theme: SeasonTheme
    private let spots: [(x: CGFloat, y: CGFloat, size: CGFloat, angle: Double)] = [
        (0.62, 0.22, 26, -12), (0.78, 0.55, 40, 8), (0.93, 0.2, 22, 16), (0.88, 0.85, 20, -6),
        (0.70, 0.82, 18, 20), (0.55, 0.62, 16, -18), (0.97, 0.55, 14, 0),
    ]

    var body: some View {
        GeometryReader { geo in
            ForEach(Array(spots.enumerated()), id: \.offset) { i, spot in
                Image(systemName: theme.symbols[i % theme.symbols.count])
                    .font(.system(size: spot.size, weight: .semibold))
                    .foregroundStyle(theme.decoration(i).opacity(0.85))
                    .rotationEffect(.degrees(spot.angle))
                    .position(x: geo.size.width * spot.x, y: geo.size.height * spot.y)
            }
        }
        .accessibilityHidden(true)
    }
}

/// More › Theme and colors.
struct ThemeSettingsView: View {
    @Bindable private var appearance = AppAppearance.shared
    @Bindable private var theme = ThemeSettings.shared
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotos = false

    var body: some View {
        List {
            Section {
                ThemeBanner(title: "Today", subtitle: theme.mode == .photo ? "Your photo" : theme.current?.name ?? "No theme")
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                    ForEach(AccentChoice.allCases) { choice in
                        Button { appearance.accent = choice; Haptics.tap() } label: {
                            VStack(spacing: 6) {
                                Circle().fill(choice.color).frame(width: 44, height: 44)
                                    .overlay {
                                        if appearance.accent == choice {
                                            Image(systemName: "checkmark").font(.headline.weight(.bold)).foregroundStyle(.white)
                                        }
                                    }
                                Text(choice.label).font(.caption2).foregroundStyle(.primary).lineLimit(2).multilineTextAlignment(.center)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.label)
                        .accessibilityAddTraits(appearance.accent == choice ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
            } header: {
                Text("Main color")
            } footer: {
                Text("Changes buttons and highlights everywhere. Your theme stays the same.")
            }

            Section {
                Picker("Theme", selection: $theme.mode) {
                    Text("Change with seasons and holidays").tag(ThemeSettings.Mode.automatic)
                    Text("Keep one theme").tag(ThemeSettings.Mode.pinned)
                    Text("My own photo").tag(ThemeSettings.Mode.photo)
                    Text("No theme").tag(ThemeSettings.Mode.off)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Theme")
            } footer: {
                if theme.mode == .automatic {
                    Text("Today: \(ThemeCatalog.automatic().name). Holidays take over for a few days, then it goes back to the season.")
                }
            }

            if theme.mode == .pinned {
                Section("Pick a theme") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(ThemeCatalog.all) { t in
                            Button { theme.pinnedID = t.id; Haptics.tap() } label: {
                                ZStack(alignment: .bottomLeading) {
                                    t.washColor
                                    ThemeArtwork(theme: t)
                                    Text(t.name).font(.caption.weight(.semibold)).foregroundStyle(.primary).padding(8)
                                }
                                .frame(height: 70)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(theme.pinnedID == t.id ? Color.brand : .clear, lineWidth: 3))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(t.name)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            if theme.mode == .photo {
                Section {
                    Button { showPhotos = true } label: {
                        Label(theme.photo == nil ? "Choose a photo" : "Choose a different photo", systemImage: "photo.on.rectangle")
                    }
                } footer: {
                    Text("Your photo stays on this iPhone. It's darkened a little so text on top is easy to read.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Theme and colors")
        .photosPicker(isPresented: $showPhotos, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    theme.setPhoto(img)
                }
                photoItem = nil
            }
        }
    }
}
