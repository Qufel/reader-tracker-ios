import Foundation

public struct InternetArchiveAudiobook: Equatable, Sendable {
    public let identifier: String
    public let title: String
    public let author: String
    public let year: Int?
    public let duration: Int

    public init(identifier: String, title: String, author: String, year: Int?, duration: Int) {
        self.identifier = identifier
        self.title = title
        self.author = author
        self.year = year
        self.duration = duration
    }
}

public struct ITunesAudiobook: Equatable, Sendable {
    public let trackID: Int
    public let title: String
    public let author: String
    public let artworkURL: URL?
    public let previewURL: URL
    public let duration: Int

    public init(trackID: Int, title: String, author: String, artworkURL: URL?,
                previewURL: URL, duration: Int) {
        self.trackID = trackID
        self.title = title
        self.author = author
        self.artworkURL = artworkURL
        self.previewURL = previewURL
        self.duration = duration
    }
}

public struct InternetArchiveAudiobookSearchProvider {
    public enum ProviderError: LocalizedError {
        case requestFailed
        case invalidResponse

        public var errorDescription: String? {
            switch self {
            case .requestFailed: "Could not reach Internet Archive."
            case .invalidResponse: "Internet Archive returned an unexpected response."
            }
        }
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func search(query: String) async throws -> [InternetArchiveAudiobook] {
        guard var components = URLComponents(string: "https://archive.org/advancedsearch.php") else {
            throw ProviderError.requestFailed
        }
        components.queryItems = [
            URLQueryItem(
                name: "q",
                value: "title:\"\(query)\" AND mediatype:audio AND (subject:librivox OR collection:librivoxaudio)"
            ),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "fl[]", value: "year"),
            URLQueryItem(name: "fl[]", value: "runtime"),
            URLQueryItem(name: "rows", value: "50"),
            URLQueryItem(name: "page", value: "1"),
            URLQueryItem(name: "output", value: "json")
        ]
        guard let url = components.url else { throw ProviderError.requestFailed }

        let data = try await requestData(url)
        let response: ArchiveSearchResponse
        do {
            response = try JSONDecoder().decode(ArchiveSearchResponse.self, from: data)
        } catch is DecodingError {
            throw ProviderError.invalidResponse
        }

        return response.response.docs.compactMap { document in
            guard let identifier = document.identifier, !identifier.isEmpty,
                  let title = document.title?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty
            else { return nil }
            return InternetArchiveAudiobook(
                identifier: identifier,
                title: title,
                author: document.creator?.first ?? "Unknown author",
                year: document.year.flatMap(Int.init),
                duration: Self.durationInSeconds(document.runtime)
            )
        }
    }

    public func audioURLs(for identifier: String) async throws -> [URL] {
        let metadata = try await metadata(for: identifier)
        return chapterURLs(from: metadata, identifier: identifier)
    }

    public func duration(for identifier: String) async throws -> Int? {
        let metadata = try await metadata(for: identifier)
        if let runtime = metadata.metadata?.runtime {
            let duration = Self.durationInSeconds(runtime)
            if duration > 0 { return duration }
        }
        return nil
    }

    private func metadata(for identifier: String) async throws -> ArchiveMetadata {
        guard let url = URL(string: "https://archive.org/metadata/\(identifier)") else {
            throw ProviderError.requestFailed
        }
        let data = try await requestData(url)
        do {
            return try JSONDecoder().decode(ArchiveMetadata.self, from: data)
        } catch is DecodingError {
            throw ProviderError.invalidResponse
        }
    }

    private func chapterURLs(from metadata: ArchiveMetadata, identifier: String) -> [URL] {
        chapterFiles(in: metadata)
            .compactMap(\.name)
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .compactMap { filename in
                var components = URLComponents(string: "https://archive.org")
                components?.path = "/download/\(identifier)/\(filename)"
                return components?.url
            }
    }

