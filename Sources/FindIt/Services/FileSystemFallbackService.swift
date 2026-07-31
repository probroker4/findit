import Foundation

/// Recursive FileManager-based scan used when Spotlight indexing is incomplete/disabled,
/// and as the entire search path in local-only (no-AI) mode via plain fuzzy/keyword matching.
/// All state is read-only after init (a fixed FileManager reference and a constant), so
/// concurrent scanDirectory calls from separate TaskGroup children are safe.
final class FileSystemFallbackService: @unchecked Sendable {
    private let fileManager = FileManager.default
    private let maxResults = 200

    func search(
        structured: StructuredQuery,
        scopeFolders: [String],
        maxDepth: Int = 6
    ) async -> [SearchResult] {
        let terms = (structured.keywords + structured.locationHints + structured.senderOrAppHints)
            .map { $0.lowercased() }
            .filter { !$0.isEmpty }
        let extensions = Set(structured.fileTypes.map { $0.hasPrefix(".") ? String($0.dropFirst()).lowercased() : $0.lowercased() })

        return await scan(terms: terms, extensions: extensions, dateRange: structured.dateRange, roots: scopeFolders, maxDepth: maxDepth)
    }

    /// Plain fuzzy/keyword search over raw query text — used in local-only mode where no AI parsing occurs.
    func fuzzySearch(rawQuery: String, scopeFolders: [String], maxDepth: Int = 6) async -> [SearchResult] {
        let terms = rawQuery
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count > 1 }
        return await scan(terms: terms, extensions: [], dateRange: nil, roots: scopeFolders, maxDepth: maxDepth)
    }

    private func scan(
        terms: [String],
        extensions: Set<String>,
        dateRange: DateRangeHint?,
        roots: [String],
        maxDepth: Int
    ) async -> [SearchResult] {
        let searchRoots = roots.isEmpty ? Self.defaultScopeFolders() : roots
        var results: [SearchResult] = []

        await withTaskGroup(of: [SearchResult].self) { group in
            for root in searchRoots {
                group.addTask { [weak self] in
                    self?.scanDirectory(root, terms: terms, extensions: extensions, dateRange: dateRange, maxDepth: maxDepth) ?? []
                }
            }
            for await partial in group {
                results.append(contentsOf: partial)
                if results.count >= maxResults { break }
            }
        }

        return Array(results.prefix(maxResults))
    }

    private func scanDirectory(
        _ root: String,
        terms: [String],
        extensions: Set<String>,
        dateRange: DateRangeHint?,
        maxDepth: Int
    ) -> [SearchResult] {
        let rootURL = URL(fileURLWithPath: (root as NSString).expandingTildeInPath)
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey, .creationDateKey, .fileSizeKey, .localizedTypeDescriptionKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        var matches: [SearchResult] = []
        let rootDepth = rootURL.pathComponents.count

        for case let fileURL as URL in enumerator {
            if fileURL.pathComponents.count - rootDepth > maxDepth {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? fileURL.resourceValues(forKeys: [
                .isDirectoryKey, .contentModificationDateKey, .creationDateKey, .fileSizeKey, .localizedTypeDescriptionKey
            ]) else { continue }
            if values.isDirectory == true { continue }

            let name = fileURL.lastPathComponent
            let lowerName = name.lowercased()

            if !extensions.isEmpty {
                let ext = fileURL.pathExtension.lowercased()
                guard extensions.contains(ext) else { continue }
            }

            if !terms.isEmpty {
                guard terms.contains(where: { lowerName.contains($0) }) else { continue }
            }

            if let range = dateRange {
                let modDate = values.contentModificationDate
                if let start = range.startDate, let modDate, modDate < start { continue }
                if let end = range.endDate, let modDate, modDate > end { continue }
            }

            matches.append(SearchResult(
                id: fileURL.path,
                path: fileURL.path,
                displayName: name,
                kind: values.localizedTypeDescription ?? "File",
                creationDate: values.creationDate,
                modificationDate: values.contentModificationDate,
                sizeBytes: values.fileSize.map(Int64.init)
            ))

            if matches.count >= maxResults { break }
        }
        return matches
    }

    static func defaultScopeFolders() -> [String] {
        let home = NSHomeDirectory()
        return [
            "\(home)/Desktop",
            "\(home)/Documents",
            "\(home)/Downloads"
        ].filter { FileManager.default.fileExists(atPath: $0) }
    }
}
