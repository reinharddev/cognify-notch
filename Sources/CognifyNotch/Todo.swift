import CryptoKit
import EventKit
import NotchTime
import SwiftUI

/// Daftar tugas dengan pengingat. Tanpa sinkron: tugas di UserDefaults Mac ini, yang selesai
/// dibuang setelah akhir hari berikutnya. Dengan sinkron Apple Reminders: tugas diambil dari dan
/// disimpan ke daftar Pengingat bawaan (ikut iCloud ke iPhone); yang tampil = belum selesai +
/// selesai hari ini.
@MainActor
final class TodoStore: ObservableObject {
    struct Item: Codable, Identifiable, Equatable {
        let id: UUID
        var text: String
        var due: Date?
        var done = false
        var doneAt: Date?
        var notified = false
    }

    @Published private(set) var items: [Item] = []
    /// Tersambung ke Apple Reminders.
    @Published private(set) var synced = false
    /// Nama daftar Pengingat yang dipakai (untuk ditampilkan).
    @Published private(set) var listName: String?
    @Published private(set) var syncProblem: String?
    private let key = "todo.items"

    private let store = EKEventStore()
    private var identifiers: [UUID: String] = [:] // Item.id → calendarItemIdentifier
    private var observer: NSObjectProtocol?
    private var notifiedExternal: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "todo.notifiedReminders") ?? [])

    /// Tugas dari Cognify (mis. Moodle), baca saja: hilang sendiri saat sudah dikumpulkan dan Cognify menyinkronkan ulang.
    @Published private(set) var moodle: [CalendarEvent] = []
    private var moodleStamp: Date?
    private var moodleTimer: Foundation.Timer?

    init() {
        loadLocal()
        refreshMoodle(force: true)
        let timer = Foundation.Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshMoodle() }
        }
        timer.tolerance = 5
        moodleTimer = timer
    }

    /// Baca ulang `cognify-agenda.json` hanya bila tanggal ubahnya berganti (murah: satu pemeriksaan berkas tiap 15 detik).
    private func refreshMoodle(force: Bool = false) {
        let stamp = (try? FileManager.default.attributesOfItem(atPath: CalendarFeed.agendaFile.path))?[.modificationDate] as? Date
        guard force || stamp != moodleStamp else { return }
        moodleStamp = stamp
        let now = Date()
        moodle = CalendarFeed.cognifyEvents(from: now.addingTimeInterval(-30 * 86_400), to: now.addingTimeInterval(90 * 86_400))
            .filter(\.isTask)
            .sorted { $0.start < $1.start }
    }

    private func loadLocal() {
        items = []
        if let data = UserDefaults.standard.data(forKey: key), let saved = try? JSONDecoder().decode([Item].self, from: data) {
            let cutoff = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-86_400)
            items = saved.filter { !$0.done || ($0.doneAt ?? .distantPast) > cutoff }
        }
    }

    private func save() {
        guard !synced else { return }
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }

    // MARK: Apple Reminders

    func setSync(_ on: Bool) {
        if on, !synced { Task { await startSync() } }
        if !on, synced { stopSync() }
    }

    private func startSync() async {
        let granted: Bool
        if #available(macOS 14.0, *) {
            granted = (try? await store.requestFullAccessToReminders()) ?? false
        } else {
            granted = await withCheckedContinuation { c in store.requestAccess(to: .reminder) { ok, _ in c.resume(returning: ok) } }
        }
        guard granted, let list = store.defaultCalendarForNewReminders() else {
            syncProblem = L("Izinkan Pengingat buat Cognify Notch di Pengaturan Sistem → Privasi.",
                            "Give Cognify Notch access to Reminders in System Settings → Privacy.")
            return
        }
        // Tugas lokal yang belum selesai dipindah ke Pengingat sekali, saat sinkron dinyalakan.
        for item in items where !item.done {
            let reminder = EKReminder(eventStore: store)
            reminder.calendar = list
            reminder.title = item.text
            reminder.dueDateComponents = item.due.map(Self.components)
            try? store.save(reminder, commit: false)
        }
        try? store.commit()
        UserDefaults.standard.removeObject(forKey: key)
        syncProblem = nil
        synced = true
        listName = list.title
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        reload()
    }

    private func stopSync() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        synced = false
        listName = nil
        identifiers = [:]
        loadLocal()
    }

    private struct Fetched: Sendable {
        let identifier: String
        let title: String
        let due: Date?
        let done: Bool
        let doneAt: Date?
    }

    /// Ambil ulang dari Pengingat (dipanggil juga saat Pengingat berubah di iPhone/app lain).
    func reload() {
        guard synced, let list = store.defaultCalendarForNewReminders() else { return }
        listName = list.title
        let open = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list])
        let today = store.predicateForCompletedReminders(withCompletionDateStarting: Calendar.current.startOfDay(for: Date()),
                                                          ending: nil, calendars: [list])
        var collected: [Fetched] = []
        let group = DispatchGroup()
        let lock = NSLock()
        for predicate in [open, today] {
            group.enter()
            store.fetchReminders(matching: predicate) { reminders in
                let mapped = (reminders ?? []).map {
                    Fetched(identifier: $0.calendarItemIdentifier, title: $0.title ?? "", due: $0.dueDateComponents?.date,
                            done: $0.isCompleted, doneAt: $0.completionDate)
                }
                lock.lock(); collected += mapped; lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            MainActor.assumeIsolated { self?.apply(collected) }
        }
    }

    private func apply(_ fetched: [Fetched]) {
        guard synced else { return }
        var map: [UUID: String] = [:]
        let next = fetched.map { f -> Item in
            let id = Self.uuid(for: f.identifier)
            map[id] = f.identifier
            return Item(id: id, text: f.title, due: f.due, done: f.done, doneAt: f.doneAt, notified: notifiedExternal.contains(f.identifier))
        }
        identifiers = map
        if next != items { withAnimation(.notch) { items = next } }
    }

    private func reminder(_ id: UUID) -> EKReminder? {
        identifiers[id].flatMap { store.calendarItem(withIdentifier: $0) as? EKReminder }
    }

    /// UUID tetap dari id Pengingat (supaya baris tidak berkedip saat dimuat ulang).
    private static func uuid(for identifier: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(identifier.utf8)).prefix(16))
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func components(_ date: Date) -> DateComponents {
        Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    /// Urutan tampil: belum selesai (yang ada waktunya duluan, menurut waktu), lalu yang selesai.
    var sorted: [Item] {
        items.sorted { a, b in
            if a.done != b.done { return !a.done }
            switch (a.due, b.due) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return false
            }
        }
    }

    var doneToday: Int { items.filter { $0.done && Calendar.current.isDateInToday($0.doneAt ?? .distantPast) }.count }
    var totalToday: Int { doneToday + items.filter { !$0.done }.count }

    func add(_ text: String, due: Date?) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let when = due ?? Self.parseDue(clean)
        if synced, let list = store.defaultCalendarForNewReminders() {
            let reminder = EKReminder(eventStore: store)
            reminder.calendar = list
            reminder.title = clean
            reminder.dueDateComponents = when.map(Self.components)
            try? store.save(reminder, commit: true)
            reload()
            return
        }
        withAnimation(.notch) { items.append(Item(id: UUID(), text: clean, due: when)) }
        save()
    }

    func toggle(_ id: UUID) {
        if synced, let reminder = reminder(id) {
            reminder.isCompleted.toggle()
            try? store.save(reminder, commit: true)
            reload()
            return
        }
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.notch) {
            items[i].done.toggle()
            items[i].doneAt = items[i].done ? Date() : nil
        }
        save()
    }

    func remove(_ id: UUID) {
        if synced, let reminder = reminder(id) {
            try? store.remove(reminder, commit: true)
            reload()
            return
        }
        withAnimation(.notch) { items.removeAll { $0.id == id } }
        save()
    }

    /// Tugas yang waktunya tiba dan belum diingatkan (sekali per tugas).
    func dueNow(_ now: Date = Date()) -> [Item] {
        var due: [Item] = []
        for i in items.indices where !items[i].done && !items[i].notified {
            if let time = items[i].due, time <= now, now.timeIntervalSince(time) < 6 * 3600 {
                items[i].notified = true
                due.append(items[i])
                if let identifier = identifiers[items[i].id] { notifiedExternal.insert(identifier) }
            }
        }
        if !due.isEmpty {
            save()
            if synced { UserDefaults.standard.set(Array(notifiedExternal.suffix(200)), forKey: "todo.notifiedReminders") }
        }
        return due
    }

    /// Waktu dari teks bebas ("besok jam 10", "2 jam lagi", "jam setengah 8"); lihat `TimeParser`. Nil bila tidak ada atau sudah lewat.
    nonisolated static func parseDue(_ text: String, now: Date = Date()) -> Date? {
        guard let parsed = TimeParser.parse(text, now: now), !parsed.isPast else { return nil }
        return parsed.date
    }

    // Untuk snapshot.
    func preview(_ list: [Item]) { items = list }
}

