import AppKit
import SwiftUI

/// `cognify-notch --snapshot <folder>`: render setiap keadaan notch ke PNG dengan data contoh,
/// tanpa membuka jendela. Dipakai untuk memeriksa tampilan (bentuk, teks, tata letak) saat
/// mengembangkan; tidak dipakai app.
@MainActor
enum Snapshot {
    static func run(into folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Contoh di bawah mengubah pengaturan (disimpan ke UserDefaults); pulihkan semuanya setelah selesai supaya app asli tidak berubah.
        let defaults = UserDefaults.standard
        let backup = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix("prefs.") }
        let testImage = makeTestImage()
        defer {
            for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("prefs.") && backup[key] == nil { defaults.removeObject(forKey: key) }
            for (key, value) in backup { defaults.set(value, forKey: key) }
            if let testImage { BackgroundStore.clear(testImage) }
        }
        let now = Date()
        func iso(_ offset: TimeInterval) -> String {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.string(from: now.addingTimeInterval(offset))
        }
        let sample = NotchState(events: [
            NotchEvent(id: "1", kind: "reminder", title: "Bayar uang kas", subtitle: "Catatan harian", dueAt: iso(25 * 60), allDay: false, path: "/reminders"),
            NotchEvent(id: "2", kind: "deadline", title: "Laporan praktikum fotosintesis", subtitle: "Biologi XI", dueAt: iso(5 * 3600), allDay: false, path: "/reminders"),
            NotchEvent(id: "3", kind: "reminder", title: "Ulangan matematika bab 4", subtitle: "Jadwal ujian", dueAt: iso(26 * 3600), allDay: true, path: "/reminders"),
        ], overdue: 1, processing: 2)

        func make(app: Bool = false, _ configure: (NotchModel) -> Void) -> NotchModel {
            let m = NotchModel(bridge: nil, appMode: app)
            m.connected = true
            m.state = sample
            m.now = now
            configure(m)
            return m
        }

        let song = NowPlaying(title: "Ada Selamanya", artist: "For Revenge", album: "Perayaan Patah Hati", duration: 236,
                              elapsed: 81, rate: 1, timestamp: now, playing: true, bundle: "com.spotify.client")
        let calendarSample = [
            CalendarEvent(id: "k1", title: "Kelas online Fisika", start: now.addingTimeInterval(95 * 60), allDay: false, calendar: "Sekolah", color: .blue),
            CalendarEvent(id: "k2", title: "Latihan band", start: now.addingTimeInterval(7 * 3600), allDay: false, calendar: "Pribadi", color: .pink),
        ]
        let meetingSample = [
            CalendarEvent(id: "m1", title: "Kelas online Fisika", start: now.addingTimeInterval(4 * 60), end: now.addingTimeInterval(64 * 60), allDay: false,
                          calendar: "Sekolah", color: .blue, meeting: URL(string: "https://meet.google.com/abc-defg-hij")),
            CalendarEvent(id: "m2", title: "Latihan band", start: now.addingTimeInterval(7 * 3600), allDay: false, calendar: "Pribadi", color: .pink),
        ]
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardized
        let trayFiles = ["prd-erd.md", "static/favicon.png", "docs/PROGRESS.md", "src-tauri/icons/icon.png"].map { repo.appendingPathComponent($0) }
        var all = NotchModel.Features()
        all.calendar = true

        // Halaman Langit: lokasi UTC+7, terbit 05.25, terbenam 17.58.
        var zoneCal = Calendar(identifier: .gregorian)
        zoneCal.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!
        func skyHour(_ h: Double) -> Date { zoneCal.startOfDay(for: now).addingTimeInterval(h * 3600) }
        let sunSample = WeatherFeed.SunTimes(sunrise: skyHour(5 + 25.0 / 60), sunset: skyHour(17 + 58.0 / 60), nextSunrise: skyHour(29 + 25.0 / 60), offset: 7 * 3600)
        func sky(_ hour: Double, code: Int, temp: Int = 29, plusDays: Double = 0) -> NotchModel {
            make(app: true) {
                $0.expanded = true; $0.tab = .sky
                $0.weather.clockOverride = skyHour(hour).addingTimeInterval(plusDays * 86400)
                $0.weather.preview(.init(temperature: temp, code: code, place: "Jakarta", sun: sunSample))
            }
        }

