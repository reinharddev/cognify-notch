import NotchTime
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Mode snapshot

private struct SnapshotKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Render ke gambar (Snapshot.swift): ImageRenderer tidak bisa menggambar komponen AppKit
    /// (kolom teks, spinner, area drop), jadi diganti gambar biasa.
    var snapshot: Bool {
        get { self[SnapshotKey.self] }
        set { self[SnapshotKey.self] = newValue }
    }
}

// MARK: - Bentuk notch

/// Notch MacBook: sudut atas melengkung ke luar (menyatu dengan tepi layar), sudut bawah membulat.
struct NotchShape: Shape {
    var top: CGFloat
    var bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + top, y: r.minY + top), control: CGPoint(x: r.minX + top, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + top, y: r.maxY - bottom))
        p.addQuadCurve(to: CGPoint(x: r.minX + top + bottom, y: r.maxY), control: CGPoint(x: r.minX + top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top - bottom, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - top, y: r.maxY - bottom), control: CGPoint(x: r.maxX - top, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - top, y: r.minY + top))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - top, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Akar

struct NotchRoot: View {
    @ObservedObject var model: NotchModel
    @Environment(\.snapshot) private var snapshot

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.topInset)
            ZStack(alignment: .top) {
                // Tema kaca mencakup notch terbuka dan tertutup, termasuk sayap dengan mata.
                let glass = model.prefs.activeTheme == .glass
                bodyShape.fill(Color.black)
                    .shadow(color: .black.opacity(glass ? 0 : model.expanded ? 0.45 : model.headMode ? 0.35 : 0), radius: model.headMode ? 6 : 16, y: model.headMode ? 2 : 6)
                    .opacity(glass ? 0 : 1)
                    // Pendar tipis warna aksen saat tertutup (bila dinyalakan).
                    .shadow(color: Color.accent.opacity(!model.prefs.idleGlow || model.expanded || glass || model.live == nil ? 0 : 0.35), radius: 8, y: 2)
                // Latar kustom (warna, gradien, gambar): panel terbuka, notch melayang, dan notch diam (bila "Notch diam ikut tema" menyala).
                if model.prefs.customBackgroundActive && (model.expanded || model.detached || model.prefs.idleThemed) && !model.headMode {
                    CustomBackground(prefs: model.prefs)
                        .clipShape(bodyShape)
                        .transition(.opacity)
                }
                if glass {
                    GlassSurface(shape: bodyShape, tint: model.prefs.glassTintValue, color: model.prefs.glassColor,
                                 distortion: model.prefs.glassDistortionValue)
                        .transition(.opacity)
                }
                if model.expanded && model.tab == .sky {
                    // Latar langit hanya di halaman Langit, penuh sampai ke atas.
                    SkyBackground(weather: model.weather, glass: glass)
                        .clipShape(bodyShape)
                        .opacity(glass ? 0.94 : 1) // tema kaca: langit sedikit bening, kaca di belakangnya tetap terasa
                        .transition(.opacity)
                    if glass {
                        GlassLens(shape: bodyShape)
                        GlassSheen(shape: bodyShape, distortion: min(model.prefs.glassDistortionValue, 0.4))
                            .transition(.opacity)
                    }
                }
                content
                    .id(model.prefs.accentHex) // ganti warna aksen: gambar ulang semua isi
                    .padding(.horizontal, model.expanded ? (model.detached ? 20 : 12) : model.headMode ? 0 : 6) // di dalam lengkungan atas
                    .padding(.top, model.expanded && model.detached ? 12 : 0)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .clipShape(bodyShape)
            }
            .frame(width: model.size.width, height: model.size.height)
            // Di luar bentuk notch supaya cincin dan lencana tidak ikut terpotong.
            .overlay { if model.headMode { FaceExtras(model: model) } }
            // Kapsul melayang: lirik di kapsul kecil di bawahnya.
            .overlay(alignment: .bottom) {
                if model.lyricRow && model.detached {
                    WingLyricLine(lyrics: model.lyrics, media: model.media, centered: true)
                        .frame(width: NotchModel.lyricBubbleWidth)
                        .padding(.horizontal, Theme.Space.s)
                        .frame(height: 22)
                        .background(Capsule().fill(.black.opacity(0.9)))
                        .fixedSize()
                        .offset(y: 28)
                        .opacity(model.lyricHidden ? 0 : 1)
                        .animation(.easeOut(duration: 0.2), value: model.lyricHidden)
                        .allowsHitTesting(false)
                }
            }
            .offset(x: model.shapeOffset + model.edgeShift.width, y: model.edgeShift.height + (model.autoHidden ? -(model.size.height + 12) : 0))
            .opacity(model.autoHidden ? 0 : 1)
            .animation(.easeInOut(duration: 0.4), value: model.tab == .sky)
            .animation(.notch, value: model.lyricRow)
            .animation(.easeOut(duration: 0.2), value: model.lyricHidden)
            .animation(.notch, value: model.showsLyricBubble) // wajah bergeser halus saat lirik muncul atau hilang
            .animation(.notch, value: model.expanded) // menutup saat pindah tab tetap meluncur, tidak melompat
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .onChange(of: model.dropTargeted) { targeted in
            if targeted { model.setExpanded(true) }
        }
    }

    private var bodyShape: AnyShape {
        if model.headMode { return AnyShape(Circle()) }
        if model.detached {
            let r = model.expanded ? max(16, CGFloat(model.prefs.roundness)) : model.size.height / 2
            return AnyShape(RoundedRectangle(cornerRadius: r, style: .continuous))
        }
        return AnyShape(NotchShape(top: model.expanded ? 12 : 6, bottom: model.expanded ? CGFloat(model.prefs.roundness) : 12))
    }

    @ViewBuilder private var content: some View {
        if model.headMode {
            FaceHead(face: model.face, diameter: NotchModel.headSize)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
        } else if model.expanded {
            // Ukuran "Besar": isi digambar pada ukuran normal lalu diperbesar dari atas.
            let scale = model.scale
            ExpandedView(model: model)
                .frame(width: (model.expandedBox.width - (model.detached ? 40 : 24)) / scale, height: model.expandedBox.height / scale)
                .scaleEffect(scale, anchor: .top)
                .frame(width: model.expandedBox.width - (model.detached ? 40 : 24), height: model.expandedBox.height, alignment: .top)
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)).animation(.notch.delay(0.06)),
                    removal: .opacity.animation(.easeIn(duration: 0.2))
                ))
        } else if let card = model.card {
            NoticeCard(card: card, notchHeight: model.notchSize.height, gap: model.notchSize.width,
                       face: model.features.companion && model.hasNotch ? model.face : nil)
                .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
        } else if let live = model.live {
            let pair = model.livePair
            LiveWings(live: pair?.left ?? live, others: pair?.right ?? [], clock: model.clock, gap: model.barGap, wings: model.wings, media: model.media,
                      spectrum: model.spectrum, face: model.face, lyrics: model.lyrics, spread: model.lyricRow && !model.detached, onBannerDone: { model.endSongBanner($0) })
                .frame(height: model.notchSize.height)
                .padding(.bottom, model.lyricRow && !model.detached && !model.lyricHidden ? NotchModel.lyricRowHeight : 0)
                .overlay(alignment: .bottom) {
                    if model.lyricRow && !model.detached && !model.lyricHidden {
                        WingLyricLine(lyrics: model.lyrics, media: model.media, centered: true)
                            .padding(.horizontal, Theme.Space.m)
                            .frame(height: NotchModel.lyricRowHeight)
                            .transition(.opacity)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }
}

// MARK: - Sayap saat tertutup

/// Tambahan gaya wajah melayang: cincin progres di sekeliling, lencana aktivitas, dan penghitung sisanya.
struct FaceExtras: View {
    @ObservedObject var model: NotchModel

    private var activities: [NotchModel.Live] { model.steadyLives }

    private var ring: (value: Double, tint: Color)? {
        if let percent = model.chargingPercent { return (Double(percent) / 100, .green) }
        if let level = model.live?.level { return (level, .accent) }
        if model.timer.running { return (model.timer.progress, model.timer.mode == .focus ? .accent : .green) }
        return nil
    }

    var body: some View {
        ZStack {
            Color.clear // tanpa ini wadah mengempis saat tidak ada cincin, dan lencana pindah ke tengah
            if let ring {
                Circle().stroke(Theme.track, lineWidth: 3)
                Circle().trim(from: 0, to: ring.value)
                    .stroke(ring.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(-3)
        .overlay(alignment: .bottomTrailing) { badge.offset(x: 4, y: 3) }
        .overlay(alignment: .topTrailing) {
            if activities.count > 2 {
                Text("+\(activities.count - 2)").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 4).background(Capsule().fill(.white)).offset(x: 6, y: -4)
            }
        }
        .overlay(alignment: .leading) { lyricBubble.offset(x: NotchModel.headSize + Theme.Space.m) }
        .allowsHitTesting(false)
    }

    /// Wajah tidak punya sayap, jadi baris lirik tampil sebagai gelembung di sampingnya.
    @ViewBuilder private var lyricBubble: some View {
        if model.showsLyricBubble {
            WingLyricLine(lyrics: model.lyrics, media: model.media)
                .frame(width: NotchModel.lyricBubbleWidth - 2 * Theme.Space.s)
                .padding(.horizontal, Theme.Space.s)
                .frame(height: 26)
                .background(Capsule().fill(.black))
                .fixedSize()
                .transition(.opacity.combined(with: .scale(scale: 0.6, anchor: .leading)))
        }
    }

    @ViewBuilder private var badge: some View {
        if model.chargingPercent != nil {
            dot("bolt.fill", .green)
        } else if let live = model.live, live.level != nil {
            dot(live.icon, live.tint)
        } else if activities.contains(where: \.media) {
            Artwork(media: model.media, size: 16).clipShape(Circle())
        } else if model.timer.running {
            // Sisa menit timer; cincinnya sudah menunjukkan kemajuan.
            Text("\(Int((model.timer.remaining / 60).rounded(.up)))").font(.system(size: 8.5, weight: .bold).monospacedDigit())
                .frame(width: 16, height: 16)
                .background(Circle().fill(.black))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.25)))
        } else if let first = activities.first {
            dot(first.icon, first.tint)
        }
    }

    private func dot(_ icon: String, _ tint: Color) -> some View {
        Image(systemName: icon).font(.system(size: 8, weight: .bold)).foregroundStyle(tint)
            .frame(width: 16, height: 16)
            .background(Circle().fill(.black))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.25)))
    }
}

