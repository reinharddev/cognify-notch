import NotchTime
import PDFKit
import SwiftUI

/// Tanda model sedang bekerja: "Thinking", titiknya bertambah satu sampai tiga. Dipakai di semua tempat menunggu AI.
struct AIThinking: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.4)) { time in
            let dots = Int(time.date.timeIntervalSinceReferenceDate / 0.4) % 3 + 1
            Label("Thinking" + String(repeating: ".", count: dots), systemImage: "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.accent)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// Hasil AI satu baris di ruang sempit: isi di atas, keterangan di bawahnya. Keduanya membungkus,
/// tidak pernah dipotong "...".
struct AIResultLabel: View {
    let title: String
    let detail: String
    var icon = "sparkles"

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.system(size: 10)).opacity(0.65)
            }
        }
        .font(.system(size: 11, design: .rounded).monospacedDigit())
        .foregroundStyle(Color.accent)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Usulan pengingat dari Apple Intelligence. Dipakai hanya saat `TimeParser` tidak menemukan waktu;
/// tidak ada pengingat sebelum usulannya diklik. Induknya mengosongkan `accepted` saat teks berubah.
struct AIReminderLine: View {
    let text: String
    @Binding var accepted: Date?
    @State private var suggestion: Date?
    @State private var thinking = false

    var body: some View {
        Group {
            if thinking {
                AIThinking()
            } else if let when = accepted ?? suggestion {
                Button { accepted = accepted == nil ? when : nil } label: {
                    let time = Relative.long(when, allDay: false, now: Date())
                    AIResultLabel(title: accepted == nil ? "Remind \(time)?" : "Reminder: \(time)",
                                  detail: accepted == nil ? "Click to add" : "Click to remove",
                                  icon: accepted == nil ? "sparkles" : "bell.fill")
                }
                .buttonStyle(.plain)
                .help("Suggested by Apple Intelligence. Check the time before you add it.")
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        }
        // Menunggu ketikan berhenti; permintaan lama dibatalkan saat teks berubah.
        .task(id: text) {
            suggestion = nil
            thinking = false
            guard text.split(separator: " ").count > 1 else { return }
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            thinking = true
            let found = await AI.reminder(text)
            if !Task.isCancelled { (suggestion, thinking) = (found, false) }
        }
    }
}

/// Kartu usulan: tidak ada yang tersimpan sebelum tombol terima ditekan.
struct AIProposal: View {
    let title: String
    let lines: [String]
    let accept: String
    let onAccept: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: "sparkles").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.accent)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Button(accept, action: onAccept).buttonStyle(PillButtonStyle(prominent: true))
                Button("Discard", action: onDiscard).buttonStyle(PillButtonStyle(prominent: false))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.item, style: .continuous).fill(Color.white.opacity(0.1)))
    }
}

/// Aksi AI di bawah satu catatan. Catatan asli tidak diubah: hasilnya jadi catatan baru atau tugas.
struct AINoteActions: View {
    let note: LocalNote
    let notes: LocalNotes
    let model: NotchModel
    let close: () -> Void
    @State private var running: AI.NoteAction?
    @State private var result: (action: AI.NoteAction, lines: [String])?
    @State private var event: (title: String, start: Date, duration: TimeInterval, allDay: Bool)?
    @State private var drafting = false

    /// Ringkasan hanya untuk catatan yang cukup panjang; "Find to-dos" perlu halaman To-do.
    private var actions: [AI.NoteAction] {
        guard model.features.smart(model.features.aiNotes) else { return [] }
        return AI.NoteAction.allCases.filter {
            switch $0 {
            case .summarize: return note.text.split(whereSeparator: \.isWhitespace).count >= 30
            case .todos: return model.features.todo
            default: return true
            }
        }
    }

    /// Tombol acara hanya muncul bila catatannya menyebut tanggal dan Kalender sudah diizinkan.
    private var when: (start: Date, duration: TimeInterval, allDay: Bool)? {
        guard model.features.smart(model.features.aiEvents), model.features.calendar, model.calendar.access == .granted else { return nil }
        return ModelTime.event(in: note.text)
    }

    var body: some View {
        if let event {
            AIProposal(title: "Calendar event",
                       lines: [event.title, Relative.long(event.start, allDay: event.allDay, now: Date())],
                       accept: "Add to Calendar", onAccept: {
                           let saved = model.calendar.add(title: event.title, start: event.start, duration: event.duration, allDay: event.allDay)
                           model.show(saved ? .done("Added to Calendar") : .failed("Couldn't add the event"))
                           close()
                       }, onDiscard: close)
        } else if let result {
            AIProposal(title: result.action.rawValue, lines: result.lines,
                       accept: result.action == .todos ? "Add to To-do" : "Save as new note",
                       onAccept: { save(result.action, result.lines) }, onDiscard: close)
        } else if running != nil || drafting {
            AIThinking()
        } else {
            FlowLayout(spacing: 4, lineSpacing: 4) {
                ForEach(actions, id: \.self) { action in
                    Button(action.rawValue) { run(action) }.buttonStyle(PillButtonStyle(prominent: false))
                }
                if let when {
                    Button("Calendar event") { draft(when) }.buttonStyle(PillButtonStyle(prominent: false))
                } else if actions.isEmpty {
                    Text("Needs a date in the note and Calendar turned on").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                }
            }
        }
    }

