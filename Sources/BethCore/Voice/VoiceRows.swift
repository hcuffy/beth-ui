public enum VoiceRows {
    private static let english = [
        "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
        "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
    ]
    private static let german = [
        "eins", "zwei", "drei", "vier", "funf", "sechs", "sieben", "acht", "neun", "zehn",
        "elf", "zwolf", "dreizehn", "vierzehn", "funfzehn", "sechzehn", "siebzehn", "achtzehn", "neunzehn", "zwanzig",
    ]

    public static func number(_ text: String, language: SpeechLanguage) -> Int? {
        let words = VoiceGrammar.words(text)
        guard words.count == 1, let word = words.first else { return nil }
        if let number = Int(word) { return number > 0 ? number : nil }
        let names = VoiceGrammar.isGerman(language) ? german : english
        return names.firstIndex(of: word).map { $0 + 1 }
    }

    public static func id(at number: Int, in ids: [String]) -> String? {
        ids.indices.contains(number - 1) ? ids[number - 1] : nil
    }

    public static func numbers(for ids: [String]) -> [String: Int] {
        Dictionary(ids.enumerated().map { ($0.element, $0.offset + 1) }, uniquingKeysWith: { first, _ in first })
    }

    public static func isNumbered(_ section: VoiceSection?) -> Bool {
        section == .inbox || section == .tasks
    }
}