struct LiveWings: View {
    let live: NotchModel.Live
    /// Aktivitas lain yang berjalan bersamaan: tampil di sayap kanan (bergantian bila lebih dari satu).
    var others: [NotchModel.Live] = []
    var clock: ClockTools? = nil
    let gap: CGFloat
    let wings: (left: CGFloat, right: CGFloat)
    @ObservedObject var media: MediaMonitor
    let spectrum: Spectrum
    var face: Face? = nil
    var lyrics: LyricsService? = nil
    /// Baris lirik di bawah: isi sayap dirapatkan ke tepi.
    var spread = false
    var onBannerDone: (String) -> Void = { _ in }

    /// Mata mengecil bersama sayapnya supaya tidak terpotong.
    private var eyeScale: CGFloat { min(1, max(0.75, (min(wings.left, wings.right) - 6) / 24)) }

    var body: some View {
        if live.eyes {
            // Notch fisik sebagai wajah: satu mata di tiap sisinya.
            HStack(spacing: 0) {
                if let face {
                    Eye(face: face, right: false).scaleEffect(eyeScale, anchor: .trailing).frame(width: max(0, wings.left - 6), alignment: .trailing)
                    Color.clear.frame(width: gap)
                    Eye(face: face, right: true).scaleEffect(eyeScale, anchor: .leading).frame(width: max(0, wings.right - 6), alignment: .leading)
                }
            }
            .modifier(Wobble(kind: face?.rx ?? .none, amp: 2, t: face?.rxT ?? 0))
        } else {
            wingsBody
        }
    }

