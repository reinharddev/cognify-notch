import Foundation

/// Hari dan jam hasil tebakan model bahasa, diubah jadi tanggal. Model hanya memilih kata dan angka;
/// hitungan tanggalnya di sini.
public enum ModelTime {
    public static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    public static let days = ["unspecified", "today", "tomorrow"] + weekdays

    private static let numbers = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
                                  "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "twenty": 20, "twenty five": 25,
                                  "quarter": 15, "half": 30]

    /// Jam yang tertulis jelas dalam Bahasa Inggris ("quarter to nine tonight", "at 6", "8pm"). Model lemah
    /// di hitungan ini, jadi hasilnya mengalahkan tebakan model. Nil bila tidak ada pola yang dikenali.
    public static func clockTime(in text: String) -> (hour: Int, minute: Int)? {
        let s = text.lowercased().replacingOccurrences(of: "-", with: " ")
        func match(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
        }
        func number(_ word: String) -> Int { Int(word) ?? numbers[word] ?? 0 }
        let h = #"(\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)"#

        var hour: Int, minute = 0
        if let g = match(#"\b(quarter|half|twenty five|twenty|ten|five|\d{1,2})(?: minutes?)? (past|after|to|before) "# + h + #"\b"#) {
            (hour, minute) = (number(g[3]), number(g[1]))
            if g[2] == "to" || g[2] == "before" { (hour, minute) = (hour == 1 ? 12 : hour - 1, 60 - minute) }
        } else if let g = match(#"\b(\d{1,2}):(\d{2})"#) {
            (hour, minute) = (number(g[1]), number(g[2]))
        } else if let g = match(#"\b(?:at|for) "# + h + #"\b(?! ?(?:min|hour|sec|day))"#) ?? match(#"\b"# + h + #" ?(?:am\b|pm\b|a\.m|p\.m|o'clock)"#) {
            hour = number(g[1])
        } else {
            return nil
        }
        let night = match(#"\b(?:tonight|night)\b"#) != nil
        let pm = night || match(#"(?<![a-z])(?:pm|p\.m)(?![a-z])|\b(?:evening|afternoon)\b"#) != nil
        let am = match(#"(?<![a-z])(?:am|a\.m)(?![a-z])|\bmorning\b"#) != nil
        if hour == 12, night || am { hour = 0 }
        else if pm, hour < 12, !(night && hour < 5) { hour += 12 }
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return (hour, minute)
    }

    /// Ringkasan model dipakai hanya bila jam setiap butir tetap ada dan "today"/"tomorrow" muncul
    /// persis saat ada butirnya. Butir berbentuk "Today 1:00 PM: judul".
    public static func briefKeeps(_ items: [String], in brief: String) -> Bool {
        let text = brief.lowercased()
        for day in ["today", "tomorrow"] where items.contains(where: { $0.lowercased().hasPrefix(day) }) != text.contains(day) {
            return false
        }
        return items.allSatisfy { item in
            let head = item.components(separatedBy: ": ")[0]
            guard head.lowercased().hasPrefix("to"),
                  let time = head.range(of: #"\d{1,2}[:.]\d{2}"#, options: .regularExpression) else { return true }
            return text.contains(head[time])
        }
    }

    /// Tanggal acara yang tertulis di kalimat Bahasa Inggris; nil bila tidak ada atau sudah lewat.
    /// Harinya dari pendeteksi tanggal sistem, jamnya dari `clockTime` bila polanya dikenali.
    public static func event(in text: String, calendar: Calendar = .current) -> (start: Date, duration: TimeInterval, allDay: Bool)? {
        // "due Dec 12" terbaca sebagai hari ini oleh pendeteksi sistem.
        let s = text.replacingOccurrences(of: #"(?i)\bdue\b"#, with: " ", options: .regularExpression)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
              let match = detector.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let found = match.date else { return nil }
        func has(_ pattern: String) -> Bool { s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        var start = found, allDay = false
        // Rentang ("3-5pm") dipercaya apa adanya: `clockTime` akan mengambil jam akhirnya.
        if match.duration == 0 {
            if var time = clockTime(in: s) {
                // "at 3" untuk acara berarti sore.
                if (1...6).contains(time.hour), !has(#"\d ?am\b|\ba\.m|\bmorning\b|\b0\d:"#) { time.hour += 12 }
                guard let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: found) else { return nil }
                start = date
            } else {
                // Tanpa jam, pendeteksi mengisi 12.00.
                allDay = calendar.component(.hour, from: found) == 12 && !has(#"\b(noon|midday|lunch|12:00|12 ?pm)\b"#)
            }
        }
        guard start >= calendar.startOfDay(for: Date()) else { return nil }
        return (start, match.duration > 0 ? match.duration : 3600, allDay)
    }

    /// Apakah teks meminta hari tertentu atau berulang. Tanpa ini model kadang menambah hari sendiri.
    public static func mentionsDays(_ text: String) -> Bool {
        text.range(of: #"\b(every|each|daily|weekdays?|weekends?|(mon|tues|wednes|thurs|fri|satur|sun)days?)\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Nil bila jamnya tidak sah, harinya tidak dikenal, atau "today" tetapi jamnya sudah lewat.
    public static func date(day: String, hour: Int, minute: Int, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard (0..<24).contains(hour), (0..<60).contains(minute), days.contains(day),
              let today = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) else { return nil }
        func after(_ n: Int) -> Date? { calendar.date(byAdding: .day, value: n, to: today) }
        if day == "tomorrow" { return after(1) }
        if day == "today" { return today > now ? today : nil }
        if let index = weekdays.firstIndex(of: day) {
            let ahead = (index + 1 - calendar.component(.weekday, from: now) + 7) % 7
            return after(ahead == 0 && today <= now ? 7 : ahead)
        }
        return today > now ? today : after(1)
    }
}
