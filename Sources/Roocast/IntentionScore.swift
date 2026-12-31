import Foundation

/// Ranks how likely a typed query was meant for a given app name.
///
/// Prefix matches beat mid-string substring matches so typing `no` prefers
/// Notes over Keynote (`Key`**`no`**`te`).
enum IntentionScore {
    /// Higher is a stronger match. Returns 0 when the query does not match.
    nonisolated static func score(query: String, name: String, searchText: String) -> Int {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return 0 }

        let nameLower = name.lowercased()
        let searchLower = searchText.lowercased()

        // Exact matches win outright.
        if nameLower == q { return 100_000 }
        if searchLower == q { return 99_000 }

        // Prefix of the primary name — strongest intention signal.
        // "no" → Notes (prefix) beats Keynote (mid-string "no").
        if nameLower.hasPrefix(q) {
            // Among prefixes, prefer the shorter name (Notes > Notebook).
            return 80_000 - nameLower.count
        }

        // Prefix of any word in searchable text (profiles, multi-word names).
        for word in words(in: searchLower) {
            if word.hasPrefix(q) {
                return 70_000 - word.count
            }
        }

        // Ordered word prefixes skip filler words: "move left" → "Move to Left".
        // Below a full-query word prefix so "left" still prefers Left Half.
        if let skipped = orderedWordPrefixScore(query: q, text: nameLower, base: 65_000) {
            return skipped
        }
        if let skipped = orderedWordPrefixScore(query: q, text: searchLower, base: 55_000) {
            return skipped
        }

        // Substring in the name — later positions score lower.
        if let range = nameLower.range(of: q) {
            let position = nameLower.distance(from: nameLower.startIndex, to: range.lowerBound)
            return 30_000 - (position * 1_000) - nameLower.count
        }

        // Substring elsewhere in searchable text.
        if let range = searchLower.range(of: q) {
            let position = searchLower.distance(from: searchLower.startIndex, to: range.lowerBound)
            return 20_000 - (position * 1_000)
        }

        return 0
    }

    private nonisolated static func words(in text: String) -> [Substring] {
        text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter { !$0.isEmpty }
    }

    /// Each query token is a prefix of some text token, in order, skipping the rest.
    /// Two or more tokens only — single-token queries stay on the prefix/substring rules.
    private nonisolated static func orderedWordPrefixScore(
        query: String,
        text: String,
        base: Int
    ) -> Int? {
        let queryWords = words(in: query)
        guard queryWords.count >= 2 else { return nil }
        let textWords = words(in: text)
        var cursor = 0
        for qword in queryWords {
            var matched = false
            while cursor < textWords.count {
                let word = textWords[cursor]
                cursor += 1
                if word.hasPrefix(qword) {
                    matched = true
                    break
                }
            }
            if !matched { return nil }
        }
        return base - text.count
    }

    /// Typed-query score for an app row. Base name/search match, then boosts for
    /// running apps and profile rows so `"fi"` prefers a running Firefox over idle FindMy.
    nonisolated static func score(query: String, app: AppItem) -> Int {
        var base = score(query: query, name: app.name, searchText: app.searchText)
        // `.app` filename is a second primary name (`Cursor` vs display `Grok Build`).
        // Score it with the same exact/prefix rules so old queries keep their strength.
        if let fileName = app.appFileName,
           fileName.caseInsensitiveCompare(app.name) != .orderedSame {
            base = max(base, score(query: query, name: fileName, searchText: app.searchText))
        }
        guard base > 0 else { return 0 }

        var result = base
        // Running beats a near-tie on name length (FindMy vs Firefox for "fi").
        if app.isRunning {
            result += 5_000
        }
        // Multi-instance profile rows are explicit switch targets.
        if app.profile != nil {
            result += 1_000
        }
        return result
    }

    /// Empty-query switch intention: how likely the user wants to jump to this app.
    ///
    /// Only running apps score. Excludes:
    /// - the frontmost regular app (no profile) — you're already there
    /// - Roocast itself (`selfPath`) — the launcher is already open
    ///
    /// Firefox profile rows keep scoring so you can jump between profiles even when
    /// Firefox is frontmost.
    ///
    /// - Parameter frontmostPath: Bundle path of the frontmost app, if known.
    /// - Parameter selfPath: Bundle path of this launcher, if known.
    nonisolated static func switchScore(
        app: AppItem,
        frontmostPath: String?,
        selfPath: String? = nil
    ) -> Int {
        guard app.kind == .app, app.isRunning else { return 0 }

        // Canonicalize so /Applications/Roocast.app matches a symlinked index path.
        if let selfPath, AppIndex.canonicalPath(app.path) == AppIndex.canonicalPath(selfPath) {
            return 0
        }

        if let frontmostPath,
           app.profile == nil,
           AppIndex.canonicalPath(app.path) == AppIndex.canonicalPath(frontmostPath) {
            return 0
        }

        // Same shorter-name preference as typed prefix ranking (Notes before Notebook).
        var score = 50_000 - min(app.name.count, 10_000)
        // Profile rows are explicit switch targets when multi-instance apps are running.
        if app.profile != nil {
            score += 1_000
        }
        return score
    }
}
