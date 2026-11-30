import Foundation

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

public struct GutendexReadingSampleProvider {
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
        let request = makeRequest(url: searchURL)
        let searchData = try await requestData(request)
        let response: GutendexResponse
        do {
            response = try JSONDecoder().decode(GutendexResponse.self, from: searchData)
        } catch is DecodingError {
            throw ProviderError.invalidResponse
        }

        guard let book = response.results.first(where: {
            $0.copyright == false
                && Self.matches(title: title.name, candidate: $0.title)
                && $0.authors.contains { Self.matches(author: title.author, candidate: $0.name) }
        }) else {
            return ReadingSampleLookup(sample: nil, sourceURL: websiteSearchURL)
        }

        let sourceURL = URL(string: "https://www.gutenberg.org/ebooks/\(book.id)")!
        guard let textURL = Self.plainTextURL(in: book.formats) else {
            return ReadingSampleLookup(sample: nil, sourceURL: sourceURL)
        }

        let paragraphs = try await openingParagraphs(from: makeRequest(url: textURL))
        return ReadingSampleLookup(
            sample: ReadingSample(paragraphs: paragraphs, sourceURL: sourceURL),
            sourceURL: sourceURL
        )
    }

    private func makeSearchURL(for title: Title) throws -> URL {
        guard var components = URLComponents(string: "https://gutendex.com/books/") else {
            throw ProviderError.requestFailed
        }
        components.queryItems = [
            URLQueryItem(name: "search", value: "\(title.name) \(title.author)")
        ]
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
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 30)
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

    private static func plainTextURL(in formats: [String: String]) -> URL? {
        formats.first { format, value in
            guard format.lowercased().hasPrefix("text/plain"),
                  let url = URL(string: value)
            else { return false }
            return url.scheme == "https"
                && (url.host == "www.gutenberg.org" || url.host == "gutenberg.org")
        }.flatMap { URL(string: $0.value) }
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

    private static func matches(title: String, candidate: String) -> Bool {
        normalizedWords(title) == normalizedWords(candidate)
    }

    private static func matches(author: String, candidate: String) -> Bool {
        guard author != "Unknown author" else { return false }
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

private struct GutendexResponse: Decodable {
    let results: [GutendexBook]
}

private struct GutendexBook: Decodable {
    let id: Int
    let title: String
    let authors: [GutendexAuthor]
    let copyright: Bool?
    let formats: [String: String]
}

private struct GutendexAuthor: Decodable {
    let name: String
}
