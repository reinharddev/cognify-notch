import AppKit
import Carbon.HIToolbox
import NotchDock
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Bahasa

/// Bahasa tampilan notch. Default Bahasa Indonesia; bahasa Inggris dipilih di jendela Pengaturan
/// app mandiri. Notch di dalam Cognify selalu Bahasa Indonesia (seperti Cognify).
enum Lang {
    /// Cognify Notch hanya berbahasa Inggris (keputusan pemilik, 2026-11-26). Pasangan `L(id, en)` lama masih ada di kode.
    static let english = true
}

/// Teks sesuai bahasa yang dipilih: `L("Simpan", "Save")`.
func L(_ id: String, _ en: String) -> String { Lang.english ? en : id }

// MARK: - Pengaturan app mandiri

/// Pengaturan app mandiri "Cognify Notch" (UserDefaults Mac ini). Di dalam Cognify dipakai
/// nilai default, kecuali fitur yang dikirim Cognify lewat stdin.
@MainActor
final class Preferences: ObservableObject {
    enum HotKeyChoice: String, CaseIterable, Identifiable {
        case ctrlOptN, ctrlOptSpace, optSpace, cmdShiftN

        var id: String { rawValue }

        var label: String {
            switch self {
            case .ctrlOptN: return "⌃⌥N"
            case .ctrlOptSpace: return "⌃⌥Space"
            case .optSpace: return "⌥Space"
            case .cmdShiftN: return "⇧⌘N"
            }
        }

        var keyCode: Int {
            switch self {
            case .ctrlOptN, .cmdShiftN: return kVK_ANSI_N
            case .ctrlOptSpace, .optSpace: return kVK_Space
            }
        }

        var modifiers: Int {
            switch self {
            case .ctrlOptN, .ctrlOptSpace: return controlKey | optionKey
            case .optSpace: return optionKey
            case .cmdShiftN: return cmdKey | shiftKey
            }
        }
    }


