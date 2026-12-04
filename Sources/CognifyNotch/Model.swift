import AppKit
import Combine
import NotchTime
import NotchDock
import SwiftUI

// MARK: - Timer belajar (Pomodoro)

@MainActor
final class StudyTimer: ObservableObject {
    enum Mode: String, CaseIterable {
        case focus, rest

        var label: String { self == .focus ? L("Fokus", "Focus") : L("Istirahat", "Break") }
    }

    /// Pilihan cepat durasi (fokus, istirahat) dalam menit.
    static let presets: [(focus: Int, rest: Int)] = [(25, 5), (50, 10), (90, 15)]

    @Published private(set) var mode: Mode = .focus
    @Published private(set) var remaining: TimeInterval = 25 * 60
    @Published private(set) var running = false
    @Published private(set) var sessionsToday = 0
    @Published private(set) var focusMinutes = 25
    @Published private(set) var restMinutes = 5

    /// Dipanggil saat waktu habis (notch menampilkan pemberitahuan).
    var onFinish: ((Mode) -> Void)?

    private var endDate: Date?
    private var ticker: Timer?
    private let defaults = UserDefaults.standard

    init() {
        sessionsToday = defaults.string(forKey: "timer.day") == Self.today ? defaults.integer(forKey: "timer.sessions") : 0
        if defaults.integer(forKey: "timer.focus") > 0 { focusMinutes = defaults.integer(forKey: "timer.focus") }
        if defaults.integer(forKey: "timer.rest") > 0 { restMinutes = defaults.integer(forKey: "timer.rest") }
        remaining = total
        restoreRun()
    }

    // MARK: Tahan tidur dan penutupan app

    /// Pomodoro yang berjalan disimpan sebagai jam selesai (jam dinding), jadi tetap benar setelah Mac tidur atau app dibuka ulang.
    /// Yang sudah lewat jam selesainya saat app dibuka tidak dilanjutkan.
    private func saveRun() {
        defaults.set(mode.rawValue, forKey: "timer.runMode")
        if running, let endDate { defaults.set(endDate.timeIntervalSince1970, forKey: "timer.runEnd") } else { defaults.removeObject(forKey: "timer.runEnd") }
    }

    private func restoreRun() {
        guard let raw = defaults.string(forKey: "timer.runMode"), let saved = Mode(rawValue: raw) else { return }
        mode = saved
        remaining = total
        let end = defaults.double(forKey: "timer.runEnd")
        guard end > 0, Date(timeIntervalSince1970: end) > Date() else { defaults.removeObject(forKey: "timer.runEnd"); return }
        endDate = Date(timeIntervalSince1970: end)
        running = true
        tick()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func minutes(_ mode: Mode) -> Int { mode == .focus ? focusMinutes : restMinutes }

    var total: TimeInterval { TimeInterval(minutes(mode) * 60) }

    /// Ubah durasi (hanya saat timer tidak berjalan). Fokus 5-180 menit, istirahat 1-60 menit.
    func setMinutes(focus: Int? = nil, rest: Int? = nil) {
        guard !running else { return }
        if let focus { focusMinutes = max(5, min(180, focus)) }
        if let rest { restMinutes = max(1, min(60, rest)) }
        defaults.set(focusMinutes, forKey: "timer.focus")
        defaults.set(restMinutes, forKey: "timer.rest")
        remaining = total
    }

    // Untuk snapshot (tidak disimpan).
    func preview(focus: Int, rest: Int) {
        focusMinutes = focus
        restMinutes = rest
        remaining = total
    }

    /// Tambah/kurangi durasi mode yang sedang dipilih.
    func adjust(by delta: Int) {
        mode == .focus ? setMinutes(focus: focusMinutes + delta) : setMinutes(rest: restMinutes + delta)
    }
    var progress: Double { 1 - remaining / total }
    var isIdle: Bool { !running && remaining == total }

    func select(_ next: Mode) {
        guard next != mode || !running else { return }
        stop()
        mode = next
        remaining = total
        saveRun()
    }

    func toggle() { running ? pause() : start() }

    func start() {
        endDate = Date().addingTimeInterval(remaining)
        running = true
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        saveRun()
    }

    func pause() {
        tick()
        running = false
        ticker?.invalidate()
        ticker = nil
        saveRun()
    }

    func reset() {
        stop()
        remaining = total
    }

    private func stop() {
        running = false
        ticker?.invalidate()
        ticker = nil
        endDate = nil
        saveRun()
    }

    private func tick() {
        guard running, let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow.rounded(.up))
        if remaining <= 0 { finish() }
    }

    private func finish() {
        let finished = mode
        stop()
        if finished == .focus {
            sessionsToday += 1
            defaults.set(Self.today, forKey: "timer.day")
            defaults.set(sessionsToday, forKey: "timer.sessions")
        }
        mode = finished == .focus ? .rest : .focus
        remaining = total
        saveRun()
        onFinish?(finished)
    }

    private static var today: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - Status notch

@MainActor
final class NotchModel: ObservableObject {
    /// Halaman panel terbuka (digeser dengan panah, titik, atau dua jari).
    enum Tab: String, CaseIterable {
        case home, music, timer, clock, sky, water, todo, notes, clipboard, tray, mirror, shortcuts, tools, cognify

        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .music: return "music.note"
            case .clock: return "stopwatch"
            case .sky: return "cloud.sun.fill"
            case .water: return "drop.fill"
            case .todo: return "checklist"
            case .notes: return "note.text"
            case .clipboard: return "doc.on.clipboard"
            case .tray: return "tray.full.fill"
            case .timer: return "timer"
            case .mirror: return "person.crop.square"
            case .shortcuts: return "bolt.fill"
            case .tools: return "wrench.and.screwdriver.fill"
            case .cognify: return "books.vertical.fill"
            }
        }