    private func run(_ action: AI.NoteAction) {
        running = action
        Task {
            let lines = await AI.apply(action, to: note.text)
            running = nil
            if lines.isEmpty {
                model.show(.failed(action == .todos ? "No to-dos found in that note" : "Couldn't do that with this note"))
            } else {
                result = (action, lines)
            }
        }
    }

    private func draft(_ when: (start: Date, duration: TimeInterval, allDay: Bool)) {
        drafting = true
        Task {
            let title = await AI.eventTitle(note.text)
            drafting = false
            // Tanpa judul dari model, baris pertama catatan sudah cukup.
            event = (title ?? String(note.text.prefix(60)), when.start, when.duration, when.allDay)
        }
    }

    private func save(_ action: AI.NoteAction, _ lines: [String]) {
        switch action {
        case .todos: lines.forEach { model.todo.add($0, due: nil) }
        case .title: notes.add(lines[0] + "\n\n" + note.text)
        case .checklist: notes.add(lines.map { "☐ " + $0 }.joined(separator: "\n"))
        case .summarize, .tidy: notes.add(lines.joined(separator: "\n"))
        }
        close()
    }
}

/// Hitungan berbentuk kalimat ("split 240 between 6"): model menyusun rumus, `QuickCalc` menghitung.
/// Rumusnya ikut tampil supaya bisa diperiksa; klik menyalin hasil.
struct AIMathLine: View {
    let text: String
    let model: NotchModel
    @State private var answer: (expression: String, value: String)?
    @State private var thinking = false

    var body: some View {
        Group {
            if thinking {
                AIThinking()
            } else if let answer {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(answer.value, forType: .string)
                    model.show(.done("Result copied"))
                } label: {
                    AIResultLabel(title: "= \(answer.value)", detail: answer.expression)
                }
                .buttonStyle(.plain)
                .help("Apple Intelligence wrote the formula. Check it, then click to copy the result.")
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .task(id: text) {
            answer = nil
            thinking = false
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            thinking = true
            let expression = await AI.expression(for: text)
            guard !Task.isCancelled else { return }
            thinking = false
            if let expression, let value = QuickCalc.evaluate(expression) { answer = (expression, value) }
        }
    }
}

/// Judul Agenda dengan tombol ringkasan hari. Ringkasannya tidak disimpan.
struct AIDayBrief: View {
    let items: () -> [String]
    @Binding var text: String?
    @State private var running = false

    var body: some View {
        if running {
            AIThinking()
        } else {
            Button {
                if text != nil { text = nil; return }
                running = true
                Task {
                    let list = items()
                    text = list.isEmpty ? "Nothing on your plate today or tomorrow." : await AI.brief(list) ?? "Couldn't write a reliable brief. Close this to see your agenda."
                    running = false
                }
            } label: {
                Image(systemName: text == nil ? "sparkles" : "xmark").font(.system(size: 10)).foregroundStyle(Color.accent)
            }
            .buttonStyle(.plain)
            .help(text == nil ? "Brief me on today and tomorrow" : "Close the brief")
        }
    }
}

/// Isi dokumen untuk usulan nama file: PDF, teks, dan dokumen Word/RTF. HTML sengaja tidak dibuka
/// (pembacanya bisa mengambil sumber dari internet).
enum DocumentText {
    private static let rich: [String: NSAttributedString.DocumentType] = [
        "rtf": .rtf, "doc": .docFormat, "docx": .officeOpenXML, "odt": .openDocument,
    ]
    private static let plain: Set<String> = ["txt", "md", "markdown", "csv"]

    static func supports(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "pdf" || rich[ext] != nil || plain.contains(ext)
    }

    /// Bagian awal saja; cukup untuk menamai dan muat di model.
    static func read(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        var text: String?
        if ext == "pdf" {
            if let pdf = PDFDocument(url: url) {
                text = (0..<min(2, pdf.pageCount)).compactMap { pdf.page(at: $0)?.string }.joined(separator: "\n")
            }
        } else if (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) ?? 0 > 5_000_000 {
            return nil
        } else if let type = rich[ext] {
            text = (try? NSAttributedString(url: url, options: [.documentType: type], documentAttributes: nil))?.string
        } else if plain.contains(ext) {
            text = try? String(contentsOf: url, encoding: .utf8)
        }
        let start = text?.prefix(1500).trimmingCharacters(in: .whitespacesAndNewlines)
        return start?.isEmpty == false ? start : nil
    }
}