    /// Jeda sebelum notch terbuka saat kursor diarahkan ke sana (detik).
    @Published var hoverDelay: Double { didSet { save("prefs.hoverDelay", hoverDelay) } }
    /// Jeda sebelum notch menutup setelah kursor pergi (detik).
    @Published var closeDelay: Double { didSet { save("prefs.closeDelay", closeDelay) } }
    /// Ukuran panel terbuka: 1 = normal, 1.12 = besar.
    /// Kelengkungan sudut bawah notch saat terbuka (pt).
    @Published var roundness: Double { didSet { save("prefs.roundness", roundness) } }
    /// Warna equalizer sebagai hex "#rrggbb"; kosong = warna aksen bawaan.
    /// Warna equalizer otomatis dari sampul lagu.
    @Published var equalizerAuto: Bool { didSet { save("prefs.equalizerAuto", equalizerAuto); EqualizerStyle.shared.auto = equalizerAuto } }
    @Published var equalizerHex: String {
        didSet { save("prefs.equalizerHex", equalizerHex); EqualizerStyle.shared.color = Color(hex: equalizerHex) }
    }
    /// Warna aksen sebagai hex "#rrggbb"; kosong = ungu bawaan. Dipakai tab terpilih, tombol, progres, dan equalizer bawaan.
    @Published var accentHex: String {
        didSet { save("prefs.accentHex", accentHex); AccentStyle.color = Color(hex: accentHex) }
    }
    /// Warna lirik (hex): baris aktif dan baris yang belum/sudah lewat; kosong = putih bawaan.
    /// Warna lirik otomatis dari sampul lagu.
    @Published var lyricAuto: Bool { didSet { save("prefs.lyricAuto", lyricAuto); LyricStyle.shared.auto = lyricAuto } }
    @Published var clipboardUnlimited: Bool { didSet { save("prefs.clipboardUnlimited", clipboardUnlimited) } }
    @Published var clipboardLimit: Int { didSet { save("prefs.clipboardLimit", clipboardLimit) } }
    @Published var lyricActiveHex: String {
        didSet { save("prefs.lyricActiveHex", lyricActiveHex); LyricStyle.shared.active = Color(hex: lyricActiveHex) }
    }
    @Published var lyricIdleHex: String {
        didSet { save("prefs.lyricIdleHex", lyricIdleHex); LyricStyle.shared.idle = Color(hex: lyricIdleHex) }
    }
    /// Tema panel terbuka: gelap (bawaan) atau Liquid Glass.
    @Published var theme: NotchTheme { didSet { save("prefs.theme", theme.rawValue) } }
    /// macOS 26 memakai material sistem; versi lama memakai fallback ringan.
    var activeTheme: NotchTheme { theme }
    /// Liquid Glass: false = pengaturan bawaan, true = atur sendiri (bening↔berwarna, warna, distorsi).
    @Published var glassCustom: Bool { didSet { save("prefs.glassCustom", glassCustom) } }
    @Published var glassTint: Double { didSet { save("prefs.glassTint", glassTint) } }
    @Published var glassTintHex: String { didSet { save("prefs.glassTintHex", glassTintHex) } }
    @Published var glassDistortion: Double { didSet { save("prefs.glassDistortion", glassDistortion) } }
    /// Nilai yang dipakai permukaan kaca: bawaan atau pilihan user.
    var glassTintValue: Double { glassCustom ? glassTint : 0.3 }
    var glassDistortionValue: Double { glassCustom ? glassDistortion : 0.5 }
    var glassColor: Color { glassCustom ? (Color(hex: glassTintHex) ?? .black) : .black }
    /// Latar kustom panel (tidak dipakai bila tema Liquid Glass aktif). Lihat Background.swift.
    @Published var bgMode: BackgroundMode { didSet { save("prefs.bgMode", bgMode.rawValue) } }
    @Published var bgColorHex: String { didSet { save("prefs.bgColorHex", bgColorHex) } }
    @Published var bgColor2Hex: String { didSet { save("prefs.bgColor2Hex", bgColor2Hex) } }
    @Published var bgAngle: Double { didSet { save("prefs.bgAngle", bgAngle) } }
    /// Nama berkas gambar latar di folder data app (bukan jalur asli).
    @Published var bgImageName: String { didSet { save("prefs.bgImageName", bgImageName) } }
    @Published var bgDim: Double { didSet { save("prefs.bgDim", bgDim) } }
    @Published var bgBlur: Double { didSet { save("prefs.bgBlur", bgBlur) } }
    /// Notch diam (tertutup) ikut tema: warna, gradien, atau gambar yang dipilih dipakai juga di notch diam, bukan hanya panel terbuka.
    /// Di Mac berponi poni fisik tetap hitam, jadi latar terlihat di sisi kiri dan kanannya.
    @Published var idleThemed: Bool { didSet { save("prefs.idleThemed", idleThemed) } }
    /// Pendar warna aksen di sekitar notch tertutup saat ada kegiatan.
    @Published var idleGlow: Bool { didSet { save("prefs.idleGlow", idleGlow) } }
    /// Dock melayang (taskbar kustom). Mati sampai pengguna menyalakannya; lihat Dock.swift.
    @Published var dockEnabled: Bool { didSet { save("prefs.dockEnabled", dockEnabled) } }
    @Published var dockClock: Bool { didSet { save("prefs.dockClock", dockClock) } }
    @Published var dockIconSize: Double { didSet { save("prefs.dockIconSize", dockIconSize) } }
    @Published var dockMargin: Double { didSet { save("prefs.dockMargin", dockMargin) } }
    /// Kebulatan dock, 0 sampai 100; semua radius di dalamnya turunan dari ini (dockRadii).
    /// Pembesaran ikon saat kursor lewat, 0 (mati) sampai 100 (2,2 kali); lihat DockMagnify.
    @Published var dockMagnify: Double { didSet { save("prefs.dockMagnify", dockMagnify) } }
    @Published var dockRound: Double { didSet { save("prefs.dockRound", dockRound) } }
    /// Latar dock sendiri: ikut notch, kaca, warna, atau gradien (warna teks menyesuaikan, lihat DockInk).
    @Published var dockBg: DockBackground { didSet { save("prefs.dockBg", dockBg.rawValue) } }
    @Published var dockBgColorHex: String { didSet { save("prefs.dockBgColorHex", dockBgColorHex) } }
    @Published var dockBgColor2Hex: String { didSet { save("prefs.dockBgColor2Hex", dockBgColor2Hex) } }
    /// Widget di dock, dari kiri ke kanan (lihat DockModule).
    @Published var dockModules: [DockModule] { didSet { save("prefs.dockModules", dockModules.map(\.rawValue)) } }
    @Published var dockLinks: [DockLink] { didSet { save("prefs.dockLinks", (try? JSONEncoder().encode(dockLinks)) ?? Data()) } }
    @Published var dockPins: [DockPin] { didSet { save("prefs.dockPins", (try? JSONEncoder().encode(dockPins)) ?? Data()) } }
    /// Latar kustom dipakai bila dipilih dan tema kaca tidak aktif.
    var customBackgroundActive: Bool { bgMode != .none && theme != .glass }

    func applyPreset(_ preset: ThemePreset) {
        accentHex = preset.accent
        AccentStyle.color = Color(hex: preset.accent)
        bgMode = preset.mode
        bgColorHex = preset.color1
        bgColor2Hex = preset.color2
        bgAngle = preset.angle
        if theme == .glass { theme = .dark }
    }