    private func chapterFiles(in metadata: ArchiveMetadata) -> [ArchiveFile] {
        let mp3Files = metadata.files.filter { file in
            guard let name = file.name?.lowercased(),
                  name.hasSuffix(".mp3"),
                  !name.contains("sample"),
                  !name.contains("preview")
            else { return false }
            return file.format?.localizedCaseInsensitiveContains("mp3") ?? true
        }
        let preferredFiles = mp3Files.filter { $0.name?.lowercased().hasSuffix("_64kb.mp3") == true }
        let chapterFiles = preferredFiles.isEmpty
            ? mp3Files.filter { file in
                guard let name = file.name?.lowercased() else { return false }
                return !["_32kb.mp3", "_128kb.mp3", "_256kb.mp3"].contains(where: name.hasSuffix)
            }
            : preferredFiles
        return chapterFiles
    }

    private func requestData(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 30)
        request.setValue("ReaderTracker/1.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if error is CancellationError { throw error }
            throw ProviderError.requestFailed
        }
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ProviderError.requestFailed
        }
        return data
    }

    private static func durationInSeconds(_ value: String?) -> Int {
        guard let value else { return 0 }
        if let seconds = Int(value), seconds >= 0 { return seconds }
        if let seconds = Double(value), seconds >= 0 { return Int(seconds.rounded()) }
        let components = value.split(separator: ":")
        guard !components.isEmpty else { return 0 }
        return components.suffix(3).reduce(0) { total, component in
            guard let value = Double(component), value >= 0 else { return 0 }
            return total * 60 + Int(value.rounded())
        }
    }
}

public struct ITunesAudiobookSearchProvider {
    public enum ProviderError: LocalizedError {
        case requestFailed
        case invalidResponse

        public var errorDescription: String? {
            switch self {
            case .requestFailed: "Could not reach the iTunes audiobook catalog."
            case .invalidResponse: "iTunes returned an unexpected response."
            }
        }
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func search(query: String, isbn: String? = nil) async throws -> [ITunesAudiobook] {
        let results = try await results(from: searchURL(query: query, isbn: isbn))
        return results.compactMap { result in
            guard let trackID = result.trackID ?? result.collectionID,
                  let title = (result.trackName ?? result.collectionName)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty,
                  let previewString = result.previewURL,
                  let previewURL = URL(string: previewString),
                  previewURL.scheme == "https"
            else { return nil }
            return ITunesAudiobook(
                trackID: trackID,
                title: title,
                author: result.artistName ?? "Unknown author",
                artworkURL: result.artworkURL.flatMap(URL.init(string:)),
                previewURL: previewURL,
                duration: max(0, (result.trackTimeMillis ?? result.collectionTimeMillis ?? 0) / 1_000)
            )
        }
    }

    public func duration(for trackID: String) async throws -> Int? {
        guard var components = URLComponents(string: "https://itunes.apple.com/lookup") else {
            throw ProviderError.requestFailed
        }
        components.queryItems = [
            URLQueryItem(name: "id", value: trackID),
            URLQueryItem(name: "entity", value: "audiobook")
        ]
        guard let url = components.url else { throw ProviderError.requestFailed }
        guard let result = try await results(from: url).first else { return nil }
        let duration = (result.trackTimeMillis ?? result.collectionTimeMillis ?? 0) / 1_000
        return duration > 0 ? duration : nil
    }

    public func duration(for title: Title) async throws -> Int? {
        let isISBNQuery = title.name.filter(\.isNumber).count == title.name.count
            && [10, 13].contains(title.name.count)
        var urls: [URL] = []
        if isISBNQuery {
            urls.append(try searchURL(query: title.name, isbn: nil))
        }
        if let isbn = title.isbn?.first {
            urls.append(try searchURL(query: title.name, isbn: isbn))
        }
        urls.append(try searchURL(query: title.name, isbn: nil))

        for url in urls {
            guard let match = try await results(from: url).first(where: {
                Self.matches($0, title: title)
            }) else { continue }
            let duration = (match.trackTimeMillis ?? match.collectionTimeMillis ?? 0) / 1_000
            if duration > 0 { return duration }
        }
        return nil
    }