        let cover: NSImage = {
            let img = NSImage(size: NSSize(width: 120, height: 120))
            img.lockFocus()
            NSGradient(colors: [NSColor(red: 0.85, green: 0.2, blue: 0.1, alpha: 1), NSColor(red: 0.95, green: 0.6, blue: 0.15, alpha: 1), NSColor(red: 0.2, green: 0.3, blue: 0.8, alpha: 1)])?.draw(in: NSRect(x: 0, y: 0, width: 120, height: 120), angle: 60)
            img.unlockFocus()
            return img
        }()
        let cases: [(String, NotchModel)] = [
            ("m1-musik-glow", make(app: true) { $0.expanded = true; $0.tab = .music; $0.media.preview(song, artwork: cover) }),
            ("sky9-fajar", sky(4.9, code: 0, temp: 24)),
            ("sky10-terbit", sky(5.5, code: 0, temp: 25)),
            ("sky11-pagi", sky(7.2, code: 1, temp: 27)),
            ("sky12-senja-akhir", sky(18.2, code: 0, temp: 28)),
            ("sky16-1834", sky(18 + 34.0 / 60, code: 0, temp: 28)),
            ("sky13-bulan-sabit", sky(21 + 24 * 0, code: 0, temp: 25, plusDays: -22)),
            ("sky14-bulan-separuh", sky(21, code: 0, temp: 25, plusDays: -15)),
            ("sky15-bulan-purnama", sky(21, code: 0, temp: 25, plusDays: -8)),
            ("sky1-siang-cerah", sky(12, code: 0, temp: 33)),
            ("sky2-senja", sky(17.7, code: 1)),
            ("sky3-malam", sky(22, code: 0, temp: 25)),
            ("sky4-hujan", sky(15, code: 63, temp: 24)),
            ("sky5-badai", sky(20, code: 95, temp: 23)),
            ("sky6-salju", sky(10, code: 73, temp: -2)),
            ("sky7-mendung", sky(13, code: 3, temp: 27)),
            ("sky8-kabut", sky(7.5, code: 45, temp: 12)),
            ("n1-musik-lirik", make(app: true) { $0.expanded = true; $0.tab = .music; $0.preview(level: nil, features: all); $0.media.preview(song, artwork: cover)
                $0.lyrics.preview(.synced(LyricsService.parse("[00:10.00]Morning folds the city light\n[00:20.00]into paper birds tonight\n[01:15.00]If I could be by your side\n[01:24.00]I'd give you all my seasons\n[01:33.00]every summer, every rain\n[01:41.00]calling out your name"))) }),
            ("n2-air", make(app: true) { $0.expanded = true; $0.tab = .water; $0.water.preview([(hour: 8, ml: 250), (hour: 9, ml: 250), (hour: 11, ml: 500), (hour: 13, ml: 250), (hour: 15, ml: 250)]) }),
            ("n2-air-en", make(app: true) { $0.expanded = true; $0.tab = .water; $0.water.preview([(hour: 8, ml: 250)]) }),
            ("n3-todo", make(app: true) { $0.expanded = true; $0.tab = .todo
                $0.todo.preview([
                    .init(id: UUID(), text: "Kumpul laporan praktikum", due: now.addingTimeInterval(2 * 3600)),
                    .init(id: UUID(), text: "Balas chat Dina", done: true, doneAt: now),
                    .init(id: UUID(), text: "Revisi esai bahasa", done: true, doneAt: now),
                    .init(id: UUID(), text: "Beli kertas folio", due: now.addingTimeInterval(-600)),
                ]) }),
            ("n4-mata", make(app: true) { $0.state = NotchState(events: [], overdue: 0, processing: 0) }),
            ("n5-mata-tidur", make(app: true) { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .sleep) }),
            ("n6-mata-menyapa", make(app: true) { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .hello) }),
            ("n7-kartu-charger", make(app: true) { $0.preview(notice: .charging(percent: 70, full: false)) }),
            ("n8-kartu-airpods", make(app: true) { $0.preview(notice: .audioConnected(name: "AirPods Pro milik Reinhard", battery: "L 80% R 75%")) }),
            ("n9-kartu-capslock", make(app: true) { $0.preview(notice: .capsLock(true)) }),
            ("na-kartu-internet", make(app: true) { $0.preview(notice: .network(false)) }),
            ("nb-alert-minum", make(app: true) { $0.expanded = true; $0.toast = .alert(title: "Waktunya minum", detail: "Hari ini 1 dari 2 L", action: .drink) }),
            ("o1-stopwatch", make(app: true) { $0.expanded = true; $0.tab = .clock
                $0.clock.preview(elapsed: 754.3, laps: [612.1, 301.7], countdowns: [
                    .init(id: UUID(), label: "10 menit", end: now.addingTimeInterval(372), total: 600),
                    .init(id: UUID(), label: "3 menit", end: now.addingTimeInterval(95), total: 180),
                ]) }),
            ("g10-wajah-lirik", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.state = nil; $0.preview(level: nil, features: all); $0.media.preview(song, artwork: cover)
                $0.lyrics.preview(.synced(LyricsService.parse("[00:10.00]Morning folds the city light\n[01:15.00]If I could be by your side\n[01:24.00]I'd give you all my seasons"))) }),
            ("o6-lirik-bawah", make(app: true) { $0.state = nil; $0.prefs.lyricsBelow = true; $0.preview(level: nil, features: all); $0.media.preview(song, artwork: cover)
                $0.lyrics.preview(.synced(LyricsService.parse("[00:10.00]Morning folds the city light\n[01:15.00]If I could be by your side\n[01:24.00]I'd give you all my seasons"))) }),
            ("o7-lirik-bawah-kapsul", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .pill; $0.prefs.lyricsBelow = true; $0.notchSize = CGSize(width: 84, height: 36); $0.state = nil; $0.preview(level: nil, features: all); $0.media.preview(song, artwork: cover); $0.clock.preview(elapsed: 83.2, laps: [], countdowns: [])
                $0.lyrics.preview(.synced(LyricsService.parse("[00:10.00]Morning folds the city light\n[01:15.00]If I could be by your side\n[01:24.00]I'd give you all my seasons"))) }),
            ("o2-sayap-lirik", make(app: true) { $0.state = nil; $0.preview(level: nil, features: all); $0.media.preview(song, artwork: cover)
                $0.lyrics.preview(.synced(LyricsService.parse("[00:10.00]Morning folds the city light\n[01:15.00]If I could be by your side\n[01:24.00]I'd give you all my seasons"))) }),
            ("o4-sayap-lagu-stopwatch", make(app: true) { $0.state = nil; $0.preview(level: nil, features: all); $0.media.preview(song, artwork: cover); $0.clock.preview(elapsed: 83.2, laps: [60.1, 41.7, 12.3], countdowns: []) }),
            ("o5-sayap-stopwatch-timer", make(app: true) { $0.state = nil; $0.preview(level: nil, features: all); $0.clock.preview(elapsed: 754.3, laps: [612.1, 301.7], countdowns: [.init(id: UUID(), label: "10 menit", end: now.addingTimeInterval(372), total: 600)]) }),
            ("o3-sayap-hitung-mundur", make(app: true) { $0.state = nil; $0.clock.preview(elapsed: 0, laps: [], countdowns: [.init(id: UUID(), label: "10 menit", end: now.addingTimeInterval(372), total: 600)]) }),
            ("o4-clipboard-sematan", make(app: true) { $0.expanded = true; $0.tab = .clipboard; $0.clipboard.preview(["https://meet.google.com/abc-defg-hij", "Rumus luas lingkaran: L = π × r²", "Nomor rekening kas kelas: 1234567890", "Bab 4 halaman 88 nomor 1-10"]) }),
            ("o5-cuaca-hitung", make(app: true) { $0.expanded = true; var f = all; f.weather = true; $0.preview(level: nil, features: f)
                $0.weather.preview(.init(temperature: 32, code: 2, place: "Jakarta")); $0.note = "1.250.000 * 3" }),
            ("s2-timer-jalan", make(app: true) { $0.expanded = true; $0.tab = .timer; $0.timer.start() }),
            ("i-app-beranda", make(app: true) { $0.expanded = true; $0.preview(level: nil, features: all); $0.media.preview(song); $0.calendar.preview(calendarSample) }),
            ("j-app-catatan", make(app: true) { $0.expanded = true; $0.tab = .notes; $0.notes.preview(["Beli kertas folio + map biru", "Ide lagu: bridge pakai akor Am-F-C-G", "Tanya Bu Rina soal remedial"]) }),
            ("k-app-seret", make(app: true) { $0.expanded = true; $0.dropTargeted = true }),
            ("l-app-kalender-mati", make(app: true) { $0.expanded = true }),
            ("a-beranda-media-kalender", make { $0.expanded = true; $0.preview(level: nil, features: all); $0.media.preview(song); $0.calendar.preview(calendarSample) }),
            ("b-sayap-media", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.media.preview(song) }),
            ("c-sayap-volume", make { $0.preview(level: .volume(0.62, muted: false)) }),
            ("r-clipboard", make(app: true) { $0.expanded = true; $0.tab = .clipboard; $0.clipboard.preview(["https://meet.google.com/abc-defg-hij", "Rumus luas lingkaran: L = π × r²", "Kumpul di gerbang sekolah jam 06.30 ya", "https://id.wikipedia.org/wiki/Fotosintesis", "Bab 4 halaman 88 nomor 1-10", "Nomor kelompok 3"]) }),
            ("s-timer-atur", make(app: true) { $0.expanded = true; $0.tab = .timer; $0.timer.preview(focus: 50, rest: 10) }),
            ("t-rapat-gabung", make(app: true) { $0.expanded = true; $0.preview(level: nil, features: all); $0.calendar.preview(meetingSample) }),
            ("u2-sayap-download-gagal", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(notice: .downloadFailed("Modul Biologi Bab 3.pdf")) }),
            ("u3-sayap-download-batal", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(notice: .downloadCanceled("Modul Biologi Bab 3.pdf")) }),
            ("u-sayap-download", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.downloads.preview(.init(name: "Modul Biologi Bab 3.pdf", percent: 42)) }),
            ("v-media-lengkap", make(app: true) { $0.expanded = true; $0.preview(level: nil, features: all); $0.media.preview(song) }),
            ("w-rapat-alert", make(app: true) { $0.expanded = true; $0.toast = .alert(title: "Kelas online Fisika", detail: "Mulai 5 menit lagi", action: .join(URL(string: "https://meet.google.com/abc")!)) }),
            ("x-besar-inggris", make(app: true) { $0.prefs.scale = 1.12; $0.expanded = true; $0.preview(level: nil, features: all); $0.calendar.preview(meetingSample) }),
            ("p-sayap-lagu-baru", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.media.preview(song); $0.preview(songBanner: "Ada Selamanya (Versi Akustik Live di Jakarta)") }),
            ("q-sayap-lagu-pendek", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.media.preview(song); $0.preview(songBanner: "Ada Selamanya") }),
            ("m-sayap-charger", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(notice: .charging(percent: 53, full: false)) }),
            ("n-sayap-airpods", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(notice: .audioConnected(name: "AirPods Pro milik Reinhard", battery: "L 80% R 75%")) }),
            ("o-sayap-baterai-lemah", make { $0.preview(notice: .lowBattery(percent: 10)) }),
            ("d-sayap-kecerahan", make { $0.preview(level: .brightness(0.35)) }),
            ("t-tools", make(app: true) { $0.expanded = true; $0.preview(level: nil, features: all); $0.tab = .tools; $0.media.preview(song) }),
            ("e-tray", make { $0.expanded = true; $0.tab = .tray; $0.tray.preview(trayFiles) }),
            ("f-seret-pilih", make { $0.expanded = true; $0.dropTargeted = true }),
            ("g-cermin", make { $0.expanded = true; $0.tab = .mirror }),
            ("h-pintasan", make { $0.expanded = true; $0.tab = .shortcuts; $0.shortcuts.preview(["Mode belajar", "Matikan notifikasi", "Buka Classroom", "Catat jam belajar", "Putar lo-fi"]) }),
            ("1-tertutup", make { $0.state = NotchState(events: [], overdue: 0, processing: 0) }),
            ("2-sayap-deadline", make { _ in }),
            ("3-terbuka-beranda", make { $0.expanded = true; $0.note = "Kumpul tugas biologi besok jam 10" }),
            ("4-terbuka-timer", make { $0.expanded = true; $0.tab = .timer; $0.timer.start(); $0.timer.pause() }),
            ("6-tersimpan", make { $0.expanded = true; $0.toast = .done("“Bab 2 Fotosintesis” masuk Knowledge") }),
            ("7-timer-selesai", make { $0.expanded = true; $0.toast = .alert(title: "Waktu fokus selesai", detail: "Istirahat 5 menit dulu, lalu lanjut lagi.", action: .startTimer("Mulai istirahat")) }),
            ("8-sayap-timer", make { $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.timer.start() }),
            ("n8-menempel-diam", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.prefs.floatingStyle = .attached; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("n9-menempel-lagu", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.prefs.floatingStyle = .attached; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.media.preview(song) }),
            ("n10-melayang-lagu", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: NotchController.floatingHeight); $0.prefs.floatingStyle = .attached; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.media.preview(song) }),
            ("n7-kepala-mengambang", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("g1-notch-sempit", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .attached; $0.notchSize = CGSize(width: 84, height: 24); $0.timer.reset(); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.prefs.notchWidth = 84; $0.preview(emotion: .happy) }),
            ("g2-pil-diam", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .pill; $0.notchSize = CGSize(width: 84, height: 36); $0.timer.reset(); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("g3-pil-timer", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .pill; $0.notchSize = CGSize(width: 84, height: 36); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.timer.start() }),
            ("g4-wajah-diam", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.timer.reset(); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("g5-wajah-lagu-timer", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.timer.start(); $0.media.preview(song, artwork: cover) }),
            ("g6-wajah-charging", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.timer.reset(); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(notice: .charging(percent: 82, full: false)) }),
            ("g7-wajah-volume", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.timer.reset(); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(level: .volume(0.6, muted: false)) }),
            ("g8-wajah-musik", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.timer.reset(); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.media.preview(song, artwork: cover) }),
            ("g9-wajah-timer", make(app: true) { $0.hasNotch = false; $0.prefs.floatingStyle = .head; $0.notchSize = CGSize(width: 84, height: 36); $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.timer.reset(); $0.timer.start() }),
            ("9-tanpa-notch", make { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.expanded = true }),
            // Notch diam ikut tema. Urutannya terakhir: pengaturan yang diubah di sini ikut terbaca model berikutnya.
            ("p1-diam-gradien", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.prefs.floatingStyle = .attached; $0.prefs.bgMode = .gradient; $0.prefs.bgColorHex = "#2a1550"; $0.prefs.bgColor2Hex = "#c0392b"; $0.prefs.bgAngle = 0; $0.prefs.idleThemed = true; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("p2-diam-gambar", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.prefs.floatingStyle = .attached; if let name = testImage { $0.prefs.bgImageName = name }; $0.prefs.bgMode = .image; $0.prefs.bgDim = 0.2; $0.prefs.idleThemed = true; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("p3-poni-gambar", make(app: true) { $0.hasNotch = true; $0.notchSize = CGSize(width: 220, height: 32); $0.prefs.bgMode = .image; $0.prefs.idleThemed = true; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
            ("p4-diam-mati", make(app: true) { $0.hasNotch = false; $0.notchSize = CGSize(width: 190, height: 24); $0.prefs.floatingStyle = .attached; $0.prefs.bgMode = .gradient; $0.prefs.idleThemed = false; $0.state = NotchState(events: [], overdue: 0, processing: 0); $0.preview(emotion: .happy) }),
        ]
        // Kartu pilihan gaya di Pengaturan.
        let chooser = ImageRenderer(content: NotchStyleChooser(prefs: make { _ in }.prefs, physicalNotch: false)
            .frame(width: 480).padding(12).background(Color(white: 0.1)).environment(\.colorScheme, .dark).environment(\.snapshot, true))
        chooser.scale = 2
        if let image = chooser.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("z-pilih-gaya.png"))
        }
        // Lembar semua ekspresi: mata di notch (kiri) dan kepala bulat saat mengambang (kanan).
        do {
            let faces = Emotion.allCases.map { e -> (Emotion, Face) in let f = Face(); f.preview(e); return (e, f) }
            let sheet = LazyVGrid(columns: Array(repeating: GridItem(.fixed(190), spacing: 10), count: 4), spacing: 10) {
                ForEach(0..<faces.count, id: \.self) { i in
                    VStack(spacing: 6) {
                        HStack(spacing: 18) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black)
                                HStack(spacing: 40) { Eye(face: faces[i].1, right: false); Eye(face: faces[i].1, right: true) }
                            }.frame(width: 110, height: 32)
                            Circle().fill(Color.black).frame(width: 42, height: 42)
                                .overlay(FaceHead(face: faces[i].1))
                        }
                        Text("\(faces[i].0)").font(.system(size: 10, design: .monospaced)).foregroundStyle(.white)
                    }
                    .padding(8)
                }
            }
            .padding(14)
            .background(Color(white: 0.3))
            .environment(\.snapshot, true)
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 2
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("z-ekspresi.png"))
            }
        }
        // Playground skin Mimik (tata letak saja: pratinjau web tidak ikut tergambar oleh ImageRenderer).
        do {
            let skins = SkinManager(model: make(app: true) { _ in })
            skins.persists = false
            skins.savePreset(named: "Malam ungu"); skins.mimik.preset = "acid"; skins.mimik.skin = "#0b0f00"; skins.mimik.ink = "#c6ff00"; skins.mimik.ring = "#4a5a00"; skins.mimik.mood = "excited"; skins.mimik.glow = true
            let info = SkinInfo(id: "mimik", name: "CogniFace", desc: "", width: 180, height: 180, cursor: true, audio: false, notch: false, anchor: "bottom-right", entry: "index.html", folder: URL(fileURLWithPath: "/tmp"))
            let sheet = MimikPlayground(skins: skins, info: info).frame(width: 560).padding(20).background(Color(white: 0.16)).environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 2
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("z-skin-mimik.png"))
            }
        }
        // Ikon kategori Pengaturan: ukuran sidebar (26) dan header (64).
        for (name, model) in cases {
            let view = ZStack(alignment: .top) {
                // Latar menyerupai menu bar + desktop supaya bentuk notch hitam terlihat.
                LinearGradient(colors: [Color(white: 0.32), Color(white: 0.22)], startPoint: .top, endPoint: .bottom)
                Rectangle().fill(Color(white: 0.85)).frame(height: model.notchSize.height).opacity(0.9)
                NotchRoot(model: model).environment(\.snapshot, true)
            }
            .frame(width: NotchController.windowSize.width, height: NotchController.windowSize.height)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: folder.appendingPathComponent("\(name).png"))
            }
            model.timer.reset()
        }
        // Baris halaman saat diarahkan kursor.
        let dock = ZStack(alignment: .bottom) {
            Color.black
            PageDock(tabs: NotchModel.Tab.allCases, current: .music, select: { _ in }, preview: true).padding(.bottom, 12)
        }
        .frame(width: 520, height: 90)
        .environment(\.colorScheme, .dark)
        .environment(\.snapshot, true)
        let renderer = ImageRenderer(content: dock)
        renderer.scale = 2
        if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("z-dock-hover.png"))
        }
        print("snapshot → \(folder.path)")
    }

    /// Gambar uji (gradien dengan bentuk) disalin lewat penyimpan latar asli; mengembalikan nama berkasnya.
    private static func makeTestImage() -> String? {
        let size = NSSize(width: 640, height: 320)
        let image = NSImage(size: size)
        image.lockFocus()
        NSGradient(colors: [NSColor(red: 0.1, green: 0.5, blue: 0.9, alpha: 1), NSColor(red: 0.95, green: 0.45, blue: 0.2, alpha: 1)])?.draw(in: NSRect(origin: .zero, size: size), angle: 20)
        NSColor.white.withAlphaComponent(0.75).setFill()
        NSBezierPath(ovalIn: NSRect(x: 120, y: 90, width: 200, height: 200)).fill()
        NSColor(white: 0.1, alpha: 0.8).setFill()
        NSBezierPath(roundedRect: NSRect(x: 380, y: 60, width: 200, height: 120), xRadius: 24, yRadius: 24).fill()
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cn-snapshot-test.png")
        try? png.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return BackgroundStore.importImage(from: url)
    }
}
