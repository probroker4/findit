import Foundation

/// Local-only, unsynced persistence for recent natural-language queries.
final class SearchHistoryStore: ObservableObject {
    @Published private(set) var items: [SearchHistoryItem] = []

    private let maxItems = 50
    private let fileURL: URL

    init() {
        let supportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("FindIt", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        self.fileURL = supportDir.appendingPathComponent("history.json")
        load()
    }

    func record(query: String, resultCount: Int) {
        items.removeAll { $0.query.caseInsensitiveCompare(query) == .orderedSame }
        items.insert(SearchHistoryItem(query: query, resultCount: resultCount), at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        save()
    }

    func remove(_ item: SearchHistoryItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        items = (try? JSONDecoder().decode([SearchHistoryItem].self, from: data)) ?? []
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