/// Halaman To-do: jumlah selesai hari ini + tambah tugas (kiri), daftar (kanan).
struct TodoPanel: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var todo: TodoStore
    @State private var text = ""
    /// Pilihan waktu cepat yang dipilih (indeks `Self.options`); waktunya dihitung saat tugas ditambah.
    @State private var choice: Int?
    /// Usulan waktu dari AI yang sudah disetujui.
    @State private var aiDue: Date?
    /// Tugas yang sedang dipecah; `steps` kosong selama model masih bekerja.
    @State private var split: (task: UUID, steps: [String])?
    @FocusState private var focused: Bool
    @Environment(\.snapshot) private var snapshot

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(todo.doneToday)").font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    Text("/\(todo.totalToday + todo.moodle.count)").font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.5))
                }
                Text(todo.moodle.isEmpty ? L("Tugas selesai hari ini", "Tasks done today") : L("Selesai hari ini, dari semua tugas", "Done today, of all tasks")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                if let list = todo.listName {
                    Label(L("Tersinkron: \(list)", "Synced: \(list)"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.system(size: 9.5)).foregroundStyle(Color.accent)
                } else if let problem = todo.syncProblem {
                    Text(problem).font(.system(size: 9.5)).foregroundStyle(.orange).lineLimit(2)
                }
                field
                quickTimes
            }
            .notchScrollCard()
            .frame(width: 246)
            list.notchCard(padding: Theme.Space.s)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: text) { _ in aiDue = nil }
    }

    private var field: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                if snapshot {
                    Text(L("Tugas baru, mis. PR jam 7", "New task, e.g. call at 5pm"))
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.4))
                } else {
                    TextField(L("Tugas baru, mis. PR jam 7", "New task, e.g. call at 5pm"), text: $text)
                        .textFieldStyle(.plain).font(.system(size: 11.5))
                        .focused($focused)
                        .onSubmit(add)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .notchFieldBox(focused: focused)
            Button(action: add) { Image(systemName: "plus").font(.system(size: 11, weight: .bold)).frame(width: 28, height: 28) }
                .buttonStyle(PressableStyle())
                .background(Circle().fill(Color.accent))
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                .help(L("Tambah tugas", "Add task"))
        }
    }

    /// Pilihan waktu cepat; waktu di teks ("jam 7") dipakai bila tidak ada yang dipilih.
    private static var options: [(label: String, date: () -> Date?)] {
        [
            (L("+30 mnt", "+30 min"), { Date().addingTimeInterval(30 * 60) }),
            (L("+1 jam", "+1 h"), { Date().addingTimeInterval(3600) }),
            (L("19.00", "7 PM"), { at(19) }),
            (L("Besok 07", "Tmrw 7"), { at(7, tomorrow: true) }),
        ]
    }

    private var due: Date? { choice.flatMap { Self.options[$0].date() } }

    private var quickTimes: some View {
        let parsed = TodoStore.parseDue(text)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                ForEach(Array(Self.options.enumerated()), id: \.offset) { index, option in
                    let selected = choice == index
                    let label = option.label
                    Button { choice = selected ? nil : index } label: {
                        Text(label).font(.system(size: 10, weight: .semibold)).lineLimit(1).fixedSize()
                            .padding(.horizontal, 6).padding(.vertical, 4)
                            .background(Capsule().fill(selected ? Color.accent : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let when = due ?? parsed {
                Label(L("Diingatkan ", "Reminder ") + Relative.long(when, allDay: false, now: Date()), systemImage: "bell.fill")
                    .font(.system(size: 10)).foregroundStyle(Color.accent)
            } else if model.features.smart(model.features.aiReminders), !text.isEmpty {
                AIReminderLine(text: text, accepted: $aiDue)
            }
        }
    }

    private var list: some View {
        Group {
            if todo.items.isEmpty && todo.moodle.isEmpty {
                Placeholder(icon: "checklist", text: L("Belum ada tugas. Tulis di kiri, lalu tekan Enter.", "No tasks yet. Type one on the left and press Enter."))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if snapshot {
                rows
            } else {
                ScrollView(.vertical, showsIndicators: false) { rows }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let split, !split.steps.isEmpty {
                // Tugas aslinya tidak diubah.
                AIProposal(title: "Suggested steps", lines: split.steps, accept: "Add steps",
                           onAccept: { split.steps.forEach { todo.add($0, due: nil) }; self.split = nil },
                           onDiscard: { self.split = nil })
            }
            ForEach(todo.sorted) { item in
                TodoRow(item: item, todo: todo, now: model.now, splitting: split?.task == item.id && split?.steps.isEmpty == true,
                        onSplit: model.features.smart(model.features.aiBreakdown) && !item.done ? { breakDown(item) } : nil)
            }
            ForEach(todo.moodle) { task in CognifyTaskRow(task: task, now: model.now) }
        }
    }

    private func add() {
        todo.add(text, due: due ?? TodoStore.parseDue(text) ?? aiDue)
        text = ""
        choice = nil
    }

    private func breakDown(_ item: TodoStore.Item) {
        split = (item.id, [])
        Task {
            let steps = await AI.steps(for: item.text)
            guard split?.task == item.id else { return }
            split = steps.isEmpty ? nil : (item.id, steps)
            if steps.isEmpty { model.show(.failed("Couldn't break that task down")) }
        }
    }

    private static func at(_ hour: Int, tomorrow: Bool = false) -> Date? {
        let calendar = Calendar.current
        let day = tomorrow ? calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date() : Date()
        guard var date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) else { return nil }
        if date < Date() { date = calendar.date(byAdding: .day, value: 1, to: date) ?? date }
        return date
    }
}

private struct TodoRow: View {
    let item: TodoStore.Item
    @ObservedObject var todo: TodoStore
    let now: Date
    let splitting: Bool
    let onSplit: (() -> Void)?
    @State private var hover = false

    var body: some View {
        HStack(spacing: 8) {
            Button { todo.toggle(item.id) } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(item.done ? Color.green : .white.opacity(0.5))
            }
            .buttonStyle(PressableStyle())
            Text(item.text)
                .font(.system(size: 11.5, weight: .medium))
                .strikethrough(item.done)
                .foregroundStyle(.white.opacity(item.done ? 0.4 : 0.95))
                .lineLimit(1)
            Spacer(minLength: 4)
            if let due = item.due, due < now, !item.done {
                NotchChip(text: Relative.long(due, allDay: false, now: now), tint: .orange)
            } else if let due = item.due {
                Text(Relative.long(due, allDay: false, now: now))
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(item.done ? .white.opacity(0.3) : Theme.textSecondary)
                    .lineLimit(1)
            } else if item.done {
                Text(L("selesai", "done")).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.3))
            }
            if splitting {
                AIThinking()
            } else if hover, let onSplit {
                Button(action: onSplit) { Image(systemName: "sparkles").font(.system(size: 10)) }
                    .buttonStyle(.plain).foregroundStyle(.white.opacity(0.6)).help("Break down into steps")
            }
            if hover {
                Button { todo.remove(item.id) } label: { Image(systemName: "trash").font(.system(size: 10)) }
                    .buttonStyle(.plain).foregroundStyle(.white.opacity(0.6)).help(L("Hapus", "Delete"))
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).fill(Color.white.opacity(hover ? 0.1 : 0.06)))
        .notchHover { hover = $0 }
    }
}

