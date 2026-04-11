import Foundation

enum SuggestionMatcher {
    static func filteredSuggestions(
        query: String,
        in values: [String],
        limit: Int = 8
    ) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return Array(values.prefix(limit))
        }

        let loweredQuery = trimmed.lowercased()
        let queryTokens = tokens(from: loweredQuery)
        let compactQuery = queryTokens.joined()

        let prefixMatches = values.filter { $0.lowercased().hasPrefix(loweredQuery) }
        let wordMatches = values.filter {
            let candidate = $0.lowercased()
            return !candidate.hasPrefix(loweredQuery) && candidate.contains(" \(loweredQuery)")
        }
        let tokenPrefixMatches = values.filter {
            let candidate = $0.lowercased()
            return !candidate.hasPrefix(loweredQuery)
                && !candidate.contains(" \(loweredQuery)")
                && matchesTokenPrefixes(queryTokens: queryTokens, candidate: candidate)
        }
        let acronymMatches = values.filter {
            let candidate = $0.lowercased()
            return !candidate.hasPrefix(loweredQuery)
                && !candidate.contains(" \(loweredQuery)")
                && !matchesTokenPrefixes(queryTokens: queryTokens, candidate: candidate)
                && acronym(for: candidate).hasPrefix(compactQuery)
        }
        let containsMatches = values.filter {
            let candidate = $0.lowercased()
            return !candidate.hasPrefix(loweredQuery)
                && !candidate.contains(" \(loweredQuery)")
                && !matchesTokenPrefixes(queryTokens: queryTokens, candidate: candidate)
                && !acronym(for: candidate).hasPrefix(compactQuery)
                && candidate.contains(loweredQuery)
        }

        var ordered: [String] = []
        var seen = Set<String>()

        for match in prefixMatches + wordMatches + tokenPrefixMatches + acronymMatches + containsMatches {
            if seen.insert(match).inserted {
                ordered.append(match)
            }
            if ordered.count == limit {
                break
            }
        }

        return ordered
    }

    private static func matchesTokenPrefixes(queryTokens: [String], candidate: String) -> Bool {
        guard !queryTokens.isEmpty else {
            return false
        }

        let candidateTokens = tokens(from: candidate)
        guard candidateTokens.count >= queryTokens.count else {
            return false
        }

        var candidateIndex = 0
        for queryToken in queryTokens {
            var foundMatch = false

            while candidateIndex < candidateTokens.count {
                if candidateTokens[candidateIndex].hasPrefix(queryToken) {
                    foundMatch = true
                    candidateIndex += 1
                    break
                }
                candidateIndex += 1
            }

            if !foundMatch {
                return false
            }
        }

        return true
    }

    private static func tokens(from value: String) -> [String] {
        value
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func acronym(for candidate: String) -> String {
        tokens(from: candidate)
            .compactMap(\.first)
            .map { String($0) }
            .joined()
    }
}