    func chooseBackgroundImage(_ url: URL) -> Bool {
        guard let name = BackgroundStore.importImage(from: url) else { return false }
        let old = bgImageName
        bgImageName = name
        bgMode = .image
        if old != name { BackgroundStore.clear(old) }
        return true
    }
    /// Sembunyikan notch saat tidak dipakai.
    /// Pakai bentuk melayang juga di Mac yang punya notch fisik.
    @Published var floatOnNotch: Bool { didSet { save("prefs.floatOnNotch", floatOnNotch) } }
    /// Geseran notch melayang dari tengah-atas layar (titik): kanan positif, ke bawah positif.
    /// Lirik di baris kedua di bawah notch (bawaan mati).
    @Published var lyricsBelow: Bool { didSet { save("prefs.lyricsBelow", lyricsBelow) } }
    @Published var floatDX: Double { didSet { save("prefs.floatDX", floatDX) } }
    @Published var floatDY: Double { didSet { save("prefs.floatDY", floatDY) } }
    @Published var autoHide: Bool { didSet { save("prefs.autoHide", autoHide) } }
    /// Pengali ukuran notch saat diam/tertutup (0.6 sampai 1.5). Di Mac ber-notch tidak bisa lebih kecil dari notch fisik.
    @Published var idleScale: Double { didSet { save("prefs.idleScale", idleScale) } }
    @Published var scale: Double { didSet { save("prefs.scale", scale) } }
    /// Bundle id app yang notifikasinya diteruskan ke notch.
    @Published var notifyApps: [String] { didSet { save("prefs.notifyApps", notifyApps) } }
    @Published var hotKey: HotKeyChoice { didSet { save("prefs.hotKey", hotKey.rawValue) } }
    enum Display: String, CaseIterable, Identifiable {
        case notch, main, active
        var id: String { rawValue }
        var label: String {
            switch self {
            case .notch: return L("Layar dengan notch", "Screen with the notch")
            case .main: return L("Layar utama (menu bar)", "Main screen (menu bar)")
            case .active: return L("Layar yang lagi dipakai", "Screen you're on")
            }
        }
    }

    /// Bentuk notch yang sedang diam di Mac tanpa notch: kepala bulat yang melayang, atau tab hitam yang menempel di tepi atas (seperti di Windows).
    /// Tiga gaya: menempel di tepi atas, kapsul melayang, atau wajah bulat melayang.
    enum FloatingStyle: String, CaseIterable, Identifiable {
        case attached, pill, head
        var id: String { rawValue }
        var label: String {
            switch self {
            case .attached: return "Notch"
            case .pill: return L("Kapsul melayang", "Floating pill")
            case .head: return L("Wajah melayang", "Floating face")
            }
        }
        var hint: String {
            switch self {
            case .attached: return "Stays at the top"
            case .pill: return "Drag anywhere"
            case .head: return "Smallest"
            }
        }
    }

    /// Notch dibuka dengan klik, bukan saat kursor diarahkan.
    @Published var openOnClick: Bool { didSet { save("prefs.openOnClick", openOnClick) } }
    /// Hanya berlaku di Mac tanpa notch.
    @Published var floatingStyle: FloatingStyle { didSet { save("prefs.floatingStyle", floatingStyle.rawValue) } }
    /// Lebar gaya Notch di layar tanpa poni (84 selebar kapsul).
    @Published var notchWidth: Double { didSet { save("prefs.notchWidth", notchWidth) } }

    /// Gaya yang sedang terlihat: di Mac berponi, selama tidak melayang yang tampil selalu Notch.
    func style(physicalNotch: Bool) -> FloatingStyle { physicalNotch && !floatOnNotch ? .attached : floatingStyle }

    func setStyle(_ style: FloatingStyle) {
        floatingStyle = style
        floatOnNotch = style != .attached
    }
    /// Layar tempat notch tampil (penting saat memakai monitor tambahan).
    @Published var display: Display { didSet { save("prefs.display", display.rawValue) } }
    /// Kota untuk cuaca di header (dikirim ke Open-Meteo bila fitur cuaca nyala).
    @Published var weatherCity: String { didSet { save("prefs.weatherCity", weatherCity) } }
    /// "lat,lon" hasil Deteksi lokasi; kosong = pakai nama kota.
    @Published var weatherCoords: String { didSet { save("prefs.weatherCoords", weatherCoords) } }

    /// Wajah teman kecil: cara memilih ekspresi, ekspresi tetap, berkedip, dan ekspresi pilihan per keadaan/kejadian.
    @Published var companionMode: CompanionMode { didSet { save("prefs.companionMode", companionMode.rawValue) } }
    @Published var companionFixed: Emotion { didSet { save("prefs.companionFixed", companionFixed.rawValue) } }
    @Published var companionBlink: Bool { didSet { save("prefs.companionBlink", companionBlink) } }
    /// Mata dan kepala menoleh mengikuti kursor (mode notch dan kepala melayang).
    @Published var companionFollow: Bool { didSet { save("prefs.companionFollow", companionFollow) } }
    @Published var companionMap: [String: String] { didSet { save("prefs.companionMap", companionMap) } }

    var companionConfig: CompanionConfig {
        CompanionConfig(mode: companionMode, fixed: companionFixed, blink: companionBlink, map: companionMap)
    }

    /// Urutan tab (rawValue `NotchModel.Tab`).
    /// Tab yang tampil saat notch dibuka; kosong = tab terakhir.
    @Published var startTab: String { didSet { save("prefs.startTab", startTab) } }
    @Published var tabOrder: [String] { didSet { save("prefs.tabOrder", tabOrder) } }

