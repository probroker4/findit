import Foundation
import AppKit
import Quartz

@MainActor
final class SearchViewModel: ObservableObject {
    @Published var queryText: String = ""
    @Published private(set) var results: [SearchResult] = []
    @Published private(set) var isSearching: Bool = false
    @Published private(set) var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var contentSearchOptIn: Bool = false

    let historyStore: SearchHistoryStore
    private let settings: AppSettings
    private let interpreter: QueryInterpreter
    private let spotlight: SpotlightSearchService
    private let fallback: FileSystemFallbackService

    private var searchTask: Task<Void, Never>?

    init(
        settings: AppSettings = .shared,
        historyStore: SearchHistoryStore = SearchHistoryStore(),
        interpreter: QueryInterpreter = QueryInterpreter(),
        spotlight: SpotlightSearchService = SpotlightSearchService(),
        fallback: FileSystemFallbackService = FileSystemFallbackService()
    ) {
        self.settings = settings
        self.historyStore = historyStore
        self.interpreter = interpreter
        self.spotlight = spotlight
        self.fallback = fallback
    }

    var isLocalOnly: Bool { settings.localOnlyMode }

    func runSearch() {
        let query = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }

        searchTask?.cancel()
        errorMessage = nil
        isSearching = true
        results = []

        searchTask = Task {
            await performSearch(query: query)
        }
    }

    func cancelSearch() {
        searchTask?.cancel()
        isSearching = false
    }

    private func performSearch(query: String) async {
        defer { isSearching = false }

        let scopeFolders: [String]? = settings.searchScope == .customFolders && !settings.customFolders.isEmpty
            ? settings.customFolders
            : nil

        if settings.localOnlyMode {
            statusMessage = "Searching locally (no AI)…"
            let scanRoots = scopeFolders ?? FileSystemFallbackService.defaultScopeFolders()
            let hits = await fallback.fuzzySearch(rawQuery: query, scopeFolders: scanRoots)
            guard !Task.isCancelled else { return }
            results = hits.sorted { ($0.modificationDate ?? .distantPast) > ($1.modificationDate ?? .distantPast) }
            statusMessage = "\(results.count) result\(results.count == 1 ? "" : "s")"
            historyStore.record(query: query, resultCount: results.count)
            return
        }

        if let unavailable = OnDeviceAIStatus.unavailableMessage {
            errorMessage = unavailable
            statusMessage = ""
            return
        }

        do {
            statusMessage = "Interpreting your request…"
            let structured = try await interpreter.parse(query: query)
            guard !Task.isCancelled else { return }

            statusMessage = "Searching…"
            let contentEnabled = settings.contentIndexingEnabled && contentSearchOptIn
            var hits = await spotlight.search(
                structured: structured,
                scopeFolders: scopeFolders,
                contentSearchEnabled: contentEnabled
            )
            guard !Task.isCancelled else { return }

            if hits.isEmpty {
                let scanRoots = scopeFolders ?? FileSystemFallbackService.defaultScopeFolders()
                hits = await fallback.search(structured: structured, scopeFolders: scanRoots)
                guard !Task.isCancelled else { return }
            }

            guard !hits.isEmpty else {
                results = []
                statusMessage = "No results"
                historyStore.record(query: query, resultCount: 0)
                return
            }

            statusMessage = "Ranking \(hits.count) result\(hits.count == 1 ? "" : "s")…"
            let capped = Array(hits.prefix(40))
            let ranked = try await interpreter.rank(query: query, results: capped)
            guard !Task.isCancelled else { return }

            results = ranked
            statusMessage = "\(ranked.count) result\(ranked.count == 1 ? "" : "s")"
            historyStore.record(query: query, resultCount: ranked.count)
        } catch is CancellationError {
            // silently ignore
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = ""
        }
    }

    func rerun(historyItem: SearchHistoryItem) {
        queryText = historyItem.query
        runSearch()
    }

    // MARK: - Result actions

    func reveal(_ result: SearchResult) {
        NSWorkspace.shared.activateFileViewerSelecting([result.url])
    }

    func open(_ result: SearchResult) {
        NSWorkspace.shared.open(result.url)
    }

    func copyPath(_ result: SearchResult) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(result.path, forType: .string)
    }

    func quickLook(_ result: SearchResult) {
        guard let panel = QLPreviewPanel.shared() else { return }
        QuickLookCoordinator.shared.currentResult = result
        panel.dataSource = QuickLookCoordinator.shared
        panel.delegate = QuickLookCoordinator.shared
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }
}

/// QLPreviewPanel needs an NSObject-conforming data source; this small singleton bridges that.
/// QLPreviewPanelDataSource/Delegate predate Swift concurrency, so their conformance is marked
/// @preconcurrency to tell the compiler these Objective-C callbacks are trusted to run on the
/// main thread (which QLPreviewPanel always calls back on).
@MainActor
final class QuickLookCoordinator: NSObject, @preconcurrency QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookCoordinator()
    var currentResult: SearchResult?

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        currentResult == nil ? 0 : 1
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        currentResult?.url as NSURL?
    }
}