    private func searchURL(query: String, isbn: String?) throws -> URL {
        guard var components = URLComponents(
            string: "https://itunes.apple.com/\(isbn == nil ? "search" : "lookup")"
        ) else {
            throw ProviderError.requestFailed
        }
        if let isbn {
            components.queryItems = [
                URLQueryItem(name: "isbn", value: isbn),
                URLQueryItem(name: "entity", value: "audiobook")
            ]
        } else {
            components.queryItems = [
                URLQueryItem(name: "term", value: query),
                URLQueryItem(name: "entity", value: "audiobook"),
                URLQueryItem(name: "limit", value: "50")
            ]
        }
        guard let url = components.url else { throw ProviderError.requestFailed }
        return url
    }

    private func results(from url: URL) async throws -> [ITunesResult] {
        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
        request.setValue("ReaderTracker/1.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if error is CancellationError { throw error }
            throw ProviderError.requestFailed
        }
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ProviderError.requestFailed
        }

        let decoded: ITunesResponse
        do {
            decoded = try JSONDecoder().decode(ITunesResponse.self, from: data)
        } catch is DecodingError {
            throw ProviderError.invalidResponse
        }
        return decoded.results
    }

    private static func matches(_ candidate: ITunesResult, title: Title) -> Bool {
        guard let candidateTitle = candidate.trackName ?? candidate.collectionName else { return false }
        let expectedTitle = normalized(title.name)
        let actualTitle = normalized(candidateTitle)
        guard expectedTitle == actualTitle else { return false }
        guard title.author != "Unknown author",
              let candidateAuthor = candidate.artistName,
              candidateAuthor != "Unknown author"
        else { return true }
        let expectedAuthor = Set(normalized(title.author).split(separator: " "))
        let actualAuthor = Set(normalized(candidateAuthor).split(separator: " "))
        return expectedAuthor.isEmpty
            || expectedAuthor.isSubset(of: actualAuthor)
            || actualAuthor.isSubset(of: expectedAuthor)
    }

    private static func normalized(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }
}

public struct LibriVoxDurationProvider {
    public enum ProviderError: LocalizedError {
        case requestFailed
        case invalidResponse
        case noMatchingAudiobook

        public var errorDescription: String? {
            switch self {
            case .requestFailed: "Could not reach the LibriVox catalog."
            case .invalidResponse: "LibriVox returned an unexpected response."
            case .noMatchingAudiobook: "LibriVox did not return a matching audiobook duration."
            }
        }
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func duration(for title: Title) async throws -> Int {
        guard var components = URLComponents(string: "https://librivox.org/api/feed/audiobooks/") else {
            throw ProviderError.requestFailed
        }
        components.queryItems = [
            URLQueryItem(name: "title", value: "^\(title.name)"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "extended", value: "1"),
            URLQueryItem(name: "fields", value: "id,title,totaltimesecs,authors,url_iarchive"),
            URLQueryItem(name: "limit", value: "50")
        ]
        guard let url = components.url else { throw ProviderError.requestFailed }

        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
        request.setValue("ReaderTracker/1.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if error is CancellationError { throw error }
            throw ProviderError.requestFailed
        }
        guard let http = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ProviderError.requestFailed
        }

        let decoded: LibriVoxResponse
        do {
            decoded = try JSONDecoder().decode(LibriVoxResponse.self, from: data)
        } catch is DecodingError {
            throw ProviderError.invalidResponse
        }
        guard let match = decoded.books.first(where: { Self.matches($0, title: title) }),
              let duration = match.totalTimeSeconds,
              duration > 0
        else {
            throw ProviderError.noMatchingAudiobook
        }
        return duration
    }