    /// Isi sayap kanan untuk satu aktivitas. `withIcon`: saat berdampingan dengan aktivitas lain ikonnya ikut tampil di sini.
    @ViewBuilder private func rightView(_ item: NotchModel.Live, withIcon: Bool) -> some View {
        HStack(spacing: 5) {
            if withIcon, !item.media {
                Image(systemName: item.icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(item.tint)
            }
            if item.media {
                Equalizer(playing: true, spectrum: spectrum)
            } else if item.stopwatch, let clock {
                StopwatchWing(clock: clock, tint: item.tint)
            } else if let end = item.countdown {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(ClockTools.clock(end.timeIntervalSince(context.date)))
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
            } else if let level = item.level {
                LevelBar(value: level, tint: item.tint)
            } else {
                Text(item.text)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
            }
        }
    }

    private var wingsBody: some View {
        HStack(spacing: 0) {
            Group {
                if live.lyrics, let lyrics {
                    HStack(spacing: 8) {
                        Artwork(media: media, size: 20)
                        WingLyricLine(lyrics: lyrics, media: media)
                    }
                    .padding(.leading, 8)
                } else if live.media, let title = live.title {
                    HStack(spacing: 8) {
                        Artwork(media: media, size: 20)
                        SongTitle(text: title, onFinish: { onBannerDone(title) })
                    }
                    .padding(.leading, 8)
                } else if live.media {
                    HStack(spacing: 7) {
                        Artwork(media: media, size: 20)
                        if !others.isEmpty { Equalizer(playing: true, spectrum: spectrum).frame(width: 18, height: 14) }
                    }
                    .padding(.leading, others.isEmpty ? 0 : 8)
                } else if let title = live.title {
                    HStack(spacing: 6) {
                        Image(systemName: live.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(live.tint)
                        Text(title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.horizontal, 8)
                } else if !others.isEmpty {
                    // Berdampingan tanpa lagu: sayap kiri juga menampilkan nilainya (waktu hitung mundur, nomor lap, dan seterusnya).
                    rightView(live, withIcon: true).padding(.leading, 8).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Image(systemName: live.icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(live.tint)
                }
            }
            .padding(.leading, spread && others.isEmpty ? 8 : 0)
            .frame(width: max(0, wings.left - 6), alignment: spread ? .leading : .center)
            Color.clear.frame(width: gap) // area notch fisik
            Group {
                if !others.isEmpty {
                    if others.count == 1 {
                        rightView(others[0], withIcon: true)
                    } else {
                        // Tiga aktivitas atau lebih: sayap kanan bergantian tiap 4 detik.
                        TimelineView(.periodic(from: .now, by: 4)) { context in
                            let index = Int(context.date.timeIntervalSinceReferenceDate / 4) % others.count
                            rightView(others[index], withIcon: true).id(index).transition(.opacity)
                        }
                    }
                } else {
                    rightView(live, withIcon: false)
                }
            }
            .padding(.trailing, spread && others.isEmpty ? 8 : 0)
            .frame(width: max(0, wings.right - 6), alignment: spread ? .trailing : .center)
        }
    }
}

/// Judul lagu baru di sayap kiri: bergulir sekali bila terlalu panjang, lalu `onFinish`.
struct SongTitle: View {
    let text: String
    let onFinish: () -> Void
    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @State private var offset: CGFloat = 0
    @Environment(\.snapshot) private var snapshot

    private let font = Font.system(size: 12, weight: .semibold, design: .rounded)

    var body: some View {
        // Teks di overlay: panjang judul tidak ikut menentukan lebar sayap.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: 16)
            .overlay(alignment: .leading) {
                Text(text)
                    .font(font)
                    .foregroundStyle(.white)
                    .fixedSize()
                    .background(GeometryReader { t in
                        Color.clear.onAppear { textWidth = t.size.width }.onChange(of: t.size.width) { textWidth = $0 }
                    })
                    .offset(x: offset)
            }
            .background(GeometryReader { b in
                Color.clear.onAppear { boxWidth = b.size.width }.onChange(of: b.size.width) { boxWidth = $0 }
            })
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.88),
                                         .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            .task(id: text) {
                guard !snapshot else { return }
                offset = 0
                try? await Task.sleep(nanoseconds: 600_000_000) // tunggu sayap selesai melebar
                let overflow = textWidth - boxWidth + 16 // + ruang pudar di kanan
                if overflow > 17 {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    let duration = Double(overflow) / 32
                    withAnimation(.linear(duration: duration)) { offset = -overflow }
                    try? await Task.sleep(nanoseconds: UInt64((duration + 1.4) * 1_000_000_000))
                } else {
                    try? await Task.sleep(nanoseconds: 3_200_000_000)
                }
                guard !Task.isCancelled else { return }
                onFinish()
            }
    }
}

/// Baris lirik yang sedang dinyanyikan, di sayap kiri notch tertutup (diperbarui 2x per detik).
struct WingLyricLine: View {
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var media: MediaMonitor
    var centered = false
    @ObservedObject private var style = LyricStyle.shared
    @Environment(\.snapshot) private var snapshot

    var body: some View {
        if snapshot {
            line(at: media.nowPlaying?.timestamp ?? Date())
        } else {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in line(at: context.date) }
        }
    }

    private func line(at date: Date) -> some View {
        var text = ""
        if case .synced(let lines) = lyrics.state, let position = media.nowPlaying?.position(at: date) {
            text = lines.last { $0.time <= position + 0.25 }?.text ?? ""
        }
        return Text(text.isEmpty ? "♪" : text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(style.resolved(artwork: media.artwork).active ?? .white)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            .id(text)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .opacity))
            .animation(.easeOut(duration: 0.25), value: text)
    }
}

/// Kartu kabar di bawah notch fisik: ikon, judul, keterangan, dan nilai (mis. persen baterai).
struct NoticeCard: View {
    let card: NotchModel.Card
    let notchHeight: CGFloat
    var gap: CGFloat = 0
    var face: Face? = nil

    var body: some View {
        VStack(spacing: 0) {
            // Mata tetap di kiri-kanan notch fisik, jadi terlihat bereaksi pada kabarnya.
            if let face {
                HStack(spacing: 0) {
                    Eye(face: face, right: false).frame(width: 24, alignment: .trailing)
                    Color.clear.frame(width: gap)
                    Eye(face: face, right: true).frame(width: 24, alignment: .leading)
                }
                .modifier(Wobble(kind: face.rx, amp: 2, t: face.rxT))
                .frame(height: notchHeight)
            } else {
                Color.clear.frame(height: notchHeight)
            }
            HStack(spacing: 10) {
                Image(systemName: card.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(card.tint)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(card.tint.opacity(0.18)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                    if !card.subtitle.isEmpty {
                        Text(card.subtitle).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if let value = card.value {
                    Text(value).font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(maxHeight: .infinity)
        }
    }
}

struct LevelBar: View {
    let value: Double
    let tint: Color

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.18))
            Capsule().fill(tint).frame(width: 46 * max(0, min(1, value)))
        }
        .frame(width: 46, height: 5)
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: value)
    }
}

// MARK: - Terbuka

struct ExpandedView: View {
    @ObservedObject var model: NotchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.frame(height: model.notchSize.height)
            Group {
                if model.dropTargeted {
                    DropChoice(model: model).padding(.horizontal, 14)
                } else if let toast = model.toast, toast.isBanner {
                    ToastBanner(model: model, toast: toast).padding(.horizontal, 14)
                } else {
                    page
                        .id(model.tab)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .offset(x: model.pageForward ? 10 : -10)),
                            removal: .opacity.animation(.easeOut(duration: 0.08))))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, 16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, 8)
            if !model.dropTargeted, !(model.toast?.isBanner ?? false) {
                PageDock(tabs: model.tabs, current: model.tab, select: { model.go(to: $0) }, glass: model.prefs.activeTheme == .glass, onSky: model.tab == .sky)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .zIndex(1) // ikon yang membesar boleh menutupi isi halaman di atasnya
            } else {
                Spacer().frame(height: 12)
            }
        }
        .foregroundStyle(model.tab == .sky ? SkyPalette.ink(weather: model.weather) : Color.white)
    }

    @ViewBuilder private var page: some View {
        switch model.tab {
        case .home: HomePanel(model: model, calendar: model.calendar)
        case .music: MusicPanel(model: model, media: model.media)
        case .clock: ClockPanel(clock: model.clock, smart: model.features.smart(model.features.aiAlarms))
        case .sky: SkyPanel(weather: model.weather)
        case .water: WaterPanel(water: model.water)
        case .todo: TodoPanel(model: model, todo: model.todo)
        case .notes: NotesPanel(model: model, notes: model.notes)
        case .clipboard: ClipboardPanel(model: model, history: model.clipboard)
        case .tray: TrayPanel(model: model, tray: model.tray)
        case .timer: TimerPanel(timer: model.timer)
        case .mirror: MirrorPanel(camera: model.camera, mic: model.mic, showCamera: model.features.camera, showMic: model.features.micTest)
        case .shortcuts: ShortcutsPanel(model: model, shortcuts: model.shortcuts)
        case .tools: ToolsPanel(model: model, awake: model.awake, capture: model.capture)
        case .cognify: CognifyPanel(model: model, hub: model.hub)
        }
    }

    /// Baris setinggi notch: judul halaman di kiri notch fisik; tanggal, jam, baterai, dan
    /// equalizer di kanannya. Tengahnya (notch fisik) dibiarkan kosong.
    /// Warna tulisan header: putih, atau gelap di halaman Langit bila langitnya terang.
    private var headInk: Color { model.tab == .sky ? SkyPalette.ink(weather: model.weather) : .white }

    private var header: some View {
        GeometryReader { geo in
            // Lebar notch fisik dalam koordinat isi (isi diperbesar `scale` kali saat ukuran Besar).
            // Tanpa notch fisik (melayang) tidak ada yang perlu dihindari di tengah, jadi sisi kanan boleh lebih lebar.
            let gap = model.hasNotch ? model.notchSize.width / model.scale + 10 : 16
            let side = max(0, (geo.size.width - gap) / 2)
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    if !model.appMode {
                        Circle().fill(model.connected ? Color.accent : .gray).frame(width: 6, height: 6)
                    }
                    Text(model.tab.label).font(.system(size: 13, weight: .bold, design: .rounded)).lineLimit(1)
                    if !model.appMode, model.tab == .home, let overdue = model.state?.overdue, overdue > 0 {
                        Text(L("\(overdue) terlambat", "\(overdue) overdue"))
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(Color.red.opacity(0.28)))
                            .foregroundStyle(Color(red: 1, green: 0.62, blue: 0.6))
                            .lineLimit(1)
                    }
                }
                .padding(.leading, 14)
                .frame(width: side, alignment: .leading)
                Color.clear.frame(width: gap)
                HStack(spacing: 8) {
                    if model.features.weather, let now = model.weather.now {
                        HStack(spacing: 3) {
                            Image(systemName: now.symbol).symbolRenderingMode(.multicolor).font(.system(size: 11))
                            Text("\(now.temperature)°").font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        }
                        .help(now.place)
                    }
                    if let battery = model.battery {
                        BatteryRing(battery: battery, ink: headInk)
                        LowPowerButton(on: model.lowPower, busy: model.lowPowerBusy, error: model.lowPowerError, ink: headInk) { model.toggleLowPower() }
                    }
                    // Ruang sempit: harinya dilepas lalu tanggalnya; jam tidak pernah terpotong.
                    ViewThatFits(in: .horizontal) {
                        ForEach(["EEE d MMM  ", "d MMM  ", ""], id: \.self) { day in
                            Text(Self.dateTime(model.now, day: day)).lineLimit(1).fixedSize()
                        }
                    }
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(headInk.opacity(0.8))
                    Button { model.onOpenSettings?() } label: {
                        Image(systemName: "gearshape.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(headInk.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .help(L("Pengaturan", "Settings"))
                    if model.features.media, model.media.nowPlaying?.playing == true {
                        Equalizer(playing: true, spectrum: model.spectrum)
                    }
                }
                .padding(.trailing, 14)
                .frame(width: side, alignment: .trailing)
            }
            .frame(height: geo.size.height)
        }
    }

    static func dateTime(_ date: Date, day: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Lang.english ? "en_US" : "id_ID")
        f.dateFormat = day + (Lang.english ? "h:mm" : "HH.mm")
        return f.string(from: date)
    }
}

