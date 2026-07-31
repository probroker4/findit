import Foundation

/// Wraps NSMetadataQuery to run Spotlight-indexed searches built from a StructuredQuery.
/// Runs entirely on the main actor, since NSMetadataQuery delivers its notifications there.
@MainActor
final class SpotlightSearchService: NSObject {
    private var query: NSMetadataQuery?
    private var continuation: CheckedContinuation<[SearchResult], Never>?

    /// Runs a Spotlight query and returns results once gathering finishes (or times out).
    func search(
        structured: StructuredQuery,
        scopeFolders: [String]?,
        contentSearchEnabled: Bool,
        timeout: TimeInterval = 8
    ) async -> [SearchResult] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[SearchResult], Never>) in
            self.continuation = continuation

            let mdQuery = NSMetadataQuery()
            mdQuery.predicate = Self.buildPredicate(from: structured, contentSearchEnabled: contentSearchEnabled)
            if let scopeFolders, !scopeFolders.isEmpty {
                mdQuery.searchScopes = scopeFolders
            } else {
                mdQuery.searchScopes = [NSMetadataQueryLocalComputerScope]
            }
            mdQuery.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemFSContentChangeDateKey, ascending: false)]

            self.query = mdQuery

            NotificationCenter.default.addObserver(
                self, selector: #selector(queryDidFinish(_:)),
                name: .NSMetadataQueryDidFinishGathering, object: mdQuery
            )

            mdQuery.start()

            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                self.finish(with: mdQuery)
            }
        }
    }

    @objc private func queryDidFinish(_ note: Notification) {
        guard let mdQuery = note.object as? NSMetadataQuery else { return }
        finish(with: mdQuery)
    }

    private func finish(with mdQuery: NSMetadataQuery) {
        guard query === mdQuery, let cont = continuation else { return }
        continuation = nil
        query = nil

        mdQuery.disableUpdates()
        mdQuery.stop()
        NotificationCenter.default.removeObserver(self, name: .NSMetadataQueryDidFinishGathering, object: mdQuery)

        var results: [SearchResult] = []
        for item in mdQuery.results.compactMap({ $0 as? NSMetadataItem }) {
            guard let path = item.value(forAttribute: NSMetadataItemPathKey) as? String else { continue }
            let displayName = (item.value(forAttribute: NSMetadataItemDisplayNameKey) as? String)
                ?? (path as NSString).lastPathComponent
            let kind = item.value(forAttribute: NSMetadataItemKindKey) as? String ?? "File"
            let creationDate = item.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date
            let modificationDate = item.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
            let size = item.value(forAttribute: NSMetadataItemFSSizeKey) as? Int64

            results.append(SearchResult(
                id: path,
                path: path,
                displayName: displayName,
                kind: kind,
                creationDate: creationDate,
                modificationDate: modificationDate,
                sizeBytes: size
            ))
        }
        cont.resume(returning: results)
    }

    /// Translates AI-parsed structured fields into an NSPredicate using kMDItem attributes.
    private static func buildPredicate(from structured: StructuredQuery, contentSearchEnabled: Bool) -> NSPredicate {
        var subpredicates: [NSPredicate] = []

        var nameTerms = structured.keywords + structured.locationHints + structured.senderOrAppHints
        nameTerms = nameTerms.filter { !$0.isEmpty }

        if !nameTerms.isEmpty {
            let namePredicates = nameTerms.map { term -> NSPredicate in
                NSPredicate(format: "%K CONTAINS[cd] %@", NSMetadataItemDisplayNameKey, term)
            }
            let nameOr = NSCompoundPredicate(orPredicateWithSubpredicates: namePredicates)

            if contentSearchEnabled, !structured.contentHints.isEmpty {
                let contentPredicates = structured.contentHints.map { term -> NSPredicate in
                    NSPredicate(format: "%K CONTAINS[cd] %@", NSMetadataItemTextContentKey, term)
                }
                let contentOr = NSCompoundPredicate(orPredicateWithSubpredicates: contentPredicates)
                subpredicates.append(NSCompoundPredicate(orPredicateWithSubpredicates: [nameOr, contentOr]))
            } else {
                subpredicates.append(nameOr)
            }
        } else if contentSearchEnabled, !structured.contentHints.isEmpty {
            let contentPredicates = structured.contentHints.map { term -> NSPredicate in
                NSPredicate(format: "%K CONTAINS[cd] %@", NSMetadataItemTextContentKey, term)
            }
            subpredicates.append(NSCompoundPredicate(orPredicateWithSubpredicates: contentPredicates))
        }

        if !structured.fileTypes.isEmpty {
            let typePredicates = structured.fileTypes.map { ext -> NSPredicate in
                let cleaned = ext.hasPrefix(".") ? String(ext.dropFirst()) : ext
                return NSCompoundPredicate(orPredicateWithSubpredicates: [
                    NSPredicate(format: "%K CONTAINS[cd] %@", NSMetadataItemFSNameKey, ".\(cleaned)"),
                    NSPredicate(format: "%K CONTAINS[cd] %@", NSMetadataItemKindKey, cleaned)
                ])
            }
            subpredicates.append(NSCompoundPredicate(orPredicateWithSubpredicates: typePredicates))
        }

        if let range = structured.dateRange {
            if let start = range.startDate {
                subpredicates.append(NSPredicate(format: "%K >= %@", NSMetadataItemFSContentChangeDateKey, start as NSDate))
            }
            if let end = range.endDate {
                subpredicates.append(NSPredicate(format: "%K <= %@", NSMetadataItemFSContentChangeDateKey, end as NSDate))
            }
        }

        guard !subpredicates.isEmpty else {
            // No structured hints at all — fall back to matching every indexed file so the
            // caller can decide to bail rather than silently returning nothing.
            return NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        }

        return NSCompoundPredicate(andPredicateWithSubpredicates: subpredicates)
    }
}
