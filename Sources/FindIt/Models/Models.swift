import Foundation

// MARK: - AI-parsed structured query

struct StructuredQuery: Codable, Equatable {
    var keywords: [String]
    var fileTypes: [String]
    var dateRange: DateRangeHint?
    var locationHints: [String]
    var contentHints: [String]
    var senderOrAppHints: [String]

    enum CodingKeys: String, CodingKey {
        case keywords
        case fileTypes = "file_types"
        case dateRange = "date_range"
        case locationHints = "location_hints"
        case contentHints = "content_hints"
        case senderOrAppHints = "sender_or_app_hints"
    }

    static let empty = StructuredQuery(
        keywords: [], fileTypes: [], dateRange: nil,
        locationHints: [], contentHints: [], senderOrAppHints: []
    )
}

struct DateRangeHint: Codable, Equatable {
    var start: String?
    var end: String?

    var startDate: Date? { start.flatMap(ISO8601DateFormatter().date(from:)) ?? start.flatMap(Self.dayFormatter.date(from:)) }
    var endDate: Date? { end.flatMap(ISO8601DateFormatter().date(from:)) ?? end.flatMap(Self.dayFormatter.date(from:)) }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone.current
        return f
    }()
}

// MARK: - Search result

struct SearchResult: Identifiable, Equatable {
    let id: String
    let path: String
    let displayName: String
    let kind: String
    let creationDate: Date?
    let modificationDate: Date?
    let sizeBytes: Int64?
    var relevanceScore: Double = 0
    var matchExplanation: String = ""

    var url: URL { URL(fileURLWithPath: path) }

    static func == (lhs: SearchResult, rhs: SearchResult) -> Bool {
        lhs.path == rhs.path
    }
}

// MARK: - Search history

struct SearchHistoryItem: Codable, Identifiable, Equatable {
    let id: UUID
    let query: String
    let timestamp: Date
    var resultCount: Int

    init(id: UUID = UUID(), query: String, timestamp: Date = Date(), resultCount: Int = 0) {
        self.id = id
        self.query = query
        self.timestamp = timestamp
        self.resultCount = resultCount
    }
}

// MARK: - Settings

enum SearchScope: String, Codable, CaseIterable, Identifiable {
    case wholeDisk
    case customFolders

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .wholeDisk: return "Whole disk"
        case .customFolders: return "Specific folders"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    private enum Keys {
        static let hotKeyCode = "hotKeyCode"
        static let hotKeyModifiers = "hotKeyModifiers"
        static let searchScope = "searchScope"
        static let customFolders = "customFolders"
        static let contentIndexingEnabled = "contentIndexingEnabled"
        static let localOnlyMode = "localOnlyMode"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
    }

    static let shared = AppSettings()

    @Published var hotKeyCode: UInt32 {
        didSet { UserDefaults.standard.set(hotKeyCode, forKey: Keys.hotKeyCode) }
    }
    @Published var hotKeyModifiers: UInt32 {
        didSet { UserDefaults.standard.set(hotKeyModifiers, forKey: Keys.hotKeyModifiers) }
    }
    @Published var searchScope: SearchScope {
        didSet { UserDefaults.standard.set(searchScope.rawValue, forKey: Keys.searchScope) }
    }
    @Published var customFolders: [String] {
        didSet { UserDefaults.standard.set(customFolders, forKey: Keys.customFolders) }
    }
    @Published var contentIndexingEnabled: Bool {
        didSet { UserDefaults.standard.set(contentIndexingEnabled, forKey: Keys.contentIndexingEnabled) }
    }
    @Published var localOnlyMode: Bool {
        didSet { UserDefaults.standard.set(localOnlyMode, forKey: Keys.localOnlyMode) }
    }
    @Published var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    private init() {
        let defaults = UserDefaults.standard
        // Default hotkey: Option+Space (kVK_Space = 49, optionKey modifier)
        self.hotKeyCode = defaults.object(forKey: Keys.hotKeyCode) != nil
            ? UInt32(defaults.integer(forKey: Keys.hotKeyCode)) : 49
        self.hotKeyModifiers = defaults.object(forKey: Keys.hotKeyModifiers) != nil
            ? UInt32(defaults.integer(forKey: Keys.hotKeyModifiers)) : UInt32(1 << 11) // optionKey
        self.searchScope = SearchScope(rawValue: defaults.string(forKey: Keys.searchScope) ?? "") ?? .wholeDisk
        self.customFolders = defaults.stringArray(forKey: Keys.customFolders) ?? []
        self.contentIndexingEnabled = defaults.object(forKey: Keys.contentIndexingEnabled) != nil
            ? defaults.bool(forKey: Keys.contentIndexingEnabled) : true
        self.localOnlyMode = defaults.bool(forKey: Keys.localOnlyMode)
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)
    }
}
