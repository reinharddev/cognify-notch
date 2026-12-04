import AppKit
import CoreAudio
import CoreMediaIO
import IOKit.pwr_mgt
import SwiftUI
import Vision

/// Alat sekali klik: jaga layar tetap menyala, teks dari layar, pengambil warna, screenshot ke rak,
/// dan tanda mikrofon/kamera dipakai. Semuanya di Mac ini, tanpa jaringan.

// MARK: - Jaga tetap menyala

@MainActor
final class KeepAwake: ObservableObject {
    @Published private(set) var active = false
    /// Nil saat aktif = sampai dimatikan.
    @Published private(set) var until: Date?

    private var assertion: IOPMAssertionID = 0
    private var timer: Foundation.Timer?

    func start(minutes: Int?) {
        stop()
        guard IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                          "Cognify Notch: keep awake" as CFString, &assertion) == kIOReturnSuccess else { return }
        active = true
        guard let minutes else { return }
        until = Date().addingTimeInterval(TimeInterval(minutes * 60))
        // Jam dinding, bukan jeda: Mac yang sempat tidur paksa tetap berakhir tepat waktu.
        let timer = Foundation.Timer(fire: until!, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        until = nil
        if active { IOPMAssertionRelease(assertion) }
        active = false
    }
}

// MARK: - Teks dan warna dari layar

enum ScreenGrab {
    /// Izin Rekam Layar. Bila belum ada, macOS menampilkan permintaannya (sekali).
    static func allowed() -> Bool { CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() }

    /// Pengguna memblok area dengan pemilih bawaan macOS; nil bila dibatalkan.
    static func selectArea() async -> URL? {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cn-grab-\(UUID().uuidString).png")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        task.arguments = ["-i", "-x", file.path]
        let ran: Bool = await withCheckedContinuation { continuation in
            task.terminationHandler = { _ in continuation.resume(returning: true) }
            do { try task.run() } catch { task.terminationHandler = nil; continuation.resume(returning: false) }
        }
        return ran && FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Teks pada gambar, baris demi baris; nil bila tidak ada.
    static func text(in file: URL) async -> String? {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(url: file).perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            return text.isEmpty ? nil : text
        }.value
    }

    /// Isi kode QR (atau kode batang) pertama pada gambar.
    static func code(in file: URL) async -> String? {
        await Task.detached(priority: .userInitiated) {
            let request = VNDetectBarcodesRequest()
            try? VNImageRequestHandler(url: file).perform([request])
            return (request.results ?? []).compactMap(\.payloadStringValue).first
        }.value
    }

    static func hex(_ color: NSColor) -> String? {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        let byte = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }
}

extension NotchModel {
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Pengguna memblok area layar; gambarnya diberikan ke `handle` lalu dihapus.
    private func grab(_ handle: @escaping (URL) async -> Void) {
        setExpanded(false)
        guard ScreenGrab.allowed() else {
            show(.alert(title: "Screen Recording is off", detail: "Allow it in System Settings, then reopen Cognify Notch.", action: nil))
            return
        }
        Task {
            guard let file = await ScreenGrab.selectArea() else { return }
            defer { try? FileManager.default.removeItem(at: file) }
            await handle(file)
        }
    }

    func copyTextFromScreen() {
        grab { [self] file in
            show(.working("Reading…"))
            // Pemakaian pertama: macOS menyiapkan model pengenal teks dulu (puluhan detik, sekali saja).
            let slow = Task {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if !Task.isCancelled { show(.working("First time…")) }
            }
            let found = await ScreenGrab.text(in: file)
            slow.cancel()
            guard let text = found else {
                show(.alert(title: "No text found", detail: "Try selecting a larger area.", action: nil))
                return
            }
            copy(text)
            show(.done("Text copied"))
        }
    }

    /// Isinya hanya disalin dan ditampilkan, tidak dibuka: tautan di QR bisa menipu.
    func scanCodeFromScreen() {
        grab { [self] file in
            guard let code = await ScreenGrab.code(in: file) else {
                show(.alert(title: "No QR code found", detail: "Select the whole code with a little margin.", action: nil))
                return
            }
            copy(code)
            show(.alert(title: "QR copied", detail: code, action: nil))
        }
    }

    func startCleaning() {
        setExpanded(false)
        if !CleaningMode.shared.start() {
            DockWindows.requestTrust()
            show(.alert(title: "Accessibility is off", detail: "Allow it in System Settings to lock the keyboard, then try again.", action: nil))
        }
    }

    func pickColor() {
        setExpanded(false)
        NSColorSampler().show { [weak self] color in
            guard let self, let hex = color.flatMap(ScreenGrab.hex) else { return }
            MainActor.assumeIsolated {
                self.copy(hex)
                self.show(.done("\(hex) copied"))
            }
        }
    }
}

// MARK: - Mode bersih-bersih

/// Keyboard ditahan dan layar digelapkan supaya aman dilap. Keluar hanya dengan menahan tombol di layar.
/// Tombol daya tidak bisa ditahan. Bila app mati, tahanan keyboard ikut hilang.
@MainActor
final class CleaningMode {
    static let shared = CleaningMode()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var windows: [NSWindow] = []