        var label: String {
            switch self {
            case .home: return L("Beranda", "Home")
            case .music: return L("Musik", "Music")
            case .clock: return L("Stopwatch & Timer", "Stopwatch & Timer")
            case .sky: return L("Waktu & Cuaca", "Time & Weather")
            case .water: return L("Pengingat Minum", "Water Reminder")
            case .todo: return L("Daftar Tugas", "To-do")
            case .notes: return L("Catatan", "Notes")
            case .clipboard: return "Clipboard"
            case .tray: return L("Rak file", "File shelf")
            case .timer: return "Pomodoro"
            case .mirror: return "Camera & Mic"
            case .shortcuts: return L("Pintasan", "Shortcuts")
            case .tools: return L("Alat", "Tools")
            case .cognify: return "Cognify"
            }
        }
    }

    /// Bagian notch yang bisa dinyalakan/dimatikan di Pengaturan Cognify (dikirim lewat stdin).
    struct Features: Equatable {
        var media = true
        var calendar = false // perlu izin Kalender, jadi default mati
        var camera = true
        var shortcuts = true
        var hud = true
        var spectrum = true // equalizer mengikuti suara asli (izin audio macOS)
        var power = true // charger dicolok/dicabut, baterai lemah
        var devices = true // AirPods & headphone tersambung
        var hotkey = true // shortcut keyboard membuka notch
        var clipboard = true // tab riwayat clipboard
        var downloads = true // progress download di sayap
        var voice = true // tombol mikrofon di catatan cepat
        var micTest = true // tes mikrofon di halaman Camera & Mic
        var lyrics = true // lirik tersinkron dari LRCLIB (internet)
        var water = true // halaman & pengingat minum
        var todo = true // halaman tugas + pengingat
        var companion = true // mata saat notch diam
        var keyboard = true // kabar Caps Lock & bahasa keyboard
        var network = true // kabar internet putus/tersambung
        var hideFullscreen = true // menyingkir saat app layar penuh
        var remindersSync = false // tugas tersinkron dengan Apple Reminders (perlu izin)
        var lyricsWing = true // baris lirik di sayap saat lagu diputar
        var weather = false // cuaca di header (internet, perlu nama kota)
        var calculator = true // hitungan & konversi di catatan cepat
        var clockTools = true // halaman stopwatch & hitung mundur
        var appNotifications = false // notifikasi WhatsApp, Discord, dll di notch (perlu Akses Disk Penuh)
        // Apple Intelligence: sakelar induk + per fitur, semuanya default mati.
        var ai = false
        var aiReminders = false
        var aiAlarms = false
        var aiBreakdown = false
        var aiNotes = false
        var aiMath = false
        var aiEvents = false
        var aiSummary = false
        var aiFileNames = false
        var utilities = true // halaman Tools: jaga menyala, teks dari layar, warna, bisu mikrofon
        var screenshotShelf = false // screenshot baru masuk rak (perlu izin folder)
        var captureAlert = true // tanda mikrofon/kamera sedang dipakai

        /// Sakelar induk dan fiturnya menyala, dan model di Mac ini siap.
        func smart(_ feature: Bool) -> Bool { ai && feature && AI.status == .ready }
    }

    /// Kartu kabar singkat di bawah notch (charger, AirPods, unduhan, Caps Lock, internet).
    struct Card: Equatable {
        let icon: String
        let tint: Color
        let title: String
        var subtitle: String = ""
        var value: String? = nil
    }

    struct Battery: Equatable {
        let percent: Int
        let charging: Bool
    }

    /// Perubahan volume / kecerahan yang sedang ditampilkan.
    enum Level: Equatable {
        case volume(Double, muted: Bool)
        case brightness(Double)
    }

    /// Pesan singkat di notch. `alert` membuka notch sebentar walau kursor tidak di sana.
    enum Toast: Equatable {
        case working(String)
        case done(String)
        case failed(String)
        case alert(title: String, detail: String, action: AlertAction?)
    }

    enum AlertAction: Equatable {
        case startTimer(String) // label tombol
        case open(path: String)
        case join(URL) // rapat online dari Kalender
        case drink // pengingat minum
        case todoDone(UUID) // pengingat tugas
        case openApp(String) // notifikasi app lain: buka app-nya (bundle id)
    }

    /// Isi "sayap" kiri-kanan notch saat tertutup (mirip Live Activity).
    struct Live: Equatable {
        let icon: String
        var text: String = ""
        let tint: Color
        var level: Double? = nil // bar volume/kecerahan menggantikan teks
        var media = false // sampul + equalizer
        var title: String? = nil // teks di sayap kiri (nama perangkat / judul lagu); sayap kiri jadi lebar
        var wideRight = true // false: hanya sayap kiri yang melebar (judul lagu baru)
        var eyes = false // mata (notch diam)
        var lyrics = false // baris lirik berjalan di sayap kiri
        var countdown: Date? = nil // hitung mundur: sisa waktu dihitung saat digambar
        var stopwatch = false // stopwatch berjalan atau berhenti sementara (waktu dan nomor lap dibaca dari ClockTools saat digambar)
        var laps = 0 // jumlah lap; ikut memicu gambar ulang saat bertambah
    }

    @Published var expanded = false
    @Published var tab: Tab = .home
    @Published var dropTargeted = false
    @Published var state: NotchState?
    @Published var connected = false
    @Published var toast: Toast?
    @Published var note = ""
    @Published var savingNote = false
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var hasNotch = true
    /// Layar punya poni fisik (tetap benar walau notch dipakai melayang, saat hasNotch mati).
    @Published var physicalNotch = false
    /// Ukuran notch bawaan layar (sebelum pilihan "Ukuran notch diam") dan ukuran layar, untuk membatasi panel di layar kecil.
    var baseNotchSize = CGSize(width: 185, height: 32)
    /// Batas atas posisi melayang: di Mac ber-notch, notch melayang tidak boleh masuk ke area notch fisik.
    var floatMinDY: Double = 0
    /// Notch melayang yang tidak menempel di tepi atas layar: semua sudutnya membulat.
    /// Ruang kosong di atas bentuk saat melayang, supaya rim dan lengkung kaca di sisi atas tidak terpotong tepi jendela.
    var topInset: CGFloat { detached ? 12 : 0 }
    var detached: Bool { !hasNotch && prefs.floatingStyle != .attached }
    /// Jarak dari tepi atas: gaya Notch menempel; kapsul dan wajah selalu sedikit turun.
    var floatingDY: Double { detached ? max(floatMinDY, prefs.floatDY, 8) : floatMinDY }
    var screenSize = CGSize(width: 1728, height: 1117)

    /// Pindahkan notch melayang: dijaga di dalam layar, dan menempel ke tengah bila sudah dekat.
    func moveFloating(dx: Double, dy: Double) {
        let limit = Double(screenSize.width) / 2 - 60
        prefs.floatDX = abs(dx) < 24 ? 0 : max(-limit, min(limit, dx))
        prefs.floatDY = max(floatMinDY, min(Double(screenSize.height) - 120, dy))
    }
    /// Geseran bentuk notch di dalam jendelanya agar panel terbuka tidak keluar dari layar (notch melayang di dekat tepi).
    @Published var edgeShift = CGSize.zero
    /// Notch disembunyikan saat tidak dipakai (Pengaturan > Perilaku); muncul lagi saat kursor menyentuh tepi atas.
    @Published var autoHidden = false
    private var idleSince: Date?
    @Published var now = Date()
    @Published private(set) var features = Features()
    @Published private(set) var level: Level?
    @Published private(set) var notice: DeviceNotice?
    /// Judul lagu yang baru mulai: sayap kiri melebar menampilkannya sampai selesai bergulir.
    @Published private(set) var songBanner: String?
    /// Ekspresi wajah (Companion.swift); objek terpisah supaya kedipan hanya menggambar ulang wajah.
    let face = Face()
    private var online = true
    @Published private(set) var battery: Battery? = PowerMonitor.current()
    /// Mode Daya Rendah macOS. Dibaca dari sistem; mengubahnya butuh izin administrator (lihat `LowPowerMode`).
    @Published private(set) var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @Published private(set) var lowPowerBusy = false
    /// Pesan bila perubahan gagal (selain dibatalkan pengguna); dihapus saat dicoba lagi.
    @Published private(set) var lowPowerError: String?
    private var lowPowerObserver: NSObjectProtocol?
    /// Arah pindah halaman terakhir (untuk animasi geser).
    @Published private(set) var pageForward = true
    private var lastActivity = Date()
    private var companionTask: Task<Void, Never>?
    private var lastSong: String?
    private var bannerTask: Task<Void, Never>?

    /// App mandiri "Cognify Notch" (tanpa Cognify): agenda dari Kalender saja, catatan cepat
    /// disimpan di notch, seret file langsung ke tray, pengaturan lewat ikon menu bar.
    let appMode: Bool
    let notes = LocalNotes()
    let timer = StudyTimer()
    let media = MediaMonitor()
    let spectrum = Spectrum()
    let tray = TrayModel()
    let calendar = CalendarFeed()
    /// Mesin skin desktop; dibuat AppDelegate setelah model siap.
    var skinManager: SkinManager?
    let camera = CameraMirror()
    let mic = MicTest()
    let shortcuts = ShortcutsModel()
    /// Ringkasan dan perintah Cognify; aktif hanya selagi Cognify terhubung.
    let hub = CognifyHub()
    let clipboard = ClipboardHistory()
    let downloads = DownloadWatcher()
    let awake = KeepAwake()
    let capture = CaptureWatch()
    let screenshots = ScreenshotWatcher()
    let voice = VoiceNote()
    let lyrics = LyricsService()
    let water = WaterTracker()
    let todo = TodoStore()
    let clock = ClockTools()
    let weather = WeatherFeed()
    let prefs: Preferences
    private let keyboard = KeyboardWatcher()
    let appNotes = AppNotificationWatcher()
    private let network = NetworkWatcher()
    private let levels = SystemLevels()
    private var levelTask: Task<Void, Never>?
    private let power = PowerMonitor()
    private let audioDevices = AudioDeviceMonitor()
    private let hotKey = HotKey()
    private var noticeTask: Task<Void, Never>?
    /// Notch dibuka lewat ⌃⌥N: jendela notch perlu menerima ketikan (diatur NotchController).
    var onKeyboardOpen: (() -> Void)?
    /// Dipasang StatusMenu: membuka jendela Pengaturan dari ikon roda gigi di header panel.
    var onOpenSettings: (() -> Void)?
    let bridge: Bridge?
    private(set) var api: API?

    private var hovering = false
    private var collapseTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var announced = Set<String>()
    private var changes = Set<AnyCancellable>()

    private var announcedMeetings = Set<String>()
    private var heartbeat: Timer?
    /// Isi kolom catatan sebelum mulai merekam suara (teks hasil rekaman ditambahkan di belakangnya).
    private var noteBeforeVoice = ""

    init(bridge: Bridge?, appMode: Bool = false, prefs: Preferences? = nil) {
        self.bridge = bridge
        self.appMode = appMode
        self.prefs = prefs ?? Preferences(persist: false)
        // Sayap notch & ukurannya bergantung pada timer: teruskan perubahannya.
        for publisher in [timer.objectWillChange.eraseToAnyPublisher(), media.objectWillChange.eraseToAnyPublisher(),
                          tray.objectWillChange.eraseToAnyPublisher(), calendar.objectWillChange.eraseToAnyPublisher(),
                          notes.objectWillChange.eraseToAnyPublisher(), downloads.objectWillChange.eraseToAnyPublisher(),
                          awake.objectWillChange.eraseToAnyPublisher(), capture.objectWillChange.eraseToAnyPublisher(),
                          clipboard.objectWillChange.eraseToAnyPublisher(), self.prefs.objectWillChange.eraseToAnyPublisher(),
                          lyrics.objectWillChange.eraseToAnyPublisher(), water.objectWillChange.eraseToAnyPublisher(),
                          todo.objectWillChange.eraseToAnyPublisher(), clock.objectWillChange.eraseToAnyPublisher(),
                          weather.objectWillChange.eraseToAnyPublisher(), hub.objectWillChange.eraseToAnyPublisher()] {
            publisher.sink { [weak self] in self?.objectWillChange.send() }.store(in: &changes)
        }
        levels.onChange = { [weak self] level in self?.showLevel(level) }
        power.onNotice = { [weak self] notice in
            self?.showNotice(notice)
            self?.battery = PowerMonitor.current()
        }
        // Mode Daya Rendah bisa diubah dari Pengaturan Sistem juga, jadi ikuti sistemnya.
        lowPowerObserver = NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
        keyboard.onCapsLock = { [weak self] on in self?.showNotice(.capsLock(on)) }
        appNotes.allowed = { [weak self] in Set(self?.prefs.notifyApps ?? []) }
        appNotes.onMessage = { [weak self] message in
            guard let self, self.features.appNotifications else { return }
            let title = message.title.isEmpty ? message.app : "\(message.app) · \(message.title)"
            self.show(.alert(title: title, detail: message.body, action: .openApp(message.bundle)))
        }
        clock.onFinish = { [weak self] countdown in
            NSSound(named: "Glass")?.play()
            self?.show(.alert(title: L("Timer \(countdown.label) selesai", "\(countdown.label) timer done"),
                              detail: L("Waktunya habis!", "Time's up!"), action: nil))
        }
        clock.onAlarm = { [weak self] alarm in
            NSSound(named: "Glass")?.play()
            let title = alarm.label.isEmpty ? L("Alarm \(String(format: "%02d:%02d", alarm.hour, alarm.minute))", "Alarm \(String(format: "%02d:%02d", alarm.hour, alarm.minute))") : alarm.label
            self?.show(.alert(title: title, detail: L("Waktunya habis!", "Time's up!"), action: nil))
        }
        Publishers.CombineLatest(self.prefs.$weatherCity, self.prefs.$weatherCoords).dropFirst().removeDuplicates { $0 == $1 }.sink { [weak self] city, coords in
            DispatchQueue.main.async {
                guard let self else { return }
                self.weather.configure(enabled: self.features.weather, city: city, coords: coords)
            }
        }.store(in: &changes)
        face.config = { [weak self] in self?.prefs.companionConfig ?? CompanionConfig() }
        face.vibeProvider = { [weak self] in self?.spectrum.vibe(at: Date.timeIntervalSinceReferenceDate) ?? BeatTracker() }
        // Pilihan wajah berubah di Pengaturan: terapkan segera supaya hasilnya langsung terlihat di notch.
        Publishers.MergeMany(
            self.prefs.$companionMode.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            self.prefs.$companionFixed.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            self.prefs.$companionBlink.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            self.prefs.$companionMap.dropFirst().map { _ in () }.eraseToAnyPublisher()
        ).sink { [weak self] in
            DispatchQueue.main.async {
                self?.face.configChanged()
                self?.companionStep(flavor: false)
            }
        }.store(in: &changes)
        keyboard.onInputSource = { [weak self] name in self?.showNotice(.inputSource(name)) }
        network.onChange = { [weak self] online in
            self?.online = online
            self?.showNotice(.network(online))
        }
        companionTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 2.5...5) * 1_000_000_000))
                self?.companionStep()
            }
        }
        audioDevices.onNotice = { [weak self] notice in self?.showNotice(notice) }
        hotKey.onPress = { [weak self] in self?.toggleFromKeyboard() }
        self.prefs.$hotKey.dropFirst().sink { [weak self] choice in
            DispatchQueue.main.async { self?.hotKey.choice = choice }
        }.store(in: &changes)
        hotKey.choice = self.prefs.hotKey
        screenshots.onShot = { [weak self] url in
            self?.tray.add([url])
            self?.show(.done("Screenshot added to the shelf"))
        }
        screenshots.onDenied = { [weak self] in self?.show(.failed("Can't read the screenshot folder. Allow it in Privacy settings")) }
        downloads.onResult = { [weak self] outcome in
            switch outcome {
            case .done(let name): self?.showNotice(.downloadDone(name))
            case .failed(let name): self?.showNotice(.downloadFailed(name))
            case .canceled(let name): self?.showNotice(.downloadCanceled(name))
            }
        }
        voice.onText = { [weak self] text in
            guard let self else { return }
            self.note = self.noteBeforeVoice.isEmpty ? text : self.noteBeforeVoice + " " + text
        }
        voice.onError = { [weak self] message in self?.show(.failed(message)) }
        // Jam notch: waktu relatif agenda & pengingat rapat tetap segar walau tanpa Cognify.
        heartbeat = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        heartbeat?.tolerance = 5
        media.$nowPlaying.sink { [weak self] now in
            DispatchQueue.main.async {
                self?.updateSpectrum(playing: now?.playing == true)
                self?.announceSong(now)
                self?.loadWingLyrics(now)
            }
        }.store(in: &changes)
        // Mengubah lengkung sudut: notch terbuka sebentar sebagai pratinjau.
        self.prefs.$roundness.dropFirst().removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { self?.previewShape() }
        }.store(in: &changes)
        timer.onFinish = { [weak self] mode in
            NSSound(named: "Glass")?.play()
            self?.tab = .timer
            self?.show(.alert(
                title: mode == .focus ? L("Sesi fokus selesai", "Focus session done") : L("Istirahatnya selesai", "Break's over"),
                detail: mode == .focus
                    ? L("Rehat \(self?.timer.restMinutes ?? 5) menit dulu, habis itu lanjut.", "Take \(self?.timer.restMinutes ?? 5) minutes off, then get back to it.")
                    : L("Siap fokus lagi?", "Ready to focus again?"),
                action: .startTimer(mode == .focus ? L("Mulai istirahat", "Start break") : L("Mulai fokus", "Start focus"))
            ))
        }
    }

    // MARK: Ukuran

    static let expandedSize = CGSize(width: 680, height: 248)
    static let eyeWing: CGFloat = 30
    static let wing: CGFloat = 76
    static let wideWing: CGFloat = 150
    static let songWing: CGFloat = 210
    /// Sayap kanan saat dua aktivitas atau lebih berjalan (mis. lagu di kiri, stopwatch dan nomor lap di kanan).
    static let pairWing: CGFloat = 118

    /// Lebar sayap kiri & kanan saat tertutup.
    var wings: (left: CGFloat, right: CGFloat) {
        guard !expanded, card == nil, !headMode else { return (0, 0) }
        if lyricRow, !detached {
            // Sayap dilebarkan sampai baris lirik di bawahnya muat.
            let right = livePair == nil ? Self.wing : Self.pairWing
            let extra = max(0, (Self.lyricRowWidth - barGap - Self.wing - right) / 2)
            return (Self.wing + extra, right + extra)
        }
        if let pair = livePair {
            let left = pair.left
            let l: CGFloat = left.media ? (left.lyrics || left.title != nil ? Self.songWing : Self.wing) : (left.title != nil || left.stopwatch ? Self.wideWing : Self.wing)
            return (l, Self.pairWing)
        }
        guard let live else { return (0, 0) }
        if live.eyes { let w = max(24, (Self.eyeWing * CGFloat(prefs.idleScale)).rounded()); return headMode ? (0, 0) : (w, w) }
        guard let _ = live.title else { return (Self.wing, Self.wing) }
        return live.wideRight ? (Self.wideWing, Self.wideWing) : (Self.songWing, Self.wing)
    }

    /// Geser horizontal bentuk notch dari tengah layar (sayap kiri lebih lebar → bergeser ke kiri).
    /// Skala panel terbuka: pilihan pengguna, tetapi tidak melebihi 80% lebar dan 65% tinggi layar (laptop kecil).
    var scale: CGFloat {
        let wanted = CGFloat(prefs.scale)
        let fitW = screenSize.width * 0.8 / Self.expandedSize.width
        let fitH = screenSize.height * 0.65 / (Self.expandedSize.height + max(0, baseNotchSize.height - 32))
        return max(0.6, min(wanted, fitW, fitH))
    }

    /// Dipanggil sekitar sekali per detik: menyembunyikan notch setelah 3 detik tanpa kegiatan, menampilkannya lagi saat ada.
    func tickAutoHide() {
        let busy = expanded || hovering || dropTargeted || card != nil || level != nil || voice.recording
        guard prefs.autoHide, !detached, !busy else {
            idleSince = nil
            if autoHidden { withAnimation(.notch) { autoHidden = false } }
            return
        }
        if idleSince == nil { idleSince = Date() }
        if !autoHidden, Date().timeIntervalSince(idleSince ?? Date()) >= 3 { withAnimation(.notch) { autoHidden = true } }
    }

    var shapeOffset: CGFloat { headMode ? -lyricGroupWidth / 2 : (wings.right - wings.left) / 2 }

    /// Lirik di bawah notch (Pengaturan > Appearance). Wajah melayang tetap memakai gelembung di sampingnya.
    static let lyricRowHeight: CGFloat = 26
    static let lyricRowWidth: CGFloat = 300
    /// Kursor ada di baris lirik: barisnya disembunyikan supaya tidak menghalangi, dan klik diteruskan.
    @Published var lyricHidden = false
    var lyricRow: Bool {
        guard prefs.lyricsBelow, !headMode, !expanded, card == nil, level == nil, toast == nil,
              features.media, wingLyrics, media.nowPlaying?.playing == true, case .synced = lyrics.state else { return false }
        return true
    }

    /// Gelembung lirik di samping wajah melayang.
    static let lyricBubbleWidth: CGFloat = 216
    var showsLyricBubble: Bool {
        guard headMode, features.lyrics, features.lyricsWing, media.nowPlaying?.playing == true, case .synced = lyrics.state else { return false }
        return true
    }
    /// Lebar tambahan di kanan wajah. Wajah dan gelembung diperlakukan sebagai satu grup yang dipusatkan.
    var lyricGroupWidth: CGFloat { showsLyricBubble ? Theme.Space.m + Self.lyricBubbleWidth : 0 }

    /// Notch mengambang (Mac tanpa notch) yang sedang diam: tampil sebagai kepala bulat, bukan pil.
    /// Bila gayanya "Menempel di atas", tetap berupa tab hitam yang menempel di tepi atas.
    static let headSize: CGFloat = 42
    /// Lebar tengah antara sayap saat tertutup. Di Mac tanpa notch dengan gaya "Menempel di atas", yang tampil hanya mata,
    /// jadi tab dibuat ringkas; selain itu sama dengan lebar notch (fisik atau bawaan 190 pt).
    var barGap: CGFloat {
        if hasNotch { return notchSize.width }
        if lyricRow, !detached { return 12 } // kapsul tetap ringkas; liriknya di kapsul terpisah
        // Tanpa poni tidak ada yang perlu dihindari di tengah: isi dirapatkan.
        guard live?.eyes == true else { return 12 }
        return max(8, notchSize.width - wings.left - wings.right)
    }

    /// Nyalakan atau matikan Mode Daya Rendah. Sistem meminta kata sandi administrator; dibatalkan = tidak ada perubahan.
    func toggleLowPower() {
        guard !lowPowerBusy else { return }
        let target = !lowPower
        lowPowerBusy = true
        lowPowerError = nil
        Task { @MainActor [weak self] in
            // Kata sandi administrator diminta di luar thread utama; hasilnya kembali ke thread utama.
            let result = await Task.detached(priority: .userInitiated) { LowPowerMode.set(target) }.value
            guard let self else { return }
            self.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            self.lowPowerBusy = false
            if case .failure(let error) = result, error != .cancelled { self.lowPowerError = error.message }
        }
    }

    /// Kepala bulat (Kepala Mimik) tampil saat tidak ada aktivitas lain. Lagu yang diputar sendirian tidak menggantikannya: kepala
    /// justru ikut menikmati (mengangguk, nada melayang). Aktivitas lain (timer, unduhan, dan lainnya) tetap tampil sebagai sayap.
    var headMode: Bool {
        guard !hasNotch, !expanded, prefs.floatingStyle == .head, live != nil else { return false }
        return card == nil || chargingPercent != nil
    }

    /// Persen baterai selama kabar "mengisi daya" tampil.
    var chargingPercent: Int? {
        if case .charging(let percent, _)? = notice { return percent }
        return nil
    }

    /// Ukuran panel terbuka. Isi digambar tetap pada ukuran ini, jadi tidak ikut menyusut saat notch menutup.
    var expandedBox: CGSize {
        let scale = scale
        return CGSize(width: Self.expandedSize.width * scale, height: (Self.expandedSize.height + notchSize.height - 32) * scale + (detached ? 12 : 0))
    }

    var size: CGSize {
        if headMode { return CGSize(width: Self.headSize, height: Self.headSize) }
        if expanded {
            let scale = scale
            return CGSize(width: Self.expandedSize.width * scale, height: (Self.expandedSize.height + notchSize.height - 32) * scale + (detached ? 12 : 0))
        }
        if card != nil { return CGSize(width: max(notchSize.width + 220, 380), height: notchSize.height + 48) }
        if live != nil {
            // Gaya Notch: baris lirik menambah tinggi bentuk. Kapsul memakai kapsul kecil terpisah di bawahnya.
            let row = lyricRow && !detached && !lyricHidden ? Self.lyricRowHeight : 0
            return CGSize(width: barGap + wings.left + wings.right, height: notchSize.height + row)
        }
        return notchSize
    }

    /// Kartu kabar yang sedang tampil (volume/kecerahan didahulukan sebagai sayap).
    var card: Card? {
        guard !expanded, level == nil, let notice else { return nil }
        return Self.card(for: notice)
    }

    var live: Live? {
        switch level {
        case .volume(let value, let muted)?:
            let icon = muted || value == 0 ? "speaker.slash.fill" : value < 0.34 ? "speaker.wave.1.fill" : value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
            return Live(icon: icon, tint: .white, level: muted ? 0 : value)
        case .brightness(let value)?:
            return Live(icon: value < 0.5 ? "sun.min.fill" : "sun.max.fill", tint: .yellow, level: value)
        case nil: break
        }
        switch toast {
        case .working(let text)?: return Live(icon: "arrow.down.circle", text: text, tint: .accent)
        case .done(let text)?: return Live(icon: "checkmark.circle.fill", text: text.hasSuffix("copied") ? L("Disalin", "Copied") : L("Tersimpan", "Saved"), tint: .green)
        case .failed?: return Live(icon: "exclamationmark.circle.fill", text: L("Gagal", "Failed"), tint: .orange)
        case .alert?: return Live(icon: "bell.fill", text: L("Sekarang", "Now"), tint: .accent)
        case nil: break
        }
        if let first = steadyLives.first { return first }
        if features.companion { return Live(icon: "", tint: .white, eyes: true) }
        return nil
    }

    /// Semua aktivitas yang sedang berjalan, urut prioritas (rekam, unduhan, Pomodoro, hitung mundur, stopwatch, acara
    /// dekat, lagu). Notch menampilkan yang pertama; bila ada dua atau lebih, tampil berdampingan (lihat `livePair`).
    var steadyLives: [Live] {
        let now = self.now
        var out: [Live] = []
        if voice.recording {
            out.append(Live(icon: "mic.fill", text: L("Merekam", "Recording"), tint: .red))
        }
        // Rekaman dan tes mikrofon milik notch sendiri tidak dihitung.
        if features.captureAlert, !voice.recording, mic.state != .testing, mic.state != .recording,
           capture.cameraInUse || capture.micInUse || capture.muted {
            let camera = capture.cameraInUse
            out.append(Live(icon: camera ? "video.fill" : capture.muted ? "mic.slash.fill" : "mic.fill",
                            text: capture.muted ? "Muted" : camera ? "Camera on" : "Mic on", tint: camera ? .green : .orange))
        }
        if features.downloads, let download = downloads.active {
            out.append(Live(icon: "arrow.down.circle.fill", text: download.progressText, tint: .accent, title: download.name))
        }
        if timer.running {
            out.append(Live(icon: timer.mode == .focus ? "brain.head.profile" : "cup.and.saucer.fill",
                            text: StudyTimer.clock(timer.remaining), tint: timer.mode == .focus ? .accent : .green))
        }
        if features.clockTools, let countdown = clock.nearest {
            out.append(Live(icon: "hourglass", tint: .orange, countdown: countdown.end))
        }
        if features.clockTools, clock.elapsed() > 0 {
            out.append(Live(icon: "stopwatch", tint: .orange, stopwatch: true, laps: clock.laps.count))
        }
        if let next = state?.events.first(where: { !$0.allDay }),
           next.due.timeIntervalSince(now) <= 60 * 60, next.due > now {
            out.append(Live(icon: next.kind == "deadline" ? "calendar.badge.clock" : "bell", text: Relative.short(next.due, now: now), tint: .orange))
        }
        if features.media, media.nowPlaying?.playing == true {
            if songBanner == nil, wingLyrics, !prefs.lyricsBelow, case .synced = lyrics.state {
                out.append(Live(icon: "music.note", tint: .accent, media: true, title: "", wideRight: false, lyrics: true))
            } else {
                out.append(Live(icon: "music.note", tint: .accent, media: true, title: songBanner, wideRight: false))
            }
        }
        if awake.active {
            out.append(Live(icon: "sun.max.fill", text: awake.until == nil ? "Awake" : "", tint: .yellow, countdown: awake.until))
        }
        return out
    }

    /// Dua aktivitas atau lebih berjalan bersamaan (tanpa kabar atau volume yang menimpa): lagu di sayap kiri dan yang lain
    /// di kanan; bila tanpa lagu, yang pertama di kiri. Sisanya bergantian di sayap kanan tiap beberapa detik.
    var livePair: (left: Live, right: [Live])? {
        guard !expanded, card == nil, level == nil, toast == nil else { return nil }
        let all = steadyLives
        guard all.count >= 2 else { return nil }
        if let song = all.first(where: \.media) { return (song, all.filter { !$0.media }) }
        return (all[0], Array(all.dropFirst()))
    }

    private static func card(for notice: DeviceNotice) -> Card {
        switch notice {
        case .charging(let percent, let full):
            return Card(icon: "bolt.fill", tint: .green, title: full ? L("Baterai penuh", "Fully charged") : L("Mengisi daya", "Charging"),
                        subtitle: L("Charger tersambung", "Charger connected"), value: "\(percent)%")
        case .unplugged(let percent):
            return Card(icon: batteryIcon(percent), tint: .white, title: L("Charger dicabut", "Charger unplugged"),
                        subtitle: L("Memakai baterai", "On battery"), value: "\(percent)%")
        case .lowBattery(let percent):
            return Card(icon: "battery.25percent", tint: .red, title: L("Baterai lemah", "Low battery"),
                        subtitle: L("Segera colok charger", "Time to plug in"), value: "\(percent)%")
        case .audioConnected(let name, let battery):
            return Card(icon: audioIcon(name), tint: .white, title: shortName(name),
                        subtitle: L("Tersambung", "Connected") + (battery.map { " · " + $0 } ?? ""))
        case .audioDisconnected(let name):
            return Card(icon: audioIcon(name), tint: .gray, title: shortName(name), subtitle: L("Terputus", "Disconnected"))
        case .downloadDone(let name):
            return Card(icon: "checkmark.circle.fill", tint: .green, title: L("Unduhan selesai", "Download complete"), subtitle: name)
        case .downloadFailed(let name):
            return Card(icon: "exclamationmark.triangle.fill", tint: .orange, title: L("Unduhan gagal", "Download fails"), subtitle: name)
        case .downloadCanceled(let name):
            return Card(icon: "xmark.circle.fill", tint: .gray, title: L("Unduhan dibatalkan", "Download is canceled"), subtitle: name)
        case .capsLock(let on):
            return Card(icon: on ? "capslock.fill" : "capslock", tint: on ? .accent : .gray,
                        title: on ? L("Caps Lock nyala", "Caps Lock on") : L("Caps Lock mati", "Caps Lock off"),
                        subtitle: on ? L("SEMUA JADI HURUF BESAR", "YOU'RE TYPING IN CAPS") : L("Huruf kecil lagi", "Back to normal"))
        case .inputSource(let name):
            return Card(icon: "keyboard.fill", tint: .accent, title: name, subtitle: L("Bahasa keyboard", "Keyboard language"))
        case .network(let online):
            return Card(icon: online ? "wifi" : "wifi.slash", tint: online ? .green : .orange,
                        title: online ? L("Internet nyambung lagi", "Back online") : L("Internet putus", "You're offline"),
                        subtitle: online ? L("Koneksi sudah balik", "Connection is back") : L("Cek Wi-Fi atau kabelnya", "Check your Wi-Fi or cable"))
        }
    }

    private static func batteryIcon(_ percent: Int) -> String {
        percent > 87 ? "battery.100percent" : percent > 62 ? "battery.75percent" : percent > 37 ? "battery.50percent"
            : percent > 12 ? "battery.25percent" : "battery.0percent"
    }

    /// "AirPods Pro milik Reinhard" / "Reinhard's AirPods Pro" → "AirPods Pro" (sayap notch sempit).
    static func shortName(_ name: String) -> String {
        var n = name
        if let r = n.range(of: " milik ") { n = String(n[..<r.lowerBound]) }
        for mark in ["’s ", "'s "] { if let r = n.range(of: mark) { n = String(n[r.upperBound...]) } }
        n = n.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? name : n
    }

    private static func audioIcon(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods max") { return "airpodsmax" }
        if n.contains("airpods pro") { return "airpodspro" }
        if n.contains("airpods") { return "airpods" }
        if n.contains("beats") || n.contains("headphone") || n.contains("wh-") || n.contains("buds") { return "headphones" }
        return "hifispeaker.fill"
    }

    private var wingLyrics: Bool { features.lyrics && features.lyricsWing }

    /// Lirik untuk sayap dimuat begitu lagu berganti (bila lirik di sayap dinyalakan).
    private func loadWingLyrics(_ now: NowPlaying?) {
        guard wingLyrics, features.media, let now else { return }
        lyrics.load(for: now)
    }

    /// Tab yang terlihat sesuai fitur yang dinyalakan.
    var tabs: [Tab] {
        prefs.ordered(Tab.allCases.filter {
            switch $0 {
            case .mirror: return features.camera || features.micTest
            case .shortcuts: return features.shortcuts
            case .tools: return features.utilities
            case .clipboard: return features.clipboard
            case .music: return features.media
            case .water: return features.water
            case .todo: return features.todo
            case .clock: return features.clockTools
            case .notes: return appMode
            case .cognify: return hub.linked
            default: return true
            }
        })
    }

    private func updateSpectrum(playing: Bool) {
        spectrum.playing = playing
        spectrum.setActive(features.media && features.spectrum && playing)
    }

    func apply(_ next: Features) {
        features = next
        media.setEnabled(next.media)
        updateSpectrum(playing: media.nowPlaying?.playing == true)
        calendar.setEnabled(next.calendar)
        levels.setEnabled(next.hud)
        power.setEnabled(next.power)
        audioDevices.setEnabled(next.devices)
        hotKey.setEnabled(next.hotkey)
        clipboard.setEnabled(next.clipboard)
        downloads.setEnabled(next.downloads)
        screenshots.setEnabled(next.screenshotShelf)
        capture.setEnabled(next.captureAlert)
        if !next.utilities { awake.stop() }
        if !next.voice { voice.stop() }
        if !next.micTest { mic.stop() }
        if !next.lyrics { lyrics.reset() }
        keyboard.setEnabled(next.keyboard)
        appNotes.setEnabled(next.appNotifications)
        network.setEnabled(next.network)
        todo.setSync(next.remindersSync)
        weather.configure(enabled: next.weather, city: prefs.weatherCity, coords: prefs.weatherCoords)
        loadWingLyrics(media.nowPlaying)
        if !next.companion { face.reset() }
        if !tabs.contains(tab) { tab = .home }
        if !expanded { showStartTab() }
    }

    // MARK: Halaman

    /// Pindah ke halaman sebelum/berikutnya (melingkar).
    func page(_ delta: Int) {
        let list = tabs
        guard !list.isEmpty else { return }
        let index = list.firstIndex(of: tab) ?? 0
        pageForward = delta > 0
        withAnimation(.tabSwitch) { tab = list[(index + delta + list.count) % list.count] }
    }

    func go(to next: Tab) {
        let list = tabs
        pageForward = (list.firstIndex(of: next) ?? 0) >= (list.firstIndex(of: tab) ?? 0)
        withAnimation(.tabSwitch) { tab = next }
    }

    // MARK: Mata

    /// Gerakan mouse/klik (dari NotchController). Mata yang tertidur bangun dan menyapa.
    func noteActivity() {
        lastActivity = Date()
        keyboard.checkCaps()
        face.wake()
    }

    /// Tiap 5 sampai 10 detik: wajah memilih suasana dari keadaan (lama Mac menyala, jam, baterai, musik,
    /// timer, internet) lalu berkedip, melirik, atau iseng. Tertidur setelah 2,5 menit tanpa gerakan mouse.
    private func companionStep(flavor: Bool = true) {
        guard features.companion, !expanded, live?.eyes == true || card != nil || headMode else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        face.tick(CompanionContext(
            idle: Date().timeIntervalSince(lastActivity), uptimeDays: Self.uptimeDays, hour: hour, battery: battery,
            playing: media.nowPlaying?.playing == true, focus: timer.running && timer.mode == .focus,
            rest: timer.running && timer.mode != .focus, offline: !online), flavor: flavor)
    }

    /// Lama Mac menyala sejak dihidupkan (hari). Waktu tidur ikut terhitung.
    private static var uptimeDays: Double {
        var boot = timeval()
        var size = MemoryLayout<timeval>.stride
        guard sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0, boot.tv_sec > 0 else { return 0 }
        return Date().timeIntervalSince1970.advanced(by: -Double(boot.tv_sec)) / 86400
    }

    // Untuk snapshot.
    func preview(emotion next: Emotion) { face.preview(next) }

    // Untuk snapshot.
    func preview(level next: Level?, features next2: Features? = nil) {
        level = next
        if let next2 { features = next2 }
    }

    func preview(notice next: DeviceNotice) { notice = next }
    func preview(songBanner next: String) { songBanner = next }

    /// Lagu baru mulai diputar (ganti lagu, lagu pertama) → judulnya tampil di sayap kiri.
    private func announceSong(_ now: NowPlaying?) {
        guard features.media, let now, now.playing else { return }
        let key = now.title + "\u{1F}" + (now.artist ?? "")
        guard key != lastSong else { return }
        lastSong = key
        withAnimation(.notch) { songBanner = now.title }
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            // Batas aman bila judul tidak selesai bergulir (mis. notch sedang terbuka).
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            guard !Task.isCancelled else { return }
            self?.endSongBanner(now.title)
        }
    }

    /// Dipanggil sayap setelah judul selesai bergulir.
    func endSongBanner(_ title: String) {
        guard songBanner == title else { return }
        bannerTask?.cancel()
        withAnimation(.notch) { songBanner = nil }
    }

    private func showNotice(_ next: DeviceNotice) {
        if features.companion { face.react(to: next) }
        noticeEvents.send()
        noticeTask?.cancel()
        withAnimation(.notch) { notice = next }
        let seconds: Double
        switch next {
        case .lowBattery: seconds = 6
        case .audioConnected, .downloadFailed, .network(false): seconds = 4
        default: seconds = 3
        }
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            withAnimation(.notch) { self?.notice = nil }
        }
    }

    /// ⌃⌥N: buka notch (siap diketik) atau tutup lagi.
    func toggleFromKeyboard() {
        if expanded {
            setExpanded(false)
        } else {
            showStartTab()
            setExpanded(true)
            onKeyboardOpen?()
        }
    }

    private func showLevel(_ next: Level) {
        if features.companion { face.react(to: next) }
        levelTask?.cancel()
        withAnimation(.notch) { level = next }
        levelTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.notch) { self?.level = nil }
        }
    }

    // MARK: Hover & buka-tutup

    /// Kursor masuk atau keluar dari notch. Skin yang meminta (`"notch": true`) menampilkan reaksi kaget saat kursor di atas notch.
    let hoverEvents = PassthroughSubject<Bool, Never>()
    /// Ada notifikasi atau kabar di notch (kabar perangkat, pengingat, notifikasi app lain). Skin yang meminta menampilkan wajah kaget.
    let noticeEvents = PassthroughSubject<Void, Never>()

    func setHover(_ inside: Bool) {
        guard inside != hovering else { return }
        hovering = inside
        hoverEvents.send(inside)
        collapseTask?.cancel()
        if inside {
            guard !prefs.openOnClick else { return } // dibuka dengan klik (NotchController)
            collapseTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64((self?.prefs.hoverDelay ?? 0.09) * 1_000_000_000)) // lewat sekilas tidak membuka notch
                guard !Task.isCancelled else { return }
                self?.setExpanded(true)
            }
        } else {
            collapseTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64((self?.prefs.closeDelay ?? 0.35) * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.setExpanded(false)
            }
        }
    }

    /// Buka notch sebentar agar perubahan bentuk terlihat; menutup lagi bila kursor tidak di atasnya.
    private func previewShape() {
        collapseTask?.cancel()
        setExpanded(true)
        collapseTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled, let self, !self.hovering else { return }
            self.setExpanded(false)
        }
    }

    func showStartTab() {
        if let start = Tab(rawValue: prefs.startTab), tabs.contains(start) { tab = start }
    }

    func setExpanded(_ value: Bool) {
        guard value != expanded else { return }
        withAnimation(.notch) { expanded = value }
        // Tab awal dipasang saat menutup, supaya kejadian (timer selesai, file diseret) masih bisa memilih tab sebelum membuka.
        if !value { showStartTab() }
        if value {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            refresh()
        }
    }

    // MARK: Data

    func connect(_ info: BackendInfo?) {
        api = info.map(API.init)
        connected = info != nil
        refreshTask?.cancel()
        guard info != nil else { return }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.load()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    func refresh() { Task { await load() } }

    private func load() async {
        guard let api else { return }
        do {
            let next = try await api.state()
            now = Date()
            if next != state { withAnimation(.notch) { state = next } }
            announceDue()
        } catch {
            // Sidecar sedang restart; coba lagi pada putaran berikutnya.
        }
    }

    /// Kegiatan yang jatuh tempo sekarang (bukan sepanjang hari) → notch terbuka sebentar.
    private func announceDue() {
        for event in state?.events ?? [] where !event.allDay && !announced.contains(event.id) {
            let wait = event.due.timeIntervalSinceNow
            if wait <= 0 && wait > -120 {
                announced.insert(event.id)
                NSSound(named: "Glass")?.play()
                show(.alert(title: event.title, detail: event.subtitle ?? "Now", action: .open(path: event.path)))
            } else if wait > 0 && wait < 35 {
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    await self?.load()
                }
            }
        }
    }

    // MARK: Aksi

    func show(_ next: Toast) {
        if features.companion { face.react(to: next) }
        if case .working = next {} else { noticeEvents.send() }
        toastTask?.cancel()
        withAnimation(.notch) { toast = next }
        if case .alert = next { setExpanded(true) }
        let seconds: Double
        switch next {
        case .working: return
        case .done, .failed: seconds = 3.5
        case .alert: seconds = 7
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.notch) { self.toast = nil }
            if case .alert = next, !self.hovering { self.setExpanded(false) }
        }
    }

    /// Tombol mikrofon: mulai/berhenti merekam; teksnya masuk ke kolom catatan cepat.
    func toggleVoice() {
        if !voice.recording { noteBeforeVoice = note.trimmingCharacters(in: .whitespacesAndNewlines) }
        voice.toggle()
    }

    // MARK: Jam & rapat

    private func tick() {
        now = Date()
        let next = PowerMonitor.current()
        if next != battery { battery = next }
        announceMeetings()
        announceCognifyReminders()
        if features.water, water.reminderDue(at: now) {
            NSSound(named: "Tink")?.play()
            show(.alert(title: L("Waktunya minum", "Time for some water"),
                        detail: L("Hari ini \(WaterPanel.liters(water.total)) dari \(WaterPanel.liters(water.goal)) L",
                                  "Today \(WaterPanel.liters(water.total)) of \(WaterPanel.liters(water.goal)) L"),
                        action: .drink))
        }
        if features.todo, let item = todo.dueNow(now).first {
            NSSound(named: "Glass")?.play()
            show(.alert(title: item.text, detail: L("Pengingat tugas", "Task reminder"), action: .todoDone(item.id)))
        }
    }

    /// Acara kalender Cognify yang punya pengingat: notch terbuka saat waktunya (menit sebelum mulai sesuai pengaturan acara).
    private func announceCognifyReminders() {
        guard features.calendar || features.todo else { return }
        // Tugas Moodle bisa jauh di depan jendela kalender (2 hari), jadi daftar To-do ikut diperiksa.
        for event in calendar.events.filter(\.fromCognify) + todo.moodle where !event.allDay && !announcedMeetings.contains(event.id) {
            guard let lead = event.remindMin else { continue }
            let wait = event.start.timeIntervalSince(now)
            // Sampai 30 menit setelah mulai tetap diumumkan (Mac baru bangun, Notch baru dibuka), dengan label "Terlewat".
            guard wait <= Double(lead) * 60, wait > -30 * 60 else { continue }
            announcedMeetings.insert(event.id)
            NSSound(named: "Glass")?.play()
            let detail = wait > 30 ? L("Mulai \(Int((wait / 60).rounded(.up))) menit lagi", "Starts in \(Int((wait / 60).rounded(.up))) min")
                : wait > -60 ? L("Mulai sekarang", "Starting now")
                : L("Lewat \(Int((-wait / 60).rounded())) menit lalu", "\(Int((-wait / 60).rounded())) min overdue")
            show(.alert(title: event.title, detail: detail, action: .open(path: "/calendar")))
        }
    }

    /// Rapat online (Kalender) yang mulai dalam 5 menit → notch terbuka dengan tombol Gabung.
    private func announceMeetings() {
        guard features.calendar else { return }
        for event in calendar.events where event.meeting != nil && !event.allDay && !announcedMeetings.contains(event.id) {
            let wait = event.start.timeIntervalSince(now)
            guard wait <= 5 * 60, wait > -60, let url = event.meeting else { continue }
            announcedMeetings.insert(event.id)
            NSSound(named: "Glass")?.play()
            show(.alert(title: event.title,
                        detail: wait > 30 ? L("Mulai \(Int((wait / 60).rounded(.up))) menit lagi", "Starts in \(Int((wait / 60).rounded(.up))) min")
                                          : L("Mulai sekarang", "Starting now"),
                        action: .join(url)))
        }
    }

    /// Pengingat dari catatan: waktu yang terbaca (kecuali dimatikan lewat baris pratinjau) masuk ke To-do.
    @Published var noteReminderOff = false

    /// Usulan waktu dari AI yang sudah disetujui pengguna; dipakai hanya bila `TimeParser` tidak menemukan apa-apa.
    @Published var noteAIDue: Date?

    private func reminderFromNote(_ raw: String) -> Date? {
        guard features.todo, !noteReminderOff else { return nil }
        let parsed = TimeParser.parse(raw)
        guard let due = parsed.map({ $0.isPast ? nil : $0.date }) ?? noteAIDue else { return nil }
        todo.add(raw, due: due)
        return due
    }

    /// Kirim catatan sebagai dokumen ke Cognify (tanpa mengganggu yang sedang terbuka di sana).
    func noteToDoc(_ text: String? = nil) {
        let body = (text ?? note).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        if hub.send(.noteToDoc(text: body, title: nil)) {
            if text == nil { note = ""; noteReminderOff = false }
            show(.done(L("Sudah dikirim ke Cognify jadi dokumen", "Sent to Cognify as a doc")))
        } else {
            show(.failed(L("Cognify belum tersambung", "Cognify isn't connected")))
        }
    }

    func saveNote() {
        if voice.recording { voice.stop() }
        let raw = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var text = raw
        if features.calculator { text = QuickCalc.annotated(text) }
        if appMode, !text.isEmpty {
            notes.add(text)
            let due = reminderFromNote(raw)
            note = ""
            noteReminderOff = false
            show(.done(due.map { L("Catatan tersimpan, pengingat \(Relative.long($0, allDay: false, now: now))", "Saved, reminder \(Relative.long($0, allDay: false, now: now))") }
                      ?? L("Catatan disimpan di tab Catatan", "Saved in the Notes tab")))
            return
        }
        guard !text.isEmpty, let api, !savingNote else { return }
        savingNote = true
        Task {
            do {
                let title = try await api.quickNote(text)
                let due = reminderFromNote(raw)
                note = ""
                noteReminderOff = false
                show(.done("Note “\(title)” saved" + (due.map { ", reminder \(Relative.long($0, allDay: false, now: now))" } ?? "")))
                await load()
            } catch {
                show(.failed(error.localizedDescription))
            }
            savingNote = false
        }
    }

    /// File, tautan, atau teks yang diseret ke notch.
    func save(files: [URL], links: [URL], texts: [String]) {
        guard let api else {
            show(.failed("Cognify isn't ready yet. Try again in a moment."))
            return
        }
        let total = files.count + links.count + texts.count
        guard total > 0 else { return }
        Task {
            var saved: [String] = []
            var failure: String?
            for (i, file) in files.enumerated() {
                show(.working(total > 1 ? "\(i + 1)/\(total)" : "Saving"))
                do { saved.append(try await api.upload(file)) } catch { failure = "\(file.lastPathComponent): \(error.localizedDescription)" }
            }
            for link in links {
                show(.working(total > 1 ? "\(saved.count + 1)/\(total)" : "Saving"))
                do { saved.append(try await api.saveURL(link)) } catch { failure = error.localizedDescription }
            }
            for text in texts {
                do { saved.append(try await api.quickNote(text)) } catch { failure = error.localizedDescription }
            }
            if let failure {
                show(.failed(saved.isEmpty ? failure : "\(saved.count) saved. \(failure)"))
            } else {
                show(.done(saved.count == 1 ? "“\(saved[0])” added to Knowledge" : "\(saved.count) items added to Knowledge"))
            }
            await load()
        }
    }

    func open(_ path: String) {
        bridge?.open(path: path)
        setExpanded(false)
    }
}