/// Cincin baterai kecil (hijau saat dicas, merah di bawah 20%).
/// Tombol Mode Daya Rendah di header: lingkaran dengan daun, hijau saat menyala. Daunnya digambar tepat di tengah.
struct LowPowerButton: View {
    let on: Bool
    let busy: Bool
    let error: String?
    var ink: Color = .white
    let action: () -> Void

    var body: some View {
        let tint: Color = error != nil ? .orange : on ? Color(red: 0.3, green: 0.85, blue: 0.4) : ink.opacity(0.65)
        Button(action: action) {
            ZStack {
                Circle().fill(on ? tint.opacity(0.17) : .clear)
                Circle().strokeBorder(on ? tint.opacity(0.55) : ink.opacity(0.18), lineWidth: 1)
                if busy {
                    ProgressView().controlSize(.mini).scaleEffect(0.6)
                } else {
                    Image(systemName: "leaf.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(tint)
                }
            }
            .frame(width: 19, height: 19)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .accessibilityLabel(L("Mode Daya Rendah", "Low Power Mode"))
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(error ?? (on ? L("Mode Daya Rendah nyala · klik buat mematikan (perlu kata sandi)", "Low Power Mode is on · click to turn it off (needs your password)")
                          : L("Nyalakan Mode Daya Rendah (perlu kata sandi)", "Turn on Low Power Mode (needs your password)")))
    }
}

struct BatteryRing: View {
    let battery: NotchModel.Battery
    var ink: Color = .white

    var body: some View {
        let tint: Color = battery.charging ? .green : battery.percent <= 20 ? .red : ink
        ZStack {
            Circle().stroke(ink.opacity(0.15), lineWidth: 2.2)
            Circle().trim(from: 0, to: CGFloat(battery.percent) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if battery.charging {
                Image(systemName: "bolt.fill").font(.system(size: 6, weight: .bold)).foregroundStyle(tint)
            }
        }
        .frame(width: 13, height: 13)
        .help(L("Baterai \(battery.percent)%", "Battery \(battery.percent)%"))
    }
}

/// Titik halaman di bawah panel. Saat diarahkan kursor berubah jadi bar ikon seragam: halaman aktif berupa
/// pil bernama, ikon yang ditunjuk memunculkan namanya. Klik untuk lompat ke halaman itu.
struct PageDock: View {
    let tabs: [NotchModel.Tab]
    let current: NotchModel.Tab
    let select: (NotchModel.Tab) -> Void
    var preview = false // untuk snapshot: bar selalu terbuka
    var glass = false // tema kaca: bar berupa kaca
    var onSky = false // halaman Langit: putih, bukan warna aksen
    @State private var hovering = false
    @State private var pointed: NotchModel.Tab?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let side: CGFloat = 24
    private static let gap: CGFloat = 2

    private var open: Bool { hovering || preview }
    private var motion: Animation? { reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85) }
    private var tint: Color { onSky ? .white.opacity(0.28) : .accent }
    /// Perkiraan lebar bar: area kursor harus menutupnya supaya tidak "jatuh" ke luar saat dipakai.
    private var hoverWidth: CGFloat { CGFloat(tabs.count) * (Self.side + Self.gap) + 100 }

    var body: some View {
        // Pita setinggi bar: bar dan area kursornya tidak pernah menutupi tombol di halaman.
        ZStack {
            dots.opacity(open ? 0 : 1)
            if open {
                bar.transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.92)).combined(with: .offset(y: 6)))
            }
        }
        .frame(height: Self.side + 4)
        .background {
            Color.clear
                .frame(width: hoverWidth, height: Self.side + 8)
                .notchPointer { point in
                    // Posisi datang berkali-kali per detik; hanya masuk dan keluar yang mengubah tampilan.
                    guard hovering != (point != nil) else { return }
                    withAnimation(motion) { hovering = point != nil; if point == nil { pointed = nil } }
                }
        }
    }

    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(tabs, id: \.self) { tab in
                Capsule()
                    .fill(tab == current ? (onSky ? Color.white : Color.accent) : Color.white.opacity(onSky ? 0.5 : 0.25))
                    .frame(width: tab == current ? 14 : 5, height: 5)
            }
        }
        .animation(motion, value: current)
    }

    private var bar: some View {
        HStack(spacing: Self.gap) {
            ForEach(tabs, id: \.self) { item($0) }
        }
        .padding(2)
        .background {
            if glass { GlassTile(radius: (Self.side + 4) / 2, tint: nil) }
            else { Capsule().fill(Color(white: 0.12)) }
        }
        .fixedSize()
        .animation(motion, value: current)
    }

    private func item(_ tab: NotchModel.Tab) -> some View {
        let selected = tab == current
        return Button { select(tab) } label: {
            HStack(spacing: 5) {
                Image(systemName: tab.icon).font(.system(size: 11, weight: .semibold))
                if selected { Text(tab.label).font(.system(size: 10.5, weight: .semibold)).lineLimit(1) }
            }
            .padding(.horizontal, selected ? 10 : 0)
            .frame(minWidth: Self.side)
            .frame(height: Self.side)
            .background(Capsule().fill(selected ? tint : Color.white.opacity(pointed == tab ? 0.14 : 0)))
            .foregroundStyle(.white.opacity(selected || pointed == tab ? 1 : 0.65))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .notchHover { inside in
            if inside { pointed = tab } else if pointed == tab { pointed = nil }
        }
        .overlay(alignment: .top) {
            if pointed == tab && !selected {
                Text(tab.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Capsule().fill(Color(white: 0.17)))
                    .foregroundStyle(.white)
                    .offset(y: -22)
            }
        }
    }
}