    /// False bila izin Aksesibilitas belum ada; saat itu layar tidak digelapkan.
    func start() -> Bool {
        guard tap == nil else { return true }
        // 14 = NX_SYSDEFINED: tombol volume, kecerahan, dan media.
        let types: [UInt32] = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue, CGEventType.flagsChanged.rawValue, 14]
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: types.reduce(0) { $0 | 1 << $1 },
                                          callback: { _, type, event, _ in
            guard type == .tapDisabledByTimeout || type == .tapDisabledByUserInput else { return nil }
            MainActor.assumeIsolated { CleaningMode.shared.resume() }
            return Unmanaged.passUnretained(event)
        }, userInfo: nil) else { return false }
        self.tap = tap
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        windows = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            window.contentView = FirstClickView(rootView: CleaningView { [weak self] in self?.stop() })
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            return window
        }
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        windows.forEach { $0.close() }
        windows = []
    }

    private func resume() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}

/// App ini tidak aktif saat layar gelap, jadi klik pertama harus langsung kena.
private final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct CleaningView: View {
    let done: () -> Void
    @State private var holding = false

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Text("Keyboard locked. Wipe away.").font(.system(size: 22, weight: .semibold, design: .rounded))
            Text("Press and hold the button to unlock.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
            Text(holding ? "Keep holding…" : "Hold to unlock")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.s)
                .background(Capsule().fill(.white.opacity(holding ? 0.3 : 0.14)))
                .contentShape(Capsule())
                .onLongPressGesture(minimumDuration: 1, perform: done) { holding = $0 }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}

// MARK: - Screenshot ke rak

/// Memantau folder tujuan screenshot; hanya file yang ditandai macOS sebagai screenshot yang diteruskan.
@MainActor
final class ScreenshotWatcher {
    var onShot: ((URL) -> Void)?
    var onDenied: (() -> Void)?

    private var source: DispatchSourceFileSystemObject?
    private var since = Date()
    private var seen: Set<String> = []

    static var folder: URL {
        if let path = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location") {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    func setEnabled(_ enabled: Bool, folder override: URL? = nil) {
        guard enabled else {
            source?.cancel()
            source = nil
            return
        }
        guard source == nil else { return }
        let folder = override ?? Self.folder
        // Membaca isinya sekali memunculkan permintaan izin folder dari macOS.
        guard (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil else { onDenied?(); return }
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { onDenied?(); return }
        since = Date()
        seen = []
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.scan(folder) } }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
    }

    private func scan(_ folder: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey],
                                                                  options: .skipsHiddenFiles)) ?? []
        for file in files where !seen.contains(file.lastPathComponent) {
            guard let created = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate, created >= since,
                  getxattr(file.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0 else { continue }
            seen.insert(file.lastPathComponent)
            onShot?(file)
        }
    }
}

// MARK: - Mikrofon dan kamera dipakai

@MainActor
final class CaptureWatch: ObservableObject {
    @Published private(set) var micInUse = false
    @Published private(set) var cameraInUse = false
    @Published private(set) var muted = false