    private let defaults: UserDefaults?

    /// `persist: false` (di dalam Cognify / snapshot): nilai default, tidak disimpan.
    init(persist: Bool) {
        let d = persist ? UserDefaults.standard : nil
        defaults = d
        hoverDelay = d?.object(forKey: "prefs.hoverDelay") as? Double ?? 0.09
        closeDelay = d?.object(forKey: "prefs.closeDelay") as? Double ?? 0.35
        roundness = d?.object(forKey: "prefs.roundness") as? Double ?? 24
        equalizerAuto = d?.object(forKey: "prefs.equalizerAuto") as? Bool ?? false
        equalizerHex = d?.string(forKey: "prefs.equalizerHex") ?? ""
        accentHex = d?.string(forKey: "prefs.accentHex") ?? ""
        theme = (d?.string(forKey: "prefs.theme")).flatMap(NotchTheme.init) ?? .dark
        glassCustom = d?.object(forKey: "prefs.glassCustom") as? Bool ?? false
        glassTint = d?.object(forKey: "prefs.glassTint") as? Double ?? 0.3
        glassTintHex = d?.string(forKey: "prefs.glassTintHex") ?? ""
        glassDistortion = d?.object(forKey: "prefs.glassDistortion") as? Double ?? 0.5
        bgMode = (d?.string(forKey: "prefs.bgMode")).flatMap(BackgroundMode.init) ?? .none
        bgColorHex = d?.string(forKey: "prefs.bgColorHex") ?? "#1b1b22"
        bgColor2Hex = d?.string(forKey: "prefs.bgColor2Hex") ?? "#3a2a6a"
        bgAngle = d?.object(forKey: "prefs.bgAngle") as? Double ?? 135
        bgImageName = d?.string(forKey: "prefs.bgImageName") ?? ""
        bgDim = d?.object(forKey: "prefs.bgDim") as? Double ?? 0.35
        bgBlur = d?.object(forKey: "prefs.bgBlur") as? Double ?? 0
        lyricAuto = d?.object(forKey: "prefs.lyricAuto") as? Bool ?? false
        clipboardUnlimited = d?.object(forKey: "prefs.clipboardUnlimited") as? Bool ?? true
        clipboardLimit = max(1, min(100_000, d?.object(forKey: "prefs.clipboardLimit") as? Int ?? 40))
        lyricActiveHex = d?.string(forKey: "prefs.lyricActiveHex") ?? ""
        lyricIdleHex = d?.string(forKey: "prefs.lyricIdleHex") ?? ""
        idleThemed = d?.object(forKey: "prefs.idleThemed") as? Bool ?? true
        idleGlow = d?.bool(forKey: "prefs.idleGlow") ?? false
        dockEnabled = d?.bool(forKey: "prefs.dockEnabled") ?? false
        dockClock = d?.object(forKey: "prefs.dockClock") as? Bool ?? true
        dockIconSize = min(Double(DockMetrics.iconMax), max(Double(DockMetrics.iconMin), d?.object(forKey: "prefs.dockIconSize") as? Double ?? 40))
        dockMargin = min(48, max(0, d?.object(forKey: "prefs.dockMargin") as? Double ?? 10))
        dockMagnify = min(100, max(0, d?.object(forKey: "prefs.dockMagnify") as? Double ?? 65))
        dockRound = min(100, max(0, d?.object(forKey: "prefs.dockRound") as? Double ?? 100))
        dockBg = (d?.string(forKey: "prefs.dockBg")).flatMap(DockBackground.init) ?? .follow
        dockBgColorHex = d?.string(forKey: "prefs.dockBgColorHex") ?? "#1c1b29"
        dockBgColor2Hex = d?.string(forKey: "prefs.dockBgColor2Hex") ?? "#3b2a86"
        dockModules = DockModule.clean(d?.stringArray(forKey: "prefs.dockModules") ?? [])
        dockLinks = DockLinks.clean((d?.data(forKey: "prefs.dockLinks")).flatMap { try? JSONDecoder().decode([DockLink].self, from: $0) } ?? [])
        dockPins = DockApps.cleanPins((d?.data(forKey: "prefs.dockPins")).flatMap { try? JSONDecoder().decode([DockPin].self, from: $0) } ?? [])
        floatOnNotch = d?.bool(forKey: "prefs.floatOnNotch") ?? false
        lyricsBelow = d?.bool(forKey: "prefs.lyricsBelow") ?? false
        floatDX = d?.object(forKey: "prefs.floatDX") as? Double ?? 0
        floatDY = d?.object(forKey: "prefs.floatDY") as? Double ?? 0
        autoHide = d?.bool(forKey: "prefs.autoHide") ?? false
        idleScale = min(1.5, max(0.6, d?.object(forKey: "prefs.idleScale") as? Double ?? 1))
        scale = d?.object(forKey: "prefs.scale") as? Double ?? 1
        hotKey = (d?.string(forKey: "prefs.hotKey")).flatMap(HotKeyChoice.init) ?? .ctrlOptN
        notifyApps = d?.stringArray(forKey: "prefs.notifyApps") ?? ["net.whatsapp.WhatsApp", "com.hnc.Discord"]
        startTab = d?.string(forKey: "prefs.startTab") ?? ""
        tabOrder = d?.stringArray(forKey: "prefs.tabOrder") ?? NotchModel.Tab.allCases.map(\.rawValue)
        openOnClick = d?.bool(forKey: "prefs.openOnClick") ?? false
        display = (d?.string(forKey: "prefs.display")).flatMap(Display.init) ?? .notch
        // Dulu "menempel" yang diseret turun berbentuk kapsul; sekarang itu gaya tersendiri.
        let storedStyle = (d?.string(forKey: "prefs.floatingStyle")).flatMap(FloatingStyle.init) ?? .head
        floatingStyle = storedStyle == .attached && (d?.double(forKey: "prefs.floatDY") ?? 0) > 0.5 ? .pill : storedStyle
        notchWidth = min(220, max(84, d?.object(forKey: "prefs.notchWidth") as? Double ?? 116))
        weatherCity = d?.string(forKey: "prefs.weatherCity") ?? ""
        weatherCoords = d?.string(forKey: "prefs.weatherCoords") ?? ""
        companionMode = (d?.string(forKey: "prefs.companionMode")).flatMap(CompanionMode.init) ?? .dynamic
        companionFixed = (d?.string(forKey: "prefs.companionFixed")).flatMap(Emotion.init) ?? .happy
        companionBlink = d?.object(forKey: "prefs.companionBlink") as? Bool ?? true
        companionFollow = d?.object(forKey: "prefs.companionFollow") as? Bool ?? true
        companionMap = d?.dictionary(forKey: "prefs.companionMap") as? [String: String] ?? [:]
        if d != nil {
            EqualizerStyle.shared.auto = equalizerAuto; EqualizerStyle.shared.color = Color(hex: equalizerHex); AccentStyle.color = Color(hex: accentHex)
            LyricStyle.shared.auto = lyricAuto; LyricStyle.shared.active = Color(hex: lyricActiveHex); LyricStyle.shared.idle = Color(hex: lyricIdleHex)
        }
    }