// MARK: - Beranda: deadline + catatan cepat

struct HomePanel: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var calendar: CalendarFeed

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            AgendaList(model: model, calendar: calendar, rows: 3)
                .notchScrollCard()
                .frame(width: 334)
            QuickNote(model: model, compact: false)
                .notchScrollCard()
        }
    }
}

/// Satu baris agenda: kegiatan/deadline Cognify atau acara Kalender macOS.
enum AgendaEntry: Identifiable {
    case cognify(NotchEvent)
    case calendar(CalendarEvent)

    var id: String {
        switch self {
        case .cognify(let e): return "c-" + e.id
        case .calendar(let e): return "k-" + e.id
        }
    }

    var date: Date {
        switch self {
        case .cognify(let e): return e.due
        case .calendar(let e): return e.start
        }
    }
}

struct AgendaList: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var calendar: CalendarFeed
    let rows: Int
    var compact = false
    @State private var brief: String?

    private var entries: [AgendaEntry] {
        let cognify = model.appMode ? [] : (model.state?.events ?? []).map(AgendaEntry.cognify)
        let cal = model.features.calendar ? calendar.events.map(AgendaEntry.calendar) : []
        return (cognify + cal).sorted { $0.date < $1.date }
    }

    /// Tiap tombol izin memakan tempat satu baris agenda.
    var visibleRows: Int {
        let buttons = model.features.calendar ? [calendar.access, calendar.reminderAccess].filter { $0 == .denied }.count : 0
        return max(1, rows - buttons)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                SectionLabel(text: model.features.calendar ? L("Agenda", "Agenda") : L("Berikutnya", "Up next"))
                if model.features.smart(model.features.aiSummary) { AIDayBrief(items: briefItems, text: $brief) }
            }
            .padding(.bottom, 2)
            if let brief, model.features.smart(model.features.aiSummary) {
                ScrollView {
                    Text(brief).font(.system(size: 11.5)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6)
                }
            } else if model.appMode && !model.features.calendar {
                Placeholder(icon: "calendar", text: L("Nyalakan Kalender lewat ikon notch di menu bar", "Turn on Calendar from the notch icon in the menu bar"))
            } else if model.appMode && entries.isEmpty {
                if calendar.access != .denied && calendar.reminderAccess != .denied {
                    Placeholder(icon: "checkmark.seal", text: L("Hari ini & besok kosong", "Nothing today or tomorrow"))
                }
            } else if model.appMode {
                agendaRows
            } else if !model.connected {
                Placeholder(icon: "hourglass", text: L("Menyambung ke Cognify…", "Connecting to Cognify…"))
            } else if !entries.isEmpty {
                agendaRows
            } else if model.state != nil {
                Placeholder(icon: "checkmark.seal", text: L("Tidak ada tenggat 7 hari ke depan", "No deadlines in the next 7 days"))
            }
            if model.features.calendar && calendar.access == .denied {
                PermissionButton(
                    text: L("Izinkan Kalender biar acaramu muncul", "Allow Calendar access to see your events"),
                    pane: "Privacy_Calendars")
            }
            if model.features.calendar && calendar.reminderAccess == .denied {
                PermissionButton(
                    text: L("Izinkan Pengingat biar pengingat berjadwal muncul", "Allow Reminders access to see scheduled reminders"),
                    pane: "Privacy_Reminders")
            }
            Spacer(minLength: 0)
            if !model.appMode, let processing = model.state?.processing, processing > 0 {
                HStack(spacing: 5) {
                    Spinner()
                    Text(L("Memproses \(processing) item…", "Processing \(processing) items…")).font(.system(size: 10.5))
                }
                .foregroundStyle(Theme.textSecondary)
                .padding(.leading, 6)
            }
        }
    }
}

extension AgendaList {
    /// Acara dan tugas sampai besok malam, berurutan menurut waktu; tugas tanpa tanggal di akhir.
    func briefItems() -> [String] {
        let now = model.now
        let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now))!
        var timed: [(date: Date, allDay: Bool, title: String)] = entries.map {
            switch $0 {
            case .cognify(let e): return (e.due, e.allDay, e.title)
            case .calendar(let e): return (e.start, e.allDay, e.title)
            }
        }
        var undated: [String] = []
        if model.features.todo {
            for item in model.todo.items where !item.done {
                if let due = item.due { timed.append((due, false, item.text)) } else { undated.append(item.text) }
            }
            timed += model.todo.moodle.map { ($0.start, $0.allDay, $0.title) }
        }
        var seen = Set<String>()
        let lines = timed.filter { $0.date < end && seen.insert($0.title).inserted }.sorted { $0.date < $1.date }
            .map { "\(Relative.long($0.date, allDay: $0.allDay, now: now)): \($0.title)" }
        return Array(lines.prefix(10)) + undated.prefix(3).map { "No date: \($0)" }
    }
}

/// Tombol yang langsung membuka panel Privasi yang tepat; macOS tidak menanyakan ulang izin yang sudah ditolak.
struct PermissionButton: View {
    let text: String
    let pane: String
    var body: some View {
        Button {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "lock.open").font(.system(size: 10))
                Text(text).font(.system(size: 10.5, weight: .medium))
            }
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule().fill(.white.opacity(0.14)))
            .foregroundStyle(.white.opacity(0.9))
        }
        .buttonStyle(.plain)
        .padding(.leading, 6)
    }
}

struct EventRow: View {
    let event: NotchEvent
    let now: Date
    var compact = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: event.kind == "deadline" ? "calendar.badge.clock" : "bell.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(soon ? Color.orange : Color.accent)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7).fill((soon ? Color.orange : Color.accent).opacity(0.18)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    if compact {
                        Text([Relative.long(event.due, allDay: event.allDay, now: now), event.subtitle].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 10.5)).foregroundStyle(soon ? Color.orange : .white.opacity(0.5)).lineLimit(1)
                    } else if let subtitle = event.subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if !compact {
                    Text(Relative.long(event.due, allDay: event.allDay, now: now))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(soon ? Color.orange : .white.opacity(0.6))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).fill(Color.white.opacity(hover ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .notchHover { hover = $0 }
    }

    private var soon: Bool { !event.allDay && event.due.timeIntervalSince(now) < 60 * 60 }
}

extension AgendaList {
    var agendaRows: some View {
        ForEach(entries.prefix(visibleRows)) { entry in
            switch entry {
            case .cognify(let event):
                EventRow(event: event, now: model.now, compact: compact) { model.open(event.path) }
            case .calendar(let event):
                CalendarRow(event: event, now: model.now, compact: compact,
                            join: { calendar.join(event); model.setExpanded(false) },
                            action: { calendar.openCalendarApp() })
            }
        }
    }
}

