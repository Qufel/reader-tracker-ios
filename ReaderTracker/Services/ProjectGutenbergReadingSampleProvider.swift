import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct ReadingSample: Equatable, Sendable {
    public let paragraphs: [String]
    public let sourceURL: URL

    public init(paragraphs: [String], sourceURL: URL) {
        self.paragraphs = paragraphs
        self.sourceURL = sourceURL
    }
}

public struct ReadingSampleLookup: Equatable, Sendable {
    public let sample: ReadingSample?
    public let sourceURL: URL

    public init(sample: ReadingSample?, sourceURL: URL) {
        self.sample = sample
        self.sourceURL = sourceURL
    }
}

public struct ProjectGutenbergReadingSampleProvider {
    public enum ProviderError: LocalizedError {
        case requestFailed
        case timedOut
        case invalidResponse
        case noReadableText

        public var errorDescription: String? {
            switch self {
            case .requestFailed: "Could not reach Project Gutenberg."
            case .timedOut: "Project Gutenberg took too long to respond. Check your connection and try again."
            case .invalidResponse: "Project Gutenberg returned an unexpected response."
            case .noReadableText: "The public-domain text could not be opened."
            }
        }
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func lookup(for title: Title) async throws -> ReadingSampleLookup {
        let searchURL = try makeSearchURL(for: title)
        let websiteSearchURL = try makeWebsiteSearchURL(for: title)
        let searchData = try await requestData(makeRequest(url: searchURL))
        let records = try Self.decodeRecords(from: searchData)

        guard let book = records.first(where: {
            $0.isPublicDomainInUSA
                && Self.matches(title: title.name, candidate: $0.title)
                && Self.matches(author: title.author, candidate: $0.author)
        }), let bookID = book.ebookID else {
            return ReadingSampleLookup(sample: nil, sourceURL: websiteSearchURL)
        }

        let sourceURL = URL(string: "https://www.gutenberg.org/ebooks/\(bookID)")!
        let textURL = URL(string: "https://www.gutenberg.org/cache/epub/\(bookID)/pg\(bookID).txt.utf-8")!
        let paragraphs = try await openingParagraphs(from: makeRequest(url: textURL))
        return ReadingSampleLookup(
            sample: ReadingSample(paragraphs: paragraphs, sourceURL: sourceURL),
            sourceURL: sourceURL
        )
    }

    private func makeSearchURL(for title: Title) throws -> URL {
        guard var components = URLComponents(string: "https://www.gutenberg.org/ebooks/search.opds/") else {
            throw ProviderError.requestFailed
        }
        components.queryItems = [URLQueryItem(name: "query", value: title.name)]
        guard let url = components.url else { throw ProviderError.requestFailed }
        return url
    }

    private func makeWebsiteSearchURL(for title: Title) throws -> URL {
        guard var components = URLComponents(string: "https://www.gutenberg.org/ebooks/search/") else {
            throw ProviderError.requestFailed
        }
        components.queryItems = [
            URLQueryItem(name: "query", value: "\(title.name) \(title.author)")
        ]
        guard let url = components.url else { throw ProviderError.requestFailed }
        return url
    }

    private func makeRequest(url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
        request.setValue("ReaderTracker/1.0", forHTTPHeaderField: "User-Agent")
        return request
    }

    private func requestData(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if error is CancellationError { throw error }
            throw networkError(for: error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ProviderError.requestFailed
        }
        return data
    }

    private func openingParagraphs(from request: URLRequest) async throws -> [String] {
        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await session.bytes(for: request)
        } catch {
            if error is CancellationError { throw error }
            throw networkError(for: error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ProviderError.requestFailed
        }

        var hasStarted = false
        var currentParagraph: [String] = []
        var paragraphs: [String] = []
        do {
            for try await line in bytes.lines {
                if !hasStarted {
                    hasStarted = line.contains("*** START OF")
                    continue
                }

                if line.contains("*** END OF") {
                    if !currentParagraph.isEmpty {
                        paragraphs.append(currentParagraph.joined(separator: " "))
                    }
                    break
                }

                let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmedLine.isEmpty {
                    if !currentParagraph.isEmpty {
                        paragraphs.append(currentParagraph.joined(separator: " "))
                        currentParagraph = []
                        if paragraphs.count == 5 { break }
                    }
                } else {
                    currentParagraph.append(trimmedLine)
                }
            }
        } catch {
            if error is CancellationError { throw error }
            throw networkError(for: error)
        }

        if paragraphs.count < 5, !currentParagraph.isEmpty {
            paragraphs.append(currentParagraph.joined(separator: " "))
        }
        guard hasStarted, !paragraphs.isEmpty else {
            throw ProviderError.noReadableText
        }
        return Array(paragraphs.prefix(5))
    }

