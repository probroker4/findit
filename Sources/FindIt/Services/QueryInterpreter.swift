import Foundation
import FoundationModels

enum OnDeviceAIError: LocalizedError {
    case unavailable(String)
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):
            return reason
        case .generationFailed(let detail):
            return "The on-device model couldn't complete this request: \(detail)"
        }
    }
}

// MARK: - Generable schemas the on-device model fills in directly (no manual JSON parsing)

@Generable
struct GeneratedQuery {
    @Guide(description: "Filename keywords likely to appear in the file's name")
    var keywords: [String]
    @Guide(description: "File extensions or kind hints (e.g. pdf, docx, jpg), empty if unspecified")
    var fileTypes: [String]
    @Guide(description: "Approximate start date the file was created or modified, resolved against today's date, formatted yyyy-MM-dd, or nil if unspecified")
    var dateRangeStart: String?
    @Guide(description: "Approximate end date, formatted yyyy-MM-dd, or nil if unspecified")
    var dateRangeEnd: String?
    @Guide(description: "Folder or location name hints, e.g. Downloads, Desktop, a named project folder")
    var locationHints: [String]
    @Guide(description: "Words likely to appear INSIDE the file's content, not its name")
    var contentHints: [String]
    @Guide(description: "Sender name or originating app hints, e.g. a person's name or 'Mail', 'Preview'")
    var senderOrAppHints: [String]
}

@Generable
struct GeneratedRankedResult {
    @Guide(description: "The exact file path from the candidate list")
    var path: String
    @Guide(description: "Relevance score from 0.0 to 1.0, how well this file matches the original request")
    var score: Double
    @Guide(description: "Short human-readable reason this file matches, e.g. \"Modified 3 weeks ago, name contains 'invoice'\"")
    var explanation: String
}

@Generable
struct GeneratedRankingResponse {
    @Guide(description: "One entry per candidate file, ordered by descending relevance")
    var results: [GeneratedRankedResult]
}

/// Translates a natural-language file description into a structured search query, and re-ranks
/// raw file-system hits against the original phrase — entirely on-device via Apple's
/// FoundationModels framework. No network call, no API key, nothing ever leaves this Mac.
final class QueryInterpreter: Sendable {
    private static let parseInstructions = """
    You are a file-search query interpreter for a macOS app. Given a natural-language
    description of a file or folder, extract structured search parameters: filename keywords,
    file type hints, an approximate date range, folder/location hints, sender/app hints, and
    content keywords (things likely to appear IN the file, not its name). Resolve relative
    dates (e.g. "last month", "this year") against today's date, \(QueryInterpreter.todayString()).
    """

    private static let rankInstructions = """
    You are ranking macOS file search results against a user's natural-language request. You
    will receive the original request and a list of candidate files, each with only metadata:
    path, display name, kind, creation date, modification date, and size. You never see file
    contents. Rank by true relevance to the request, not just keyword overlap, and give each
    result a short human-readable explanation of why it matches.
    """

    func parse(query: String) async throws -> StructuredQuery {
        try Self.requireAvailable()

        let session = LanguageModelSession(instructions: Self.parseInstructions)
        do {
            let response = try await session.respond(to: query, generating: GeneratedQuery.self)
            return Self.map(response.content)
        } catch let error as OnDeviceAIError {
            throw error
        } catch {
            throw OnDeviceAIError.generationFailed(error.localizedDescription)
        }
    }

    func rank(query: String, results: [SearchResult]) async throws -> [SearchResult] {
        guard !results.isEmpty else { return [] }
        try Self.requireAvailable()

        let candidates = results.map { result -> [String: Any] in
            [
                "path": result.path,
                "display_name": result.displayName,
                "kind": result.kind,
                "created": result.creationDate.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull(),
                "modified": result.modificationDate.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull(),
                "size_bytes": result.sizeBytes ?? NSNull()
            ]
        }
        let candidatesData = try JSONSerialization.data(withJSONObject: candidates)
        let candidatesJSON = String(data: candidatesData, encoding: .utf8) ?? "[]"

        let prompt = "ORIGINAL REQUEST: \(query)\n\nCANDIDATES:\n\(candidatesJSON)"

        let session = LanguageModelSession(instructions: Self.rankInstructions)
        let response: LanguageModelSession.Response<GeneratedRankingResponse>
        do {
            response = try await session.respond(to: prompt, generating: GeneratedRankingResponse.self)
        } catch let error as OnDeviceAIError {
            throw error
        } catch {
            throw OnDeviceAIError.generationFailed(error.localizedDescription)
        }

        var byPath: [String: GeneratedRankedResult] = [:]
        for annotation in response.content.results {
            byPath[annotation.path] = annotation
        }

        var annotated = results.map { result -> SearchResult in
            var copy = result
            if let annotation = byPath[result.path] {
                copy.relevanceScore = annotation.score
                copy.matchExplanation = annotation.explanation
            }
            return copy
        }
        annotated.sort { $0.relevanceScore > $1.relevanceScore }
        return annotated
    }

    // MARK: - Helpers

    private static func requireAvailable() throws {
        if let reason = OnDeviceAIStatus.unavailableMessage {
            throw OnDeviceAIError.unavailable(reason)
        }
    }

    private static func map(_ generated: GeneratedQuery) -> StructuredQuery {
        let dateRange: DateRangeHint?
        if generated.dateRangeStart != nil || generated.dateRangeEnd != nil {
            dateRange = DateRangeHint(start: generated.dateRangeStart, end: generated.dateRangeEnd)
        } else {
            dateRange = nil
        }
        return StructuredQuery(
            keywords: generated.keywords,
            fileTypes: generated.fileTypes,
            dateRange: dateRange,
            locationHints: generated.locationHints,
            contentHints: generated.contentHints,
            senderOrAppHints: generated.senderOrAppHints
        )
    }

    private static func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