struct CalendarRow: View {
    let event: CalendarEvent
    let now: Date
    var compact = false
    var join: () -> Void = {}
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: action) {
                HStack(spacing: 9) {
                    Capsule().fill(event.color).frame(width: 4, height: 24).frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        Text(compact ? "\(Relative.long(event.start, allDay: event.allDay, now: now)) · \(event.calendar)" : event.calendar)
                            .font(.system(size: 10.5)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                        if compact, let description = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !description.isEmpty {
                            Text(description).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.62))
                                .lineLimit(1).truncationMode(.tail)
                        }
                    }
                    Spacer(minLength: 6)
                    if !compact {
                        NotchChip(text: Relative.long(event.start, allDay: event.allDay, now: now), tint: event.color)
                    }
                }
                .padding(.horizontal, 6).padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("Buka di app Kalender", "Open in Calendar"))
            if let link = event.link,
               let url = URL(string: link), url.scheme != nil {
                Button { NSWorkspace.shared.open(url) } label: {
                    Image(systemName: "link").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.62)).frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L("Buka tautan acara", "Open event link"))
            }
            if event.joinable(at: now) {
                Button(action: join) {
                    Label(compact ? "" : L("Gabung", "Join"), systemImage: "video.fill").labelStyle(.titleAndIcon)
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .padding(.trailing, 4)
                .help(L("Gabung rapat", "Join meeting"))
            }
        }
        .background(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).fill(Color.white.opacity(hover || imminent ? 0.07 : 0)))
        .notchHover { hover = $0 }
    }

    /// Acara yang segera mulai atau sedang berlangsung diberi latar, seperti desain.
    private var imminent: Bool { !event.allDay && (event.joinable(at: now) || event.start.timeIntervalSince(now) < 60 * 60 && event.start > now) }
}

struct QuickNote: View {
    @ObservedObject var model: NotchModel
    var compact = false
    @FocusState private var focused: Bool
    @Environment(\.snapshot) private var snapshot
    @State private var currencyResult: String?
    @State private var currencyFailed = false

    /// Waktu yang terbaca dari catatan; pengingat dibuat saat Enter, kecuali dimatikan.
    private var reminder: ParsedTime? { model.features.todo ? TimeParser.parse(model.note) : nil }
    private var calcActive: Bool {
        model.features.calculator && (QuickCalc.currencyPair(model.note) != nil || QuickCalc.preview(model.note) != nil)
    }