    private func networkError(for error: Error) -> ProviderError {
        if let urlError = error as? URLError, urlError.code == .timedOut {
            return .timedOut
        }
        return .requestFailed
    }

    private static func decodeRecords(from data: Data) throws -> [ProjectGutenbergRecord] {
        let parser = XMLParser(data: data)
        let delegate = ProjectGutenbergOPDSParserDelegate()
        parser.delegate = delegate
        guard parser.parse() else { throw ProviderError.invalidResponse }
        return delegate.records
    }

    private static func matches(title: String, candidate: String) -> Bool {
        normalizedWords(title) == normalizedWords(candidate)
    }

    private static func matches(author: String, candidate: String) -> Bool {
        guard author != "Unknown author" else { return true }
        let expected = Set(normalizedWords(author))
        let actual = Set(normalizedWords(candidate))
        return !expected.isEmpty && (expected == actual || expected.isSubset(of: actual) || actual.isSubset(of: expected))
    }

    private static func normalizedWords(_ value: String) -> [String] {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }
}

private struct ProjectGutenbergRecord {
    let title: String
    let author: String
    let rights: String
    let ebookID: Int?

    var isPublicDomainInUSA: Bool {
        let normalizedRights = rights.lowercased()
        return normalizedRights.contains("public domain")
            && (normalizedRights.contains("usa") || normalizedRights.contains("united states"))
    }
}

private final class ProjectGutenbergOPDSParserDelegate: NSObject, XMLParserDelegate {
    private(set) var records: [ProjectGutenbergRecord] = []
    private var currentRecord: ParsedRecord?
    private var elementStack: [String] = []
    private var capturedElement: String?
    private var capturedText = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let element = elementName.lowercased()
        elementStack.append(element)
        if element == "entry" {
            currentRecord = ParsedRecord()
        } else if currentRecord != nil {
            if element == "title" || element == "rights" || element == "id" {
                capturedElement = element
                capturedText = ""
            } else if element == "content", attributeDict["type"] == "text" {
                capturedElement = "content"
                capturedText = ""
            } else if element == "name", elementStack.dropLast().contains("author") {
                capturedElement = "author"
                capturedText = ""
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        capturedText.append(string)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let element = elementName.lowercased()
        if currentRecord != nil, capturedElement == element {
            let value = capturedText.trimmingCharacters(in: .whitespacesAndNewlines)
            switch element {
            case "title": currentRecord?.title = value
            case "rights": currentRecord?.rights = value
            case "id": currentRecord?.ebookID = Self.ebookID(from: value)
            case "content":
                if currentRecord?.author.isEmpty == true {
                    currentRecord?.author = value
                }
            default: break
            }
            capturedElement = nil
            capturedText = ""
        } else if element == "name", capturedElement == "author" {
            currentRecord?.author = capturedText.trimmingCharacters(in: .whitespacesAndNewlines)
            capturedElement = nil
            capturedText = ""
        }

        if element == "entry", let currentRecord {
            records.append(currentRecord.value)
            self.currentRecord = nil
            capturedElement = nil
            capturedText = ""
        }
        if !elementStack.isEmpty { elementStack.removeLast() }
    }

    private static func ebookID(from value: String) -> Int? {
        guard let url = URL(string: value) else { return nil }
        let components = url.pathComponents
        guard let ebooksIndex = components.firstIndex(of: "ebooks"),
              components.indices.contains(ebooksIndex + 1)
        else { return nil }
        let id = components[ebooksIndex + 1].split(separator: ".").first
        return id.flatMap { Int($0) }
    }

    private struct ParsedRecord {
        var title = ""
        var author = ""
        var rights = ""
        var ebookID: Int?

        var value: ProjectGutenbergRecord {
            ProjectGutenbergRecord(title: title, author: author, rights: rights, ebookID: ebookID)
        }
    }
}