    private func save(_ key: String, _ value: Any) { defaults?.set(value, forKey: key) }

    /// Tab dalam urutan pilihan user; tab baru (belum ada di urutan tersimpan) di belakang.
    func ordered(_ tabs: [NotchModel.Tab]) -> [NotchModel.Tab] {
        tabs.sorted { (tabOrder.firstIndex(of: $0.rawValue) ?? 99) < (tabOrder.firstIndex(of: $1.rawValue) ?? 99) }
    }

    /// Pindahkan `tab` ke tempat `target` (hasil menyeret).
    func move(_ tab: NotchModel.Tab, onto target: NotchModel.Tab) {
        var order = ordered(NotchModel.Tab.allCases).map(\.rawValue)
        guard tab != target, let from = order.firstIndex(of: tab.rawValue), let to = order.firstIndex(of: target.rawValue) else { return }
        order.insert(order.remove(at: from), at: to)
        tabOrder = order
    }

    func move(_ tab: NotchModel.Tab, by offset: Int) {
        var order = ordered(NotchModel.Tab.allCases).map(\.rawValue)
        guard let index = order.firstIndex(of: tab.rawValue), order.indices.contains(index + offset) else { return }
        order.swapAt(index, index + offset)
        tabOrder = order
    }
}

// MARK: - Fitur yang bisa dinyalakan/dimatikan (app mandiri)

struct FeatureToggle: Identifiable {
    let key: WritableKeyPath<NotchModel.Features, Bool>
    let defaultsKey: String
    let title: () -> String
    let hint: () -> String

    var id: String { defaultsKey }