    @ViewBuilder private var reminderLine: some View {
        if let reminder {
            if reminder.isPast {
                Label(L("Waktunya sudah lewat, pengingat tidak dibuat", "That time already passed, so no reminder"), systemImage: "clock.badge.exclamationmark")
                    .font(.system(size: 10.5)).foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
            } else {
                Button { model.noteReminderOff.toggle() } label: {
                    let when = Relative.long(reminder.date, allDay: false, now: model.now) + (reminder.tentative ? "?" : "")
                    Label(model.noteReminderOff ? L("Pengingat dimatikan", "Reminder off") : L("Pengingat: ", "Reminder: ") + when,
                          systemImage: model.noteReminderOff ? "bell.slash" : "bell.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(model.noteReminderOff ? .white.opacity(0.4) : Color.accent)
                        .strikethrough(model.noteReminderOff)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help(model.noteReminderOff ? L("Klik buat nyalakan pengingat", "Click to turn the reminder on")
                                            : L("Dibuat saat tekan Enter · klik buat mematikan", "Set when you press Enter · click to turn off"))
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: L("Catatan cepat", "Quick note"))
            ZStack(alignment: .topLeading) {
                Color.clear.notchFieldBox(height: nil, radius: Theme.Radius.item, focused: focused)
                if snapshot {
                    Text(model.note.isEmpty ? L("Tulis apa saja, tekan Enter…", "Jot something down, press Enter…") : model.note)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(model.note.isEmpty ? 0.4 : 1))
                        .padding(8)
                } else {
                    TextField(L("Tulis apa saja, tekan Enter…", "Jot something down, press Enter…"), text: $model.note, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .lineLimit(compact ? 3 : 1, reservesSpace: compact)
                        .focused($focused)
                        .onSubmit { model.saveNote() }
                        .padding(8)
                        .padding(.trailing, compact ? 0 : 26)
                }
                if !compact && model.features.voice {
                    MicButton(voice: model.voice, toggle: model.toggleVoice)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, 8)
                }
            }
            .frame(height: compact ? 66 : 36)
            HStack(spacing: 5) {
                if model.features.calculator, QuickCalc.currencyPair(model.note) != nil {
                    if let currencyResult {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(currencyResult, forType: .string)
                            model.show(.done(L("Hasil disalin", "Result copied")))
                        } label: {
                            Text(currencyResult).font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(Color.accent).lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .help(L("Kurs Yahoo Finance · klik buat salin", "Yahoo Finance rate · click to copy"))
                    } else if currencyFailed {
                        Text(L("Kurs tidak bisa diambil", "Rate unavailable")).font(.system(size: 10.5))
                    } else {
                        Text(L("Ambil kurs dari Yahoo…", "Getting the rate from Yahoo…")).font(.system(size: 10.5))
                    }
                } else if model.features.calculator, let result = QuickCalc.preview(model.note) {
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(result, forType: .string)
                        model.show(.done(L("Hasil disalin", "Result copied")))
                    } label: {
                        Text("= " + result).font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.accent).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .help(L("Klik buat salin hasilnya", "Click to copy the result"))
                } else if reminder != nil {
                    reminderLine
                } else if model.features.calculator, model.features.smart(model.features.aiMath), ModelMath.looksLikeMath(model.note) {
                    AIMathLine(text: model.note, model: model)
                } else if model.features.todo, model.features.smart(model.features.aiReminders), !model.note.isEmpty {
                    AIReminderLine(text: model.note, accepted: $model.noteAIDue)
                } else if !compact {
                    Text(model.savingNote ? L("Menyimpan…", "Saving…") : L("Tekan Enter buat simpan ke Catatan", "Press Enter to save to Notes")).font(.system(size: 10.5))
                }
                Spacer()
                if model.hub.linked {
                    Button(L("Jadikan dokumen", "Make doc")) { model.noteToDoc() }
                        .buttonStyle(PillButtonStyle(prominent: false))
                        .disabled(model.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if calcActive, reminder != nil { reminderLine }
                if compact {
                    if model.features.voice { MicButton(voice: model.voice, toggle: model.toggleVoice) }
                    Button(model.savingNote ? L("Menyimpan…", "Saving…") : L("Simpan", "Save")) { model.saveNote() }
                        .buttonStyle(PillButtonStyle(prominent: true))
                        .disabled(model.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.savingNote)
                }
            }
            .foregroundStyle(.white.opacity(0.5))
        }
        .onChange(of: model.note) {
            model.noteAIDue = nil
            if $0.isEmpty { model.noteReminderOff = false }
        }
        .task(id: model.note) {
            currencyResult = nil
            currencyFailed = false
            guard !snapshot, model.features.calculator, let pair = QuickCalc.currencyPair(model.note) else { return }
            do {
                try await Task.sleep(nanoseconds: 400_000_000)
                let rate = try await YahooCurrencyRates.rate(from: pair.from, to: pair.to)
                guard !Task.isCancelled else { return }
                currencyResult = YahooCurrencyRates.format(pair.amount, from: pair.from, to: pair.to, rate: rate)
            } catch {
                if !Task.isCancelled { currencyFailed = true }
            }
        }
    }
}

// MARK: - Timer

/// Tiga kolom: cincin waktu (kiri), pengaturan mode & durasi (tengah), tombol mulai (kanan).
struct TimerPanel: View {
    @ObservedObject var timer: StudyTimer
    @Namespace private var segment

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            ring
            VStack(alignment: .leading, spacing: 11) {
                modePicker
                HStack(spacing: 10) {
                    stepper
                    presets
                }
                sessions
            }
            .disabled(timer.running)
            .opacity(timer.running ? 0.8 : 1)
            .animation(.notch, value: timer.running)
            Spacer(minLength: 0)
            controls
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
    }

    private var tint: Color { timer.mode == .focus ? .accent : .green }

    // Cincin + sisa waktu (+ jam selesai saat berjalan).
    private var ring: some View {
        ZStack {
            Circle().stroke(Theme.track, lineWidth: 7)
            Circle()
                .trim(from: 0, to: timer.progress)
                .stroke(tint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.5), radius: 6)
                .animation(.linear(duration: 0.25), value: timer.progress)
            VStack(spacing: 2) {
                Text(StudyTimer.clock(timer.remaining))
                    .font(.system(size: 27, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                Text(timer.running ? L("Selesai ", "Ends ") + Self.endTime(timer.remaining) : timer.mode.label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(timer.running ? tint : .white.opacity(0.5))
            }
        }
        .frame(width: 124, height: 124)
    }

    // Fokus | Istirahat, penanda bergeser di antara keduanya.
    private var modePicker: some View {
        HStack(spacing: 0) {
            ForEach(StudyTimer.Mode.allCases, id: \.self) { mode in
                let selected = timer.mode == mode
                Button { withAnimation(.notch) { timer.select(mode) } } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode == .focus ? "brain.head.profile" : "cup.and.saucer.fill").font(.system(size: 10))
                        Text(mode.label).font(.system(size: 11.5, weight: .semibold))
                        Text("\(timer.minutes(mode))m").font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white.opacity(selected ? 0.8 : 0.45))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background {
                        if selected {
                            Capsule().fill(mode == .focus ? Color.accent : Color.green.opacity(0.85))
                                .matchedGeometryEffect(id: "mode", in: segment)
                        }
                    }
                    .foregroundStyle(.white.opacity(selected ? 1 : 0.6))
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    // − 25 menit +
    private var stepper: some View {
        let step = timer.mode == .focus ? 5 : 1
        return HStack(spacing: 0) {
            Button { timer.adjust(by: -step) } label: {
                Image(systemName: "minus").font(.system(size: 10, weight: .bold)).frame(width: 26, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .help(L("Kurangi \(step) menit", "\(step) min shorter"))
            Text(L("\(timer.minutes(timer.mode)) menit", "\(timer.minutes(timer.mode)) min"))
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .frame(minWidth: 62)
            Button { timer.adjust(by: step) } label: {
                Image(systemName: "plus").font(.system(size: 10, weight: .bold)).frame(width: 26, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .help(L("Tambah \(step) menit", "\(step) min longer"))
        }
        .background(Capsule().fill(Color.white.opacity(0.08)))
    }

    // 25/5 · 50/10 · 90/15
    private var presets: some View {
        HStack(spacing: 2) {
            ForEach(StudyTimer.presets, id: \.focus) { preset in
                let selected = timer.focusMinutes == preset.focus && timer.restMinutes == preset.rest
                Button { withAnimation(.notch) { timer.setMinutes(focus: preset.focus, rest: preset.rest) } } label: {
                    Text("\(preset.focus)/\(preset.rest)")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(Capsule().stroke(selected ? Color.accent : .clear, lineWidth: 1))
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.7))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    // Satu titik per sesi fokus hari ini.
    private var sessions: some View {
        HStack(spacing: 7) {
            HStack(spacing: 4) {
                ForEach(0..<max(4, min(8, timer.sessionsToday)), id: \.self) { i in
                    Circle().fill(i < timer.sessionsToday ? Color.accent : Color.white.opacity(0.14)).frame(width: 6, height: 6)
                }
            }
            Text(timer.sessionsToday == 0 ? L("Belum ada sesi fokus hari ini", "No focus sessions yet today")
                                          : L("\(timer.sessionsToday) sesi fokus hari ini", "\(timer.sessionsToday) focus sessions today"))
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    // Tombol mulai/jeda besar + ulang.
    private var controls: some View {
        VStack(spacing: 10) {
            Button(action: { timer.toggle() }) {
                Image(systemName: timer.running ? "pause.fill" : "play.fill")
                    .font(.system(size: 20, weight: .bold))
                    .offset(x: timer.running ? 0 : 2)
                    .frame(width: 58, height: 58)
                    .background(Circle().fill(tint))
                    .shadow(color: tint.opacity(0.45), radius: 10, y: 3)
                    .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .help(timer.running ? L("Jeda", "Pause") : (timer.isIdle ? L("Mulai", "Start") : L("Lanjut", "Resume")))
            Button(action: { timer.reset() }) {
                Label(L("Ulang", "Reset"), systemImage: "arrow.counterclockwise")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(timer.isIdle ? 0.3 : 0.7))
            }
            .buttonStyle(.plain)
            .disabled(timer.isIdle)
        }
        .padding(.trailing, 6)
    }

    private static func endTime(_ remaining: TimeInterval) -> String {
        let f = DateFormatter()
        f.dateFormat = Lang.english ? "h:mm a" : "HH.mm"
        return f.string(from: Date().addingTimeInterval(remaining))
    }
}

// MARK: - Catatan (app mandiri)

struct NotesPanel: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var notes: LocalNotes
    @Environment(\.snapshot) private var snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SectionLabel(text: notes.items.isEmpty ? L("Catatan", "Notes") : L("Catatan", "Notes") + " · \(notes.items.count)")
                if !snapshot { addField }
            }
            if notes.items.isEmpty {
                Placeholder(icon: "note.text", text: L("Belum ada catatan. Tulis di kolom atas, lalu tekan Enter.", "No notes yet. Type one above and press Enter."))
            } else if snapshot {
                list
            } else {
                ScrollView(.vertical, showsIndicators: false) { list }
            }
        }
    }

    @State private var draft = ""
    @State private var savingDraft = false
    @FocusState private var focused: Bool

    /// Tulis catatan langsung di halaman ini (Enter menyimpan).
    private var addField: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.45))
            TextField(L("Tambah catatan…", "Add a note…"), text: $draft)
                .textFieldStyle(.plain).font(.system(size: 11.5)).focused($focused)
                .onSubmit(add)
            if !draft.trimmingCharacters(in: .whitespaces).isEmpty || savingDraft {
                Button(savingDraft ? L("Mengambil kurs…", "Fetching rate…") : L("Simpan", "Save"), action: add)
                    .buttonStyle(PillButtonStyle(prominent: true))
                    .disabled(savingDraft)
            }
        }
        .notchFieldBox(height: 26, radius: 13, focused: focused)
    }

    private func add() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !savingDraft else { return }
        draft = ""
        guard model.features.calculator, let pair = QuickCalc.currencyPair(text) else {
            notes.add(model.features.calculator ? QuickCalc.annotated(text) : text)
            model.show(.done(L("Catatan tersimpan", "Note saved")))
            return
        }
        savingDraft = true
        Task {
            defer { savingDraft = false }
            let noteText: String
            do {
                let rate = try await YahooCurrencyRates.rate(from: pair.from, to: pair.to)
                noteText = text + "\n= " + YahooCurrencyRates.format(pair.amount, from: pair.from, to: pair.to, rate: rate)
            } catch {
                noteText = text + "\n= " + L("Kurs tidak bisa diambil", "Rate unavailable")
            }
            notes.add(noteText)
            model.show(.done(L("Catatan tersimpan", "Note saved")))
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(notes.items) { note in NoteRow(note: note, notes: notes, model: model) }
        }
    }
}

struct NoteRow: View {
    let note: LocalNote
    @ObservedObject var notes: LocalNotes
    @ObservedObject var model: NotchModel
    @State private var hover = false
    @State private var aiOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            row
            if aiOpen { AINoteActions(note: note, notes: notes, model: model) { aiOpen = false } }
        }
        .font(.system(size: 11.5))
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).fill(Color.white.opacity(hover ? 0.1 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).strokeBorder(Theme.edge))
        .notchHover { hover = $0 }
    }