    private static func matches(_ candidate: LibriVoxRecord, title: Title) -> Bool {
        guard normalized(candidate.title) == normalized(title.name) else { return false }
        if let archiveIdentifier = candidate.archiveIdentifier {
            return archiveIdentifier.localizedCaseInsensitiveCompare(title.id.value) == .orderedSame
        }
        guard title.author != "Unknown author",
              let candidateAuthors = candidate.authors,
              !candidateAuthors.isEmpty
        else { return true }

        let expected = Set(normalized(title.author).split(separator: " "))
        return candidateAuthors.contains { author in
            let actual = Set(normalized([author.firstName, author.lastName].compactMap { $0 }.joined(separator: " "))
                .split(separator: " "))
            return !expected.isDisjoint(with: actual)
                && (expected.isSubset(of: actual) || actual.isSubset(of: expected))
        }
    }

    private static func normalized(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }
}

public struct AudiobookSearchProvider: TitleSearchProvider {
    public enum ProviderError: LocalizedError {
        case catalogsUnavailable(archive: String, store: String)

        public var errorDescription: String? {
            switch self {
            case let .catalogsUnavailable(archive, store):
                "Could not search either audiobook catalog. Internet Archive: \(archive) iTunes: \(store)"
            }
        }
    }

    private let books: OpenLibrarySearchProvider
    private let internetArchive: InternetArchiveAudiobookSearchProvider
    private let iTunes: ITunesAudiobookSearchProvider

    public init(
        books: OpenLibrarySearchProvider = OpenLibrarySearchProvider(),
        internetArchive: InternetArchiveAudiobookSearchProvider = InternetArchiveAudiobookSearchProvider(),
        iTunes: ITunesAudiobookSearchProvider = ITunesAudiobookSearchProvider()
    ) {
        self.books = books
        self.internetArchive = internetArchive
        self.iTunes = iTunes
    }

    public func search(query: String) async throws -> [Title] {
        let bookTitles = try await books.search(query: query)
        guard !bookTitles.isEmpty else { return [] }

        var fullAudioTitles = bookTitles.compactMap(Self.openLibraryAudiobook(for:))
        var fullAudioIDs = Set(fullAudioTitles.map(\.id))
        let booksWithoutKnownAudio = bookTitles.filter {
            !($0.internetArchiveIdentifiers ?? []).contains(where: {
                $0.localizedCaseInsensitiveContains("librivox")
            })
        }

        var archiveSearchError: Error?
        if !booksWithoutKnownAudio.isEmpty {
            let archiveResults: [InternetArchiveAudiobook]
            do {
                archiveResults = try await internetArchive.search(query: query)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                archiveSearchError = error
                archiveResults = []
            }
            for book in booksWithoutKnownAudio {
                guard let match = archiveResults.first(where: {
                    Self.matches(book: book, candidateTitle: $0.title, candidateAuthor: $0.author)
                }) else { continue }
                let title = Self.archiveTitle(match, matching: book)
                if fullAudioIDs.insert(title.id).inserted {
                    fullAudioTitles.append(title)
                }
            }
        }

        let booksWithoutFullAudio = bookTitles.filter { book in
            !fullAudioTitles.contains { Self.matches($0, book: book) }
        }
        var previewTitles: [Title] = []
        var previewIDs = Set<TitleID>()
        if !booksWithoutFullAudio.isEmpty {
            let isISBNQuery = query.filter(\.isNumber).count == query.count
                && [10, 13].contains(query.count)
            let lookupISBN = isISBNQuery ? query : (booksWithoutFullAudio.count == 1
                ? booksWithoutFullAudio[0].isbn?.first
                : nil)
            let storeResults: [ITunesAudiobook]
            do {
                storeResults = try await iTunes.search(query: query, isbn: lookupISBN)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard let archiveSearchError else { throw error }
                throw ProviderError.catalogsUnavailable(
                    archive: archiveSearchError.localizedDescription,
                    store: error.localizedDescription
                )
            }
            for book in booksWithoutFullAudio {
                guard let match = storeResults.first(where: {
                    Self.matches(book: book, candidateTitle: $0.title, candidateAuthor: $0.author)
                }) else { continue }
                let title = Self.iTunesTitle(match, matching: book)
                if previewIDs.insert(title.id).inserted {
                    previewTitles.append(title)
                }
            }
        }

        return bookTitles + fullAudioTitles + previewTitles
    }

