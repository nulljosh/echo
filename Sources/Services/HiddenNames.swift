import Foundation
import NaturalLanguage

/// Swaps the names in a transcript for stand-ins, on the device, so it can be shared without showing who was speaking or
/// who they spoke about. Apple's language model finds most names and never all of them, so the person checks the list
/// and reads the result before it goes anywhere.
enum HiddenNames {
    enum Kind: String, CaseIterable, Sendable {
        case person = "Person", place = "Place", organization = "Organization", contact = "Contact"
        /// Written like a name, but the model didn't say so. Shown to the person, and hidden only if they say so.
        case maybe = "Name"
    }

    /// One person, place or number, with every way the transcript says it ("Maria Lopez", "Maria", "Lopez").
    struct Item: Identifiable, Equatable, Sendable {
        let kind: Kind
        var names: [String]
        var standIn: String
        var isHidden = true
        var id: String { names[0] }

        /// The stand-in as the transcript and the key write it. Brackets show that something was replaced, as data
        /// archives ask for. A stand-in left blank still says that something was taken out.
        var shown: String {
            let written = standIn.trimmingCharacters(in: .whitespacesAndNewlines)
            return "[\(written.isEmpty ? "removed" : written)]"
        }
    }

    // MARK: - Finding

    /// Whether Apple's model knows names in the transcript's language. When it doesn't, names are added by hand.
    static func canFind(in text: String) -> Bool {
        guard let language = NLLanguageRecognizer.dominantLanguage(for: text) else { return false }
        return NLTagger.availableTagSchemes(for: .word, language: language).contains(.nameType)
    }