    private var row: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(note.text).font(.system(size: 12)).lineLimit(2)
                Text(Self.format(note.date)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer(minLength: 8)
            if hover {
                if model.features.smart(model.features.aiNotes) || model.features.smart(model.features.aiEvents) {
                    Button { aiOpen.toggle() } label: { Image(systemName: "sparkles") }
                        .buttonStyle(.plain).help("Apple Intelligence actions")
                }
                Button { notes.copy(note); model.show(.done(L("Catatan disalin", "Note copied"))) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.plain).help(L("Salin", "Copy"))
                if model.hub.linked {
                    Button { model.noteToDoc(note.text) } label: { Image(systemName: "doc.badge.plus") }
                        .buttonStyle(.plain).help(L("Jadikan dokumen di Cognify", "Make a Cognify doc"))
                }
                Button { notes.remove(note) } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).help(L("Hapus", "Delete"))
            }
        }
    }

    static func format(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: Lang.english ? "en_US" : "id_ID")
        f.dateFormat = Calendar.current.isDateInToday(date) ? (Lang.english ? "'Today' h:mm a" : "'Hari ini' HH.mm") : (Lang.english ? "EEE MMM d, h:mm a" : "EEE d MMM, HH.mm")
        return f.string(from: date)
    }
}

// MARK: - Pesan

extension NotchModel.Toast {
    /// Pesan yang menggantikan isi panel saat notch terbuka (selain status "sedang menyimpan").
    var isBanner: Bool {
        if case .working = self { return false }
        return true
    }
}

struct ToastBanner: View {
    @ObservedObject var model: NotchModel
    let toast: NotchModel.Toast

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(Circle().fill(tint.opacity(0.18)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                if let detail { Text(detail).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.6)).lineLimit(2) }
            }
            Spacer(minLength: 8)
            if case .alert(_, _, let action?) = toast {
                switch action {
                case .startTimer(let label):
                    Button(label) { model.toast = nil; model.timer.start() }.buttonStyle(PillButtonStyle(prominent: true, large: true))
                case .drink:
                    Button(L("Minum \(model.water.glass) ml", "Drink \(model.water.glass) ml")) { model.toast = nil; model.water.drink(); model.setExpanded(false) }
                        .buttonStyle(PillButtonStyle(prominent: true, large: true))
                case .todoDone(let id):
                    Button(L("Selesai", "Done")) { model.toast = nil; model.todo.toggle(id); model.setExpanded(false) }
                        .buttonStyle(PillButtonStyle(prominent: true, large: true))
                case .join(let url):
                    Button(L("Gabung", "Join")) { model.toast = nil; NSWorkspace.shared.open(url); model.setExpanded(false) }
                        .buttonStyle(PillButtonStyle(prominent: true, large: true))
                case .open(let path):
                    Button(L("Buka", "Open")) { model.toast = nil; model.open(path) }.buttonStyle(PillButtonStyle(prominent: true, large: true))
                case .openApp(let bundle):
                    Button(L("Buka", "Open")) {
                        model.toast = nil
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) { NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
                        model.setExpanded(false)
                    }.buttonStyle(PillButtonStyle(prominent: true, large: true))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
    }

    private var icon: String {
        switch toast {
        case .done: return "checkmark"
        case .failed: return "exclamationmark.triangle.fill"
        case .alert(_, _, .startTimer?): return "timer"
        case .alert(_, _, .join?): return "video.fill"
        case .alert(_, _, .drink?): return "drop.fill"
        case .alert(_, _, .todoDone?): return "checklist"
        case .alert(_, _, .openApp?): return "message.fill"
        default: return "bell.fill"
        }
    }

    private var tint: Color {
        switch toast {
        case .done: return .green
        case .failed: return .orange
        default: return .accent
        }
    }

    private var title: String {
        switch toast {
        case .done(let text), .failed(let text), .working(let text): return text
        case .alert(let title, _, _): return title
        }
    }

    private var detail: String? {
        if case .alert(_, let detail, _) = toast { return detail }
        if case .failed = toast { return model.appMode ? nil : L("Coba lagi, atau buka Cognify buat lihat detailnya.", "Try again, or open Cognify to see what happened.") }
        return nil
    }
}

// MARK: - Komponen kecil

/// Spinner kecil tanpa komponen AppKit (ProgressView tidak ikut terender di snapshot).
struct Spinner: View {
    @State private var spin = false
    var body: some View {
        Circle()
            .trim(from: 0.15, to: 1)
            .stroke(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            .frame(width: 10, height: 10)
            .rotationEffect(.degrees(spin ? 360 : 0))
            .onAppear { withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { spin = true } }
    }
}

struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.leading, 6)
    }
}

struct Placeholder: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12))
            Text(text).font(.system(size: 11.5))
        }
        .foregroundStyle(.white.opacity(0.5))
        .padding(.leading, 6).padding(.top, 4)
    }
}

struct PillButtonStyle: ButtonStyle {
    var prominent: Bool
    var large = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 12 : 11, weight: .semibold))
            .padding(.horizontal, large ? 14 : 10)
            .padding(.vertical, large ? 7 : 4)
            .background(Capsule().fill(prominent ? Color.accent.opacity(enabled ? 0.9 : 0.35) : Color.white.opacity(0.12)))
            .foregroundStyle(.white.opacity(enabled ? 1 : 0.5))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

// MARK: - Isi yang diseret

enum DropLoader {
    /// File lokal, tautan web, dan teks biasa dari item yang diseret (Finder, browser, editor).
    static func load(_ providers: [NSItemProvider], done: @escaping ([URL], [URL], [String]) -> Void) {
        var files: [URL] = [], links: [URL] = [], texts: [String] = []
        let group = DispatchGroup()
        let lock = NSLock()
        for provider in providers {
            group.enter()
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url, url.isFileURL { lock.lock(); files.append(url); lock.unlock() }
                    group.leave()
                }
            } else if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") { lock.lock(); links.append(url); lock.unlock() }
                    group.leave()
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    let clean = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    lock.lock()
                    if let url = URL(string: clean), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), !clean.contains(" ") {
                        links.append(url)
                    } else if !clean.isEmpty {
                        texts.append(clean)
                    }
                    lock.unlock()
                    group.leave()
                }
            } else {
                group.leave()
            }
        }
        group.notify(queue: .main) { done(files, links, texts) }
    }
}


/// Stopwatch di sayap kanan: nomor lap (bila ada) dan waktu berjalan, diperbarui tiap detik. Berhenti sementara = redup.
struct StopwatchWing: View {
    @ObservedObject var clock: ClockTools
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            if !clock.laps.isEmpty {
                Text("L\(clock.laps.count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Capsule().fill(tint))
            }
            TimelineView(.periodic(from: .now, by: clock.running ? 1 : 3600)) { context in
                Text(ClockTools.clock(clock.elapsed(at: context.date)))
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(clock.running ? 1 : 0.55))
            }
        }
    }
}