    private static func openLibraryAudiobook(for book: Title) -> Title? {
        guard let identifier = book.internetArchiveIdentifiers?.first(where: {
            $0.localizedCaseInsensitiveContains("librivox")
        }) else { return nil }
        return Title(
            id: TitleID(source: .libriVox, value: identifier),
            name: book.name,
            author: book.author,
            year: book.year,
            format: .audio,
            total: 0,
            summary: book.summary,
            rating: book.rating,
            cover: book.cover
        )
    }

    private static func archiveTitle(_ audio: InternetArchiveAudiobook, matching book: Title) -> Title {
        Title(
            id: TitleID(source: .libriVox, value: audio.identifier),
            name: book.name,
            author: audio.author == "Unknown author" ? book.author : audio.author,
            year: audio.year ?? book.year,
            format: .audio,
            total: audio.duration,
            summary: book.summary,
            cover: book.cover
        )
    }

    private static func iTunesTitle(_ audio: ITunesAudiobook, matching book: Title) -> Title {
        Title(
            id: TitleID(source: .iTunes, value: String(audio.trackID)),
            name: audio.title,
            author: audio.author == "Unknown author" ? book.author : audio.author,
            year: book.year,
            format: .audio,
            total: audio.duration,
            cover: audio.artworkURL.map(Cover.url) ?? book.cover,
            audioPreviewURL: audio.previewURL
        )
    }

    private static func matches(_ audio: Title, book: Title) -> Bool {
        audio.format == .audio && normalized(audio.name) == normalized(book.name)
    }

    private static func matches(book: Title, candidateTitle: String, candidateAuthor: String) -> Bool {
        guard normalized(book.name) == normalized(candidateTitle) else { return false }
        guard book.author != "Unknown author", candidateAuthor != "Unknown author" else { return true }
        let expected = Set(normalized(book.author).split(separator: " "))
        let actual = Set(normalized(candidateAuthor).split(separator: " "))
        return expected.isEmpty || expected.isSubset(of: actual) || actual.isSubset(of: expected)
    }

    private static func normalized(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }
}

public struct AudiobookPlaybackProvider {
    private let internetArchive: InternetArchiveAudiobookSearchProvider

    public init(internetArchive: InternetArchiveAudiobookSearchProvider = InternetArchiveAudiobookSearchProvider()) {
        self.internetArchive = internetArchive
    }

    public func audioURLs(for title: Title) async throws -> [URL] {
        switch title.id.source {
        case .libriVox:
            let urls = try await internetArchive.audioURLs(for: title.id.value)
            guard !urls.isEmpty else { throw PlaybackError.noAudioFiles }
            return urls
        case .iTunes:
            guard let previewURL = title.audioPreviewURL else { throw PlaybackError.previewUnavailable }
            return [previewURL]
        case .openLibrary, .custom:
            throw PlaybackError.previewUnavailable
        }
    }

    public enum PlaybackError: LocalizedError {
        case noAudioFiles
        case previewUnavailable

        public var errorDescription: String? {
            switch self {
            case .noAudioFiles: "No playable MP3 chapters were found for this audiobook."
            case .previewUnavailable: "No playable audiobook audio is available."
            }
        }
    }
}

private struct ArchiveSearchResponse: Decodable {
    let response: ArchiveSearchDocuments
}

private struct ArchiveSearchDocuments: Decodable {
    let docs: [ArchiveSearchDocument]
}