    static func find(in text: String) -> [Item] {
        var heard: [(at: String.Index, kind: Kind, name: String)] = []
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
            let kind: Kind? = switch tag {
            case NLTag.personalName: .person
            case NLTag.placeName: .place
            case NLTag.organizationName: .organization
            default: nil
            }
            if let kind { heard.append((range.lowerBound, kind, String(text[range]))) }
            return true
        }
        let contact: NSTextCheckingResult.CheckingType = [.phoneNumber, .link, .address]
        if let detector = try? NSDataDetector(types: contact.rawValue) {
            for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                if let range = Range(match.range, in: text) { heard.append((range.lowerBound, .contact, String(text[range]))) }
            }
        }
        let items = group(heard.sorted { $0.at < $1.at }.map { ($0.kind, $0.name) })
        return items + maybes(in: hide(items, in: text))
    }

    /// The second net: words with a capital in the middle of a sentence that are still showing once the names are hidden.
    /// Days, months and "I" are left out. A name that only ever starts a sentence can still slip through.
    static func maybes(in text: String) -> [Item] {
        let word = "\\p{Lu}[\\p{L}\\p{M}\u{2019}'-]+"
        guard let rx = try? NSRegularExpression(pattern: "(?<=[\\p{Ll}\\p{N},;)\\]] )\(word)(?: \(word))*") else { return [] }
        var items: [Item] = []
        for match in rx.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let name = tidy(String(text[range]))
            guard name.count > 1, !calendar.contains(name.lowercased()), !name.hasPrefix("I'"), !name.hasPrefix("I\u{2019}"),
                  !items.contains(where: { $0.names[0] == name }) else { continue }
            items.append(Item(kind: .maybe, names: [name], standIn: standIn(.maybe, after: items), isHidden: false))
        }
        return items
    }

    /// Names in the order they were heard, as one item per person, place or number.
    static func group(_ heard: [(kind: Kind, name: String)]) -> [Item] {
        // The model can call a name a person here and a place there. Whichever it says most wins.
        var order: [String] = [], votes: [String: [Kind: Int]] = [:]
        for (kind, raw) in heard {
            let name = kind == .contact ? raw : tidy(raw)
            guard name.count > 1 else { continue }
            if votes[name] == nil { order.append(name) }
            votes[name, default: [:]][kind, default: 0] += 1
        }
        var items: [Item] = []
        for name in order {
            let count = votes[name] ?? [:]
            guard let kind = Kind.allCases.max(by: { count[$0, default: 0] < count[$1, default: 0] }) else { continue }
            let words = Set(parts(of: name))
            // "Maria" and "Maria Lopez" are one person, whichever comes first. "Maria Santos" is somebody else.
            if kind == .person, let i = items.firstIndex(where: { item in
                guard item.kind == .person else { return false }
                let known = Set(parts(of: item.names[0]))
                return words.isSubset(of: known) || known.isSubset(of: words)
            }) {
                if words.count > parts(of: items[i].names[0]).count { items[i].names.insert(name, at: 0) }
                else if !items[i].names.contains(name) { items[i].names.append(name) }
            } else {
                items.append(Item(kind: kind, names: [name], standIn: standIn(kind, after: items)))
            }
        }
        // A person named in full is also hidden by first or last name alone, even where the model missed it.
        var taken = Set(items.flatMap(\.names))
        for i in items.indices where items[i].kind == .person {
            let name = items[i].names[0]
            for word in parts(of: name) where name.contains(" ") && !small.contains(word.lowercased()) && taken.insert(word).inserted {
                items[i].names.append(word)
            }
        }
        return items
    }

    /// A name typed in by hand, in every spelling the transcript has it. Nil when it isn't in there.
    static func item(for typed: String, in text: String, after items: [Item]) -> Item? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let found = regex([name], options: .caseInsensitive) else { return nil }
        var names: [String] = []
        for match in found.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            if let range = Range(match.range, in: text), !names.contains(String(text[range])) { names.append(String(text[range])) }
        }
        return names.isEmpty ? nil : Item(kind: .person, names: names, standIn: standIn(.person, after: items))
    }

    // MARK: - Hiding

    /// The transcript in pieces, so a screen can mark the stand-ins. One pass, so a stand-in is never swapped again.
    static func pieces(_ text: String, hiding items: [Item]) -> [(text: String, isStandIn: Bool)] {
        var standIns: [String: String] = [:]
        for item in items where item.isHidden {
            for name in item.names where standIns[name] == nil { standIns[name] = item.shown }
        }
        guard !standIns.isEmpty, let found = regex(Array(standIns.keys)) else { return [(text, false)] }
        var out: [(text: String, isStandIn: Bool)] = [], from = text.startIndex
        for match in found.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text), let standIn = standIns[String(text[range])] else { continue }
            let between = text[from..<range.lowerBound]
            // "Betty Love", hidden by first and last name, is still one person and one stand-in.
            if let last = out.last, last.isStandIn, last.text == standIn, between.allSatisfy(\.isWhitespace) { from = range.upperBound; continue }
            if !between.isEmpty { out.append((String(between), false)) }
            out.append((standIn, true))
            from = range.upperBound
        }
        if from < text.endIndex { out.append((String(text[from...]), false)) }
        return out
    }

    static func hide(_ items: [Item], in text: String) -> String {
        pieces(text, hiding: items).map(\.text).joined()
    }

    static func count(_ item: Item, in text: String) -> Int {
        regex(item.names)?.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) ?? 0
    }

    /// Who is who, for the person's own records. Never part of the shared transcript.
    static func key(_ items: [Item]) -> String {
        "Key to the stand-ins. Keep it apart from the transcript.\n\n"
            + items.filter(\.isHidden).map { "\($0.shown) = \($0.names.joined(separator: ", "))" }.joined(separator: "\n") + "\n"
    }

    // MARK: - Words

    /// Little words inside names. Hiding every "de" or "Dr" would eat the transcript.
    private static let small: Set<String> = ["de", "la", "le", "van", "von", "der", "den", "da", "di", "du", "del", "el", "al", "bin", "ibn", "st", "the", "and"]
    private static let calendar: Set<String> = {
        Set(["en_US", Locale.current.identifier].flatMap { id in
            var c = Calendar(identifier: .gregorian)
            c.locale = Locale(identifier: id) // without one the names come back as "M01"
            return (c.weekdaySymbols + c.monthSymbols + c.shortMonthSymbols).map { $0.lowercased() }
        })
    }()
    private static let titles: Set<String> = ["dr", "mr", "mrs", "ms", "miss", "prof", "professor", "sir"]

    /// "Dr. Patel's" is Patel.
    private static func tidy(_ name: String) -> String {
        var name = name.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        for ending in ["'s", "\u{2019}s"] where name.hasSuffix(ending) { name.removeLast(2) }
        var words = name.split(separator: " ")
        while words.count > 1, let first = words.first, titles.contains(first.lowercased().filter(\.isLetter)) { words.removeFirst() }
        return words.joined(separator: " ")
    }

    private static func parts(of name: String) -> [String] {
        name.split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { $0.count > 1 && $0.first?.isUppercase == true }
    }

    private static func standIn(_ kind: Kind, after items: [Item]) -> String {
        "\(kind.rawValue) \(items.filter { $0.kind == kind }.count + 1)"
    }

    /// Whole words only, longest first, so "Ann" never touches "Annual" and "Maria Lopez" goes before "Maria".
    private static func regex(_ names: [String], options: NSRegularExpression.Options = []) -> NSRegularExpression? {
        let any = names.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        return try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}])(?:\(any))(?![\\p{L}\\p{N}])", options: options)
    }
}

extension TranscriptionEntry {
    /// Everything an export could show: the text, the summary and the timed lines behind subtitles.
    var allText: String {
        ([text, summary?.summary] + (summary?.actionItems ?? []) + (lines ?? []).map(\.text)).compactMap { $0 }.joined(separator: "\n")
    }

    /// A copy with the names hidden in every part of it. The one in History is never touched.
    /// The title is left behind: the person typed it, it can hold a name, and nothing looked for names in it.
    func hiding(_ items: [HiddenNames.Item]) -> TranscriptionEntry {
        var copy = self
        copy.title = nil
        copy.text = HiddenNames.hide(items, in: text)
        copy.summary = summary.map {
            TranscriptSummary(summary: HiddenNames.hide(items, in: $0.summary), actionItems: $0.actionItems.map { HiddenNames.hide(items, in: $0) })
        }
        copy.lines = lines?.map { line in
            var line = line
            line.text = HiddenNames.hide(items, in: line.text)
            return line
        }
        return copy
    }
}