    private var watching = false
    private var mic = AudioObjectID(kAudioObjectUnknown)
    private var cameras: [CMIOObjectID] = []
    /// Perangkat yang sudah dipasangi pendengar. Pendengar dipasang sekali dan tidak dilepas: pelepasan
    /// blok Swift lewat Core Audio tidak bisa diandalkan, jadi mematikan cukup dengan mengabaikan kabarnya.
    private var bound: Set<UInt32> = []
    /// Volume sebelum dibisukan, untuk perangkat yang tidak punya sakelar bisu.
    private var volumeBefore: Float32?
    private var mutedByUs = false
    private lazy var micChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in MainActor.assumeIsolated { self?.update() } }
    private lazy var cameraChanged: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in MainActor.assumeIsolated { self?.update() } }

    init() {
        // Mikrofon tidak ditinggal bisu setelah app ditutup.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.mutedByUs == true { self?.setMuted(false) } }
        }
        mic = Self.defaultInput()
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != watching else { return }
        watching = enabled
        guard enabled else {
            micInUse = false
            cameraInUse = false
            return
        }
        // Daftar perangkat: sekali saja, ditandai dengan id objek sistem.
        if bound.insert(UInt32(kAudioObjectSystemObject)).inserted {
            var input = Self.address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
            var list = Self.cameraAddress(kCMIOHardwarePropertyDevices)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &input, .main, micChanged)
            CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &list, .main, cameraChanged)
        }
        update()
    }

    /// Mikrofon bawaan atau daftar kamera bisa berganti: pasang pendengar yang belum ada, lalu baca.
    private func update() {
        guard watching else { return }
        mic = Self.defaultInput()
        var micRunning = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal)
        if bound.insert(mic).inserted {
            var mute = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
            AudioObjectAddPropertyListenerBlock(mic, &micRunning, .main, micChanged)
            if AudioObjectHasProperty(mic, &mute) { AudioObjectAddPropertyListenerBlock(mic, &mute, .main, micChanged) }
        }
        micInUse = Self.read(mic, &micRunning, UInt32(0)) != 0
        readMute()

        cameras = Self.cameraList()
        var running = Self.cameraAddress(kCMIODevicePropertyDeviceIsRunningSomewhere)
        // Id kamera dan id audio ruangnya terpisah; digeser supaya tidak bertabrakan di `bound`.
        for camera in cameras where bound.insert(camera | 1 << 31).inserted {
            CMIOObjectAddPropertyListenerBlock(camera, &running, .main, cameraChanged)
        }
        cameraInUse = cameras.contains { camera in
            var value: UInt32 = 0
            var used: UInt32 = 0
            return CMIOObjectGetPropertyData(camera, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &value) == noErr && value != 0
        }
    }

    // Mikrofon

    /// Keadaan bisu saat ini, juga bila tanda mikrofonnya dimatikan.
    func refresh() {
        mic = Self.defaultInput()
        readMute()
    }

    func toggleMute() {
        refresh()
        setMuted(!muted)
    }

    private func setMuted(_ value: Bool) {
        var mute = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        var volume = Self.address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeInput)
        var settable = DarwinBoolean(false)
        let size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectHasProperty(mic, &mute), AudioObjectIsPropertySettable(mic, &mute, &settable) == noErr, settable.boolValue {
            var flag: UInt32 = value ? 1 : 0
            AudioObjectSetPropertyData(mic, &mute, 0, nil, size, &flag)
        } else if AudioObjectHasProperty(mic, &volume) {
            var level: Float32 = value ? 0 : volumeBefore ?? 0.75
            if value { volumeBefore = Self.read(mic, &volume, Float32(0.75)) }
            AudioObjectSetPropertyData(mic, &volume, 0, nil, size, &level)
        }
        readMute()
        mutedByUs = value && muted
    }

    private func readMute() {
        var mute = Self.address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeInput)
        var volume = Self.address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeInput)
        muted = (AudioObjectHasProperty(mic, &mute) && Self.read(mic, &mute, UInt32(0)) != 0)
            || (AudioObjectHasProperty(mic, &volume) && Self.read(mic, &volume, Float32(1)) == 0)
    }

    private static func defaultInput() -> AudioObjectID {
        var input = address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal)
        return read(AudioObjectID(kAudioObjectSystemObject), &input, AudioObjectID(kAudioObjectUnknown))
    }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(_ object: AudioObjectID, _ address: inout AudioObjectPropertyAddress, _ fallback: T) -> T {
        var value = fallback
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) { AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) }
        return status == noErr ? value : fallback
    }

    // Kamera (hanya status dipakai/tidak; tidak membuka kamera, jadi tanpa izin Kamera)

    private static func cameraAddress(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private static func cameraList() -> [CMIOObjectID] {
        var list = cameraAddress(kCMIOHardwarePropertyDevices)
        var size: UInt32 = 0
        var used: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else { return [] }
        var found = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &list, 0, nil, size, &used, &found) == noErr else { return [] }
        return found
    }
}

// MARK: - Halaman

struct ToolsPanel: View {
    let model: NotchModel
    @ObservedObject var awake: KeepAwake
    @ObservedObject var capture: CaptureWatch

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            column {
                SectionLabel(text: "Keep awake")
                FlowLayout(spacing: 6) {
                    if awake.active {
                        Text(awake.until.map { "Awake until " + $0.formatted(date: .omitted, time: .shortened) } ?? "Awake until you stop it")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.accent)
                        Button("Stop") { awake.stop() }.buttonStyle(PillButtonStyle(prominent: true))
                    } else {
                        ForEach([(30, "30 min"), (60, "1 hour")], id: \.0) { minutes, title in
                            Button(title) { awake.start(minutes: minutes) }.buttonStyle(PillButtonStyle(prominent: false))
                        }
                        Button("Until I stop") { awake.start(minutes: nil) }.buttonStyle(PillButtonStyle(prominent: false))
                    }
                }
                SectionLabel(text: "Screen")
                FlowLayout(spacing: 6) {
                    tool("Copy text", "text.viewfinder", "Drag over any area; its text is copied") { model.copyTextFromScreen() }
                    tool("Scan QR", "qrcode.viewfinder", "Drag over a QR code; its content is copied") { model.scanCodeFromScreen() }
                    tool("Pick color", "eyedropper", "Click any pixel; its hex code is copied") { model.pickColor() }
                }
            }
            column {
                SectionLabel(text: "Microphone")
                Button { capture.toggleMute() } label: {
                    Label(capture.muted ? "Unmute" : "Mute", systemImage: capture.muted ? "mic.slash.fill" : "mic.fill")
                }
                .buttonStyle(PillButtonStyle(prominent: capture.muted))
                .help("Mutes the Mac's input device for every app")
                SectionLabel(text: "Mac")
                tool("Clean keyboard", "sparkles", "Locks the keyboard and blacks out the screen for wiping") { model.startCleaning() }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { capture.refresh() }
    }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tool(_ title: String, _ icon: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon) }.buttonStyle(PillButtonStyle(prominent: false)).help(help)
    }
}