/// Tugas dari Cognify (Moodle): baca saja, dengan nama mata pelajaran dan sisa waktu. Dikumpulkan di Moodle, bukan dicentang di sini.
private struct CognifyTaskRow: View {
    let task: CalendarEvent
    let now: Date
    @State private var hover = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.accent)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(task.title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.95)).lineLimit(1)
                Text(task.calendar).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(task.start < now ? Self.late(task.start, now: now) : Relative.long(task.start, allDay: false, now: now))
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(task.start < now ? Color.orange : .white.opacity(0.5))
                .lineLimit(1)
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).fill(Color.white.opacity(hover ? 0.1 : 0.06)))
        .notchHover { hover = $0 }
        .help(L("Tugas dari Cognify. Kumpulkan lewat Moodle; hilang dari sini begitu terkirim.", "A task from Cognify. Turn it in on Moodle and it'll disappear from here."))
    }

    /// "Terlambat 3 jam" / "Terlambat 2 hari" untuk tugas yang lewat tenggat.
    private static func late(_ due: Date, now: Date) -> String {
        let minutes = max(1, Int(now.timeIntervalSince(due) / 60))
        if minutes < 60 { return L("Terlambat \(minutes) mnt", "\(minutes) min late") }
        if minutes < 1440 { return L("Terlambat \(minutes / 60) jam", "\(minutes / 60) h late") }
        return L("Terlambat \(minutes / 1440) hari", "\(minutes / 1440) d late")
    }
}