private struct ArchiveSearchDocument: Decodable {
    let identifier: String?
    let title: String?
    let creator: [String]?
    let year: String?
    let runtime: String?

    enum CodingKeys: String, CodingKey {
        case identifier
        case title
        case creator
        case year
        case runtime
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        identifier = try container.decodeIfPresent(String.self, forKey: .identifier)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        year = Self.stringValue(in: container, forKey: .year)
        runtime = Self.stringValue(in: container, forKey: .runtime)
        if let values = try? container.decode([String].self, forKey: .creator) {
            creator = values
        } else {
            creator = try container.decodeIfPresent(String.self, forKey: .creator).map { [$0] }
        }
    }

    private static func stringValue(
        in container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        if let value = try? container.decode(String.self, forKey: key) { return value }
        if let value = try? container.decode(Int.self, forKey: key) { return String(value) }
        return nil
    }
}

private struct ArchiveMetadata: Decodable {
    let files: [ArchiveFile]
    let metadata: ArchiveMetadataDetails?
}

private struct ArchiveMetadataDetails: Decodable {
    let runtime: String?

    private enum CodingKeys: String, CodingKey {
        case runtime
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try? container.decode(String.self, forKey: .runtime) {
            runtime = value
        } else if let value = try? container.decode(Double.self, forKey: .runtime) {
            runtime = String(value)
        } else {
            runtime = nil
        }
    }
}

private struct ArchiveFile: Decodable {
    let name: String?
    let format: String?
    let length: String?

    private enum CodingKeys: String, CodingKey {
        case name
        case format
        case length
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        format = try container.decodeIfPresent(String.self, forKey: .format)
        if let value = try? container.decode(String.self, forKey: .length) {
            length = value
        } else if let value = try? container.decode(Double.self, forKey: .length) {
            length = String(value)
        } else {
            length = nil
        }
    }
}

private struct ITunesResponse: Decodable {
    let results: [ITunesResult]
}

private struct LibriVoxResponse: Decodable {
    let books: [LibriVoxRecord]
}

private struct LibriVoxRecord: Decodable {
    let title: String
    let totalTimeSeconds: Int?
    let authors: [LibriVoxAuthor]?
    let archiveURL: String?

    var archiveIdentifier: String? {
        guard let archiveURL,
              let url = URL(string: archiveURL)
        else { return nil }
        return url.pathComponents.last(where: { $0 != "details" })
    }

    enum CodingKeys: String, CodingKey {
        case title
        case totalTimeSeconds = "totaltimesecs"
        case authors
        case archiveURL = "url_iarchive"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title)
        if let seconds = try? container.decode(Int.self, forKey: .totalTimeSeconds) {
            totalTimeSeconds = seconds
        } else if let seconds = try? container.decode(String.self, forKey: .totalTimeSeconds) {
            totalTimeSeconds = Int(seconds)
        } else {
            totalTimeSeconds = nil
        }
        authors = try container.decodeIfPresent([LibriVoxAuthor].self, forKey: .authors)
        archiveURL = try container.decodeIfPresent(String.self, forKey: .archiveURL)
    }
}

private struct LibriVoxAuthor: Decodable {
    let firstName: String?
    let lastName: String?

    enum CodingKeys: String, CodingKey {
        case firstName = "first_name"
        case lastName = "last_name"
    }
}

private struct ITunesResult: Decodable {
    let trackID: Int?
    let collectionID: Int?
    let trackName: String?
    let collectionName: String?
    let artistName: String?
    let artworkURL: String?
    let previewURL: String?
    let trackTimeMillis: Int?
    let collectionTimeMillis: Int?

    enum CodingKeys: String, CodingKey {
        case trackID = "trackId"
        case collectionID = "collectionId"
        case trackName
        case collectionName
        case artistName
        case artworkURL = "artworkUrl100"
        case previewURL = "previewUrl"
        case trackTimeMillis
        case collectionTimeMillis
    }
}
