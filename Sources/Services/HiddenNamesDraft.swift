import Foundation

extension HiddenNames {
    /// One transcript on its way out: what was found in it and what the person decided to hide. The Hide Names screen
    /// works on this. Every export is made from a copy, so the transcript in History is never touched.
    struct Draft {
        let entry: TranscriptionEntry
        var items: [Item]
        /// How often the transcript says each name. Counted once, since a long transcript is slow to search on every keystroke.
        private(set) var said: [String: Int] = [:]

        init(_ entry: TranscriptionEntry, items: [Item] = []) {
            self.entry = entry
            self.items = items
            for item in items { said[item.id] = HiddenNames.count(item, in: entry.text) }
        }

        /// What Apple's model named, and anything added by hand. Hidden unless switched off.
        var found: [Item] { items.filter { $0.kind != .maybe } }
        /// Written like a name, but the model didn't say so. Kept unless switched on.
        var unsure: [Item] { items.filter { $0.kind == .maybe } }
        var hiddenCount: Int { items.filter(\.isHidden).count }

        /// Hides a name typed by hand, in every spelling the transcript has. False when it isn't in there.
        /// A name already on a list is switched on and takes any new spelling, so nobody is listed twice.
        @discardableResult
        mutating func add(_ typed: String) -> Bool {
            guard let new = HiddenNames.item(for: typed, in: entry.allText, after: items) else { return false }
            var left = new.names, home: Int?
            for i in items.indices {
                let known = Set(items[i].names)
                guard !known.isDisjoint(with: left) else { continue }
                items[i].isHidden = true
                left.removeAll { known.contains($0) }
                if home == nil { home = i }
            }
            if let home { items[home].names += left } else { items.append(new) }
            let changed = items[home ?? items.count - 1]
            said[changed.id] = HiddenNames.count(changed, in: entry.text)
            return true
        }

        /// The transcript as it would leave: names hidden in the text, the summary and the subtitle lines.
        var hidden: TranscriptionEntry { entry.hiding(items) }

        /// The export in one format, to read before it goes anywhere. Word is shown as its words.
        func text(as format: Exporter.Format) -> String { Exporter.render(hidden, as: format) }
        func data(as format: Exporter.Format) -> Data { Exporter.data(hidden, as: format) }

        /// The same text in pieces, each stand-in apart from the words around it, so the screen can light them.
        func pieces(as format: Exporter.Format) -> [(text: String, isStandIn: Bool)] {
            HiddenNames.marking(items.filter(\.isHidden).map(\.shown), in: text(as: format))
        }

        /// Who each stand-in is. Its own file and its own copy, never inside an export.
        var key: String { HiddenNames.key(items) }

        /// The small line under a name: what it is, the other ways it is said, and how often.
        func detail(_ item: Item) -> String {
            var parts: [String] = []
            if item.kind != .maybe { parts.append(item.kind.rawValue) }
            if item.names.count > 1 { parts.append("also " + item.names.dropFirst().joined(separator: ", ")) }
            if let count = said[item.id], count > 0 { parts.append(count == 1 ? "once" : "\(count) times") }
            return parts.joined(separator: " \u{B7} ")
        }

        /// Two files with names that tell them apart: the transcript to share and the key to keep.
        /// Named by the date, never by the transcript's title: a title can hold a name.
        func fileName(for format: Exporter.Format) -> String { "\(stem) names hidden.\(format.fileExtension)" }
        var keyFileName: String { "\(stem) key.txt" }
        private var stem: String { "Echo \(entry.date.formatted(date: .abbreviated, time: .omitted))" }
    }

    /// A hidden transcript in pieces, each stand-in apart from the words around it.
    static func marking(_ standIns: [String], in text: String) -> [(text: String, isStandIn: Bool)] {
        let any = Set(standIns).sorted { ($0.count, $0) > ($1.count, $1) }.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        guard !any.isEmpty, let found = try? NSRegularExpression(pattern: any) else { return [(text, false)] }
        var out: [(text: String, isStandIn: Bool)] = [], from = text.startIndex
        for match in found.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            if from < range.lowerBound { out.append((String(text[from..<range.lowerBound]), false)) }
            out.append((String(text[range]), true))
            from = range.upperBound
        }
        if from < text.endIndex { out.append((String(text[from...]), false)) }
        return out
    }

    /// A made-up interview with a few names in it, for the picture of the Hide Names screen (`UITEST_HIDE_NAMES`).
    static let sample = "I worked nights for Maria Lopez at Lakeside Clinic in Halifax. Maria ran the ward and Priya Patel did the rota. "
        + "When my shifts changed, Lopez called me at 902-555-0142 and wrote from ward4@example.com. "
        + "After work most of us went to Dolly's on Barrington Street."
}