    static let all: [FeatureToggle] = [
        FeatureToggle(key: \.media, defaultsKey: "feature.media",
                      title: { L("Lagu & video yang diputar", "Now playing") },
                      hint: { L("Geser dua jari di notch buat ganti lagu.", "Swipe the notch with two fingers to skip tracks.") }),
        FeatureToggle(key: \.spectrum, defaultsKey: "feature.spectrum",
                      title: { L("Equalizer ikut suara", "Equalizer moves with the sound") },
                      hint: { L("Suaranya cuma dipakai buat tinggi batang, tidak direkam.", "Sound only moves the bars. Nothing is recorded.") }),
        FeatureToggle(key: \.calendar, defaultsKey: "feature.calendar",
                      title: { L("Agenda Kalender & Pengingat", "Calendar & Reminders agenda") },
                      hint: { L("Lihat acara Kalender dan Pengingat berjadwal, plus tombol Gabung buat rapat Zoom, Meet, dan Teams.", "See Calendar events and scheduled Reminders, with a Join button for Zoom, Meet, and Teams.") }),
        FeatureToggle(key: \.camera, defaultsKey: "feature.camera",
                      title: { L("Kamera", "Camera") },
                      hint: { L("Kamera cuma nyala selama tab Kamera dibuka.", "The camera is only on while the Camera tab is open.") }),
        FeatureToggle(key: \.micTest, defaultsKey: "feature.micTest",
                      title: { "Test mic" },
                      hint: { "Check your microphone on the Camera & Mic page. Nothing is saved." }),
        FeatureToggle(key: \.shortcuts, defaultsKey: "feature.shortcuts",
                      title: { L("Pintasan", "Shortcuts") },
                      hint: { L("Jalankan Siri Shortcuts sekali klik.", "Run Siri Shortcuts in one click.") }),
        FeatureToggle(key: \.clipboard, defaultsKey: "feature.clipboard",
                      title: { L("Riwayat clipboard", "Clipboard history") },
                      hint: { L("Cuma disimpan di Mac ini. Isi dari pengelola kata sandi dilewati.", "Stays on this Mac. Anything from password managers is skipped.") }),
        FeatureToggle(key: \.voice, defaultsKey: "feature.voice",
                      title: { L("Suara jadi catatan", "Voice notes") },
                      hint: { L("Diubah jadi teks langsung di Mac ini, tidak dikirim ke internet.", "Turned into text on this Mac. Nothing goes online.") }),
        FeatureToggle(key: \.hud, defaultsKey: "feature.hud",
                      title: { L("Volume & kecerahan", "Volume & brightness") },
                      hint: { L("Perubahannya muncul di notch.", "See changes right in the notch.") }),
        FeatureToggle(key: \.power, defaultsKey: "feature.power",
                      title: { L("Baterai & charger", "Battery & charger") },
                      hint: { L("Kabar saat charger dicolok atau dicabut, dan baterai tinggal 20% atau 10%.", "A heads-up when you plug in or unplug, and at 20% and 10% battery.") }),
        FeatureToggle(key: \.devices, defaultsKey: "feature.devices",
                      title: { L("AirPods & headphone", "AirPods & headphones") },
                      hint: { L("Nama dan sisa baterai saat tersambung.", "Name and battery level when they connect.") }),
        FeatureToggle(key: \.utilities, defaultsKey: "feature.utilities",
                      title: { L("Halaman Alat", "Tools page") },
                      hint: { L("Jaga Mac menyala, salin teks dari layar, ambil warna, bisukan mikrofon.", "Keep the Mac awake, copy text from the screen, pick a color, mute the mic.") }),
        FeatureToggle(key: \.screenshotShelf, defaultsKey: "feature.screenshotShelf",
                      title: { L("Screenshot masuk rak", "Screenshots go to the shelf") },
                      hint: { L("Screenshot baru otomatis muncul di rak. macOS meminta izin folder.", "New screenshots show up on the shelf. macOS asks for folder access.") }),
        FeatureToggle(key: \.captureAlert, defaultsKey: "feature.captureAlert",
                      title: { L("Tanda mikrofon dan kamera", "Mic and camera indicator") },
                      hint: { L("Notch memberi tahu saat ada app yang memakai mikrofon atau kamera.", "The notch shows when any app is using the mic or camera.") }),
        FeatureToggle(key: \.downloads, defaultsKey: "feature.downloads",
                      title: { L("Progres unduhan", "Download progress") },
                      hint: { L("Pantau file yang lagi diunduh ke folder Unduhan.", "Keep an eye on files downloading to your Downloads folder.") }),
        FeatureToggle(key: \.lyrics, defaultsKey: "feature.lyrics",
                      title: { L("Lirik lagu", "Synced lyrics") },
                      hint: { L("Butuh internet: judul, artis, dan durasi lagu dikirim ke LRCLIB (lrclib.net) saat halaman Musik dibuka.",
                                "Needs internet: the song's title, artist and length go to LRCLIB (lrclib.net) when you open the Music page.") }),
        FeatureToggle(key: \.water, defaultsKey: "feature.water",
                      title: { L("Pengingat minum", "Water reminder") },
                      hint: { L("Target harian, grafik per jam, dan diingatkan selama jam aktifmu.", "A daily goal, an hourly chart, and reminders during your active hours.") }),
        FeatureToggle(key: \.todo, defaultsKey: "feature.todo",
                      title: { L("Daftar tugas", "To-do list") },
                      hint: { L("Tugas lengkap dengan pengingat; tulis \"jam 7\" buat atur waktunya.", "Tasks with reminders. Type \"at 7pm\" to set the time.") }),
        FeatureToggle(key: \.companion, defaultsKey: "feature.companion",
                      title: { L("Ekspresi CogniFace di notch", "CogniFace expressions in the notch") },
                      hint: { L("CogniFace bisa berkedip, ketiduran, dan ganti ekspresi sesuai suasana. Atur di bagian Ekspresi CogniFace.", "CogniFace blinks, dozes off, and reacts to what's happening. Tweak it under CogniFace expressions.") }),
        FeatureToggle(key: \.keyboard, defaultsKey: "feature.keyboard",
                      title: { L("Caps Lock & bahasa keyboard", "Caps Lock & keyboard language") },
                      hint: { L("Kasih tahu sebentar saat Caps Lock nyala atau bahasa keyboard ganti.", "A quick heads-up when Caps Lock is on or the keyboard language changes.") }),
        FeatureToggle(key: \.network, defaultsKey: "feature.network",
                      title: { L("Internet putus & nyambung", "Connection changes") },
                      hint: { L("Kasih tahu saat internet putus atau balik lagi.", "A heads-up when you go offline or get back online.") }),
        FeatureToggle(key: \.hideFullscreen, defaultsKey: "feature.hideFullscreen",
                      title: { L("Ngumpet saat layar penuh", "Hide in full screen") },
                      hint: { L("Notch minggir kalau video, game, atau presentasi lagi layar penuh.", "Gets out of the way during full-screen videos, games and presentations.") }),
        FeatureToggle(key: \.lyricsWing, defaultsKey: "feature.lyricsWing",
                      title: { L("Lirik di notch tertutup", "Lyrics in the closed notch") },
                      hint: { L("Baris yang lagi dinyanyikan muncul di sisi kiri notch selama lagu diputar.", "The current line shows next to the notch while music plays.") }),
        FeatureToggle(key: \.clockTools, defaultsKey: "feature.clockTools",
                      title: { L("Stopwatch & hitung mundur", "Stopwatch & countdowns") },
                      hint: { L("Halaman stopwatch lengkap dengan lap dan beberapa hitung mundur sekaligus.", "A stopwatch with laps, plus several countdowns at once.") }),
        FeatureToggle(key: \.remindersSync, defaultsKey: "feature.remindersSync",
                      title: { L("Sinkron Daftar Tugas dengan Pengingat", "Sync to-dos with Reminders") },
                      hint: { L("Tugas disimpan di daftar bawaan Pengingat dan ikut iCloud ke iPhone. macOS bakal minta izin.", "Tasks go into your default Reminders list and sync to your iPhone through iCloud. macOS will ask for permission.") }),
        FeatureToggle(key: \.calculator, defaultsKey: "feature.calculator",
                      title: { L("Kalkulator di catatan cepat", "Calculator in quick note") },
                      hint: { L("Ketik 12*3, 15% dari 200, atau 5 km ke mil; hasilnya langsung keluar.", "Type 12*3, 15% of 200, or 5 km to mi and get the answer right away.") }),
        FeatureToggle(key: \.weather, defaultsKey: "feature.weather",
                      title: { L("Cuaca di header", "Weather in the header") },
                      hint: { L("Butuh internet dan nama kota (di bawah): nama kota dan koordinatnya dikirim ke Open-Meteo tiap 30 menit.", "Needs internet and a city (below): the city and its coordinates go to Open-Meteo every 30 minutes.") }),
        FeatureToggle(key: \.appNotifications, defaultsKey: "feature.appNotifications",
                      title: { L("Notifikasi app lain", "Other apps' notifications") },
                      hint: { L("Notifikasi WhatsApp, Discord, dan app pilihanmu muncul di notch. Dibaca dari Pusat Notifikasi di Mac ini, jadi perlu Akses Disk Penuh. Isinya tidak disimpan dan tidak dikirim ke mana pun.",
                                "See WhatsApp, Discord and any apps you pick right in the notch. They're read from Notification Center on this Mac, so Full Disk Access is needed. Nothing is stored or sent anywhere.") }),
        FeatureToggle(key: \.ai, defaultsKey: "feature.ai",
                      title: { L("Apple Intelligence", "Apple Intelligence") },
                      hint: { L("Model bawaan macOS, jalan di Mac ini. Hasilnya usulan yang kamu setujui dulu.", "The model built into macOS, running on this Mac. It only suggests; you decide.") }),
        FeatureToggle(key: \.aiReminders, defaultsKey: "feature.aiReminders",
                      title: { L("Usulan pengingat", "Reminder suggestions") },
                      hint: { L("Untuk catatan cepat dan tugas yang waktunya tidak terbaca, mis. \"setelah makan malam\". Perlu Daftar tugas.", "For quick notes and tasks like \"after dinner\" that the usual reader misses. Needs To-do list.") }),
        FeatureToggle(key: \.aiAlarms, defaultsKey: "feature.aiAlarms",
                      title: { L("Alarm dan timer dari kalimat", "Alarms and timers from a sentence") },
                      hint: { L("Mengisi formulirnya saja; kamu yang menyimpan. Perlu Stopwatch & hitung mundur.", "Fills in the form; you save it. Needs Stopwatch & countdowns.") }),
        FeatureToggle(key: \.aiBreakdown, defaultsKey: "feature.aiBreakdown",
                      title: { L("Pecah tugas", "Break down tasks") },
                      hint: { L("Tombol di tiap tugas yang mengusulkan langkah-langkah kecil.", "A button on each task that suggests smaller steps.") }),
        FeatureToggle(key: \.aiNotes, defaultsKey: "feature.aiNotes",
                      title: { L("Catatan dan hasil dikte", "Notes and dictation") },
                      hint: { L("Ringkas, beri judul, rapikan, jadikan checklist, atau ambil tugas. Catatan asli tidak diubah.", "Summarize, title, tidy up, make a checklist or pull out to-dos. The original note stays as it is.") }),
        FeatureToggle(key: \.aiMath, defaultsKey: "feature.aiMath",
                      title: { L("Hitungan berbentuk kalimat", "Math from a sentence") },
                      hint: { L("AI menyusun rumus, kalkulator yang menghitung. Perlu Kalkulator di catatan cepat.", "AI writes the formula, the calculator does the math. Needs Calculator in quick note.") }),
        FeatureToggle(key: \.aiEvents, defaultsKey: "feature.aiEvents",
                      title: { L("Acara kalender dari catatan", "Calendar events from notes") },
                      hint: { L("Tombol di catatan yang menyiapkan acara. Disimpan hanya setelah kamu setujui. Perlu Kalender.", "A button on a note that drafts an event. Saved only after you approve it. Needs Calendar.") }),
        FeatureToggle(key: \.aiSummary, defaultsKey: "feature.aiSummary",
                      title: { L("Ringkasan hari", "Day brief") },
                      hint: { L("Tombol di agenda yang merangkum acara dan tugas hari ini dan besok.", "A button on the agenda that sums up events and tasks for today and tomorrow.") }),
        FeatureToggle(key: \.aiFileNames, defaultsKey: "feature.aiFileNames",
                      title: { L("Usulan nama file di rak", "File name ideas on the shelf") },
                      hint: { L("Klik kanan dokumen. Isinya dibaca di Mac ini, dan nama baru dipakai setelah kamu tekan Return.", "Right-click a document. It is read on this Mac, and the new name applies when you press Return.") }),
        FeatureToggle(key: \.hotkey, defaultsKey: "feature.hotkey",
                      title: { L("Buka pakai pintasan keyboard", "Open with a keyboard shortcut") },
                      hint: { L("Tutup lagi dengan Esc atau klik di luar notch.", "Press Esc or click outside to close it.") }),
    ]

