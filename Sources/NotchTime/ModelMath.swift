import Foundation

/// Pagar untuk rumus buatan model bahasa (angkanya sendiri dihitung `QuickCalc`).
public enum ModelMath {
    private static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func numbers(_ text: String) -> [Double] {
        // Koma pemisah ribuan ("1,200") dibuang dulu.
        let s = text.replacingOccurrences(of: #"(?<=\d),(?=\d{3}\b)"#, with: "", options: .regularExpression)
        guard let regex = try? NSRegularExpression(pattern: #"\d+(?:\.\d+)?"#) else { return [] }
        return regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).flatMap { Double(s[$0]) } }
    }

    /// Kalimat yang layak ditanyakan ke model: ada angka dan kata hitungan.
    public static func looksLikeMath(_ text: String) -> Bool {
        let cue = #"%|\b(split|each|per|total|times|plus|minus|off|percent|divided|half|double|twice|discount|sum|average|tip|left|more|less)\b"#
        let count = numbers(text).count
        return matches(cue, text) && (count >= 2 || (count == 1 && matches(#"\b(half|double|twice)\b"#, text)))
    }

    /// Rumus hanya boleh memakai angka yang ada di kalimat (plus 1, 100, dan 2 untuk "half" atau "twice"),
    /// supaya model tidak mengarang angka.
    public static func usesOnly(_ expression: String, numbersFrom text: String) -> Bool {
        let source = numbers(text)
        var allowed = Set(source + [1, 100])
        if matches(#"\b(half|double|twice)\b"#, text) { allowed.insert(2) }
        let used = numbers(expression)
        return !expression.contains("%") && used.contains(where: source.contains) && used.allSatisfy(allowed.contains)
    }
}