// MARK: - Catatan lokal (app mandiri)

struct LocalNote: Codable, Identifiable, Equatable {
    let id: UUID
    var text: String
    let date: Date
}

@MainActor
final class LocalNotes: ObservableObject {
    @Published private(set) var items: [LocalNote] = []
    private let key = "notes.items"

    init() {
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode([LocalNote].self, from: data) {
            items = saved
        }
    }

    func add(_ text: String) {
        withAnimation(.notch) { items.insert(LocalNote(id: UUID(), text: text, date: Date()), at: 0) }
        items = Array(items.prefix(100))
        save()
    }

    func remove(_ note: LocalNote) {
        withAnimation(.notch) { items.removeAll { $0.id == note.id } }
        save()
    }

    func copy(_ note: LocalNote) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(note.text, forType: .string)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }

    // Untuk snapshot.
    func preview(_ texts: [String]) {
        items = texts.enumerated().map { LocalNote(id: UUID(), text: $1, date: Date().addingTimeInterval(Double(-$0) * 3600)) }
    }
}

// MARK: - Format waktu

enum Relative {
    private static let calendar = Calendar.current

    private static func formatter(_ id: String, _ en: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: Lang.english ? "en_US" : "id_ID")
        f.dateFormat = Lang.english ? en : id
        return f
    }

    private static func time(_ date: Date) -> String { formatter("HH.mm", "h:mm a").string(from: date) }
    private static func day(_ date: Date) -> String { formatter("EEE d MMM", "EEE MMM d").string(from: date) }

    /// "15 menit lagi", "Hari ini 14.00", "Besok", "Sen 29 Sep 10.00".
    static func long(_ due: Date, allDay: Bool, now: Date) -> String {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)
        if allDay {
            if calendar.isDate(due, inSameDayAs: now) { return L("Hari ini", "Today") }
            if let tomorrow, calendar.isDate(due, inSameDayAs: tomorrow) { return L("Besok", "Tomorrow") }
            return day(due)
        }
        let minutes = Int(due.timeIntervalSince(now) / 60)
        if minutes < 1 { return L("Sekarang", "Now") }
        if minutes < 60 { return L("\(minutes) menit lagi", "in \(minutes) min") }
        if minutes < 6 * 60 { return L("\(minutes / 60) jam lagi", "in \(minutes / 60) h") }
        if calendar.isDate(due, inSameDayAs: now) { return L("Hari ini", "Today") + " " + time(due) }
        if let tomorrow, calendar.isDate(due, inSameDayAs: tomorrow) { return L("Besok", "Tomorrow") + " " + time(due) }
        return "\(day(due)) \(time(due))"
    }

    /// Untuk sayap notch: "15m", "1j".
    static func short(_ due: Date, now: Date) -> String {
        let minutes = max(0, Int(due.timeIntervalSince(now) / 60))
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)" + L("j", "h")
    }

    /// "baru saja", "5 mnt lalu", "2 jam lalu", "Sen 29 Sep".
    static func ago(_ date: Date, now: Date = Date()) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return L("baru saja", "just now") }
        if minutes < 60 { return L("\(minutes) mnt lalu", "\(minutes) min ago") }
        if minutes < 24 * 60 { return L("\(minutes / 60) jam lalu", "\(minutes / 60) h ago") }
        return day(date)
    }
}

extension Animation {
    /// Pegas yang dipakai semua perubahan bentuk notch.
    static let notch = Animation.spring(response: 0.42, dampingFraction: 0.8)
    /// Pindah halaman: tanpa pantulan, supaya pindah cepat berkali-kali tidak menumpuk gerakan.
    static let tabSwitch = Animation.easeOut(duration: 0.16)
}

/// Warna aksen pilihan user (Pengaturan → Notch); nil = ungu Cognify bawaan.
enum AccentStyle {
    static var color: Color?
    static let fallback = Color(red: 0.56, green: 0.53, blue: 1.0)
}

extension Color {
    /// Ungu Cognify (#4f46e5) yang diterangkan supaya terbaca di atas hitam, atau warna aksen pilihan user.
    static var accent: Color { AccentStyle.color ?? AccentStyle.fallback }
}