    /// Fitur tersimpan app mandiri. Kalender default nyala (satu-satunya sumber agenda).
    static func saved() -> NotchModel.Features {
        var features = NotchModel.Features()
        features.calendar = true
        for toggle in all where UserDefaults.standard.object(forKey: toggle.defaultsKey) != nil {
            features[keyPath: toggle.key] = UserDefaults.standard.bool(forKey: toggle.defaultsKey)
        }
        return features
    }

    @MainActor
    static func set(_ toggle: FeatureToggle, _ value: Bool, model: NotchModel) {
        var features = model.features
        features[keyPath: toggle.key] = value
        UserDefaults.standard.set(value, forKey: toggle.defaultsKey)
        model.apply(features)
    }
}

// MARK: - Cadangan data

/// Ekspor/impor data app mandiri ke satu file (property list): catatan, tugas, riwayat minum,
/// clipboard (teks), timer, pengaturan, dan pilihan fitur. Tray tidak ikut (bookmark file hanya
/// berlaku di Mac ini); gambar clipboard tidak disimpan sejak awal.
@MainActor
enum DataBackup {
    private static let prefixes = ["notes.", "todo.", "water.", "clipboard.", "timer.", "clock.", "prefs.", "feature."]

    static func export() {
        let all = UserDefaults.standard.dictionaryRepresentation().filter { key, _ in prefixes.contains { key.hasPrefix($0) } }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = L("Cadangan Cognify Notch.plist", "Cognify Notch Backup.plist")
        panel.allowedContentTypes = [.propertyList]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? PropertyListSerialization.data(fromPropertyList: ["cognifyNotch": 1, "data": all], format: .xml, options: 0)
        else { return }
        try? data.write(to: url)
    }

    /// Mengganti data Mac ini dengan isi file, lalu app dibuka ulang supaya semuanya termuat.
    static func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.propertyList]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url),
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              root["cognifyNotch"] != nil, let values = root["data"] as? [String: Any]
        else {
            let alert = NSAlert()
            alert.messageText = L("File ini bukan cadangan Cognify Notch", "That's not a Cognify Notch backup")
            alert.runModal()
            return
        }
        let alert = NSAlert()
        alert.messageText = L("Timpa data di Mac ini dengan isi cadangan?", "Replace the data on this Mac with this backup?")
        alert.informativeText = L("Catatan, tugas, riwayat minum, clipboard, timer, dan pengaturan yang sekarang bakal diganti. Setelah itu Cognify Notch dibuka ulang.",
                                  "Your current notes, tasks, water log, clipboard, timers and settings will be replaced, then Cognify Notch restarts.")
        alert.addButton(withTitle: L("Ganti", "Replace"))
        alert.addButton(withTitle: L("Batal", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        for (key, value) in values where prefixes.contains(where: { key.hasPrefix($0) }) {
            UserDefaults.standard.set(value, forKey: key)
        }
        UserDefaults.standard.synchronize()
        relaunch()
    }

    private static func relaunch() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
}
