import Foundation
import OSLog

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
    public let previewURL: URL?
    public let duration: Int

    public init(trackID: Int, title: String, author: String, artworkURL: URL?,
                previewURL: URL?, duration: Int) {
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
        case requestFailed(String)
        case invalidResponse

        public var errorDescription: String? {
            switch self {
            case let .requestFailed(reason): "Could not reach Internet Archive: \(reason)"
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
            throw ProviderError.requestFailed("Could not construct the search URL.")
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
        guard let url = components.url else {
            throw ProviderError.requestFailed("Could not construct the search URL.")
        }

        let data = try await requestData(url, lifetime: .oneDay)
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
            throw ProviderError.requestFailed("Could not construct the metadata URL.")
        }
        let data = try await requestData(url, lifetime: .thirtyDays)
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

    private func requestData(_ url: URL, lifetime: AudiobookAPICacheLifetime) async throws -> Data {
        do {
            return try await audiobookAPIData(
                from: url,
                service: .internetArchive,
                lifetime: lifetime,
                timeout: 30,
                session: session
            )
        } catch let AudiobookAPIRequestError.requestFailed(reason) {
            throw ProviderError.requestFailed(reason)
        } catch let AudiobookAPIRequestError.httpStatus(statusCode, url, _) {
            throw ProviderError.requestFailed("The service returned HTTP \(statusCode) at \(url.host ?? "unknown host")\(url.path).")
        } catch AudiobookAPIRequestError.invalidResponse {
            throw ProviderError.invalidResponse
        }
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
        case requestFailed(String)
        case invalidResponse

        public var errorDescription: String? {
            switch self {
            case let .requestFailed(reason): "Could not reach the iTunes audiobook catalog: \(reason)"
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
                  !title.isEmpty
            else { return nil }
            return ITunesAudiobook(
                trackID: trackID,
                title: title,
                author: result.artistName ?? "Unknown author",
                artworkURL: Self.httpsURL(result.artworkURL),
                previewURL: Self.httpsURL(result.previewURL),
                duration: max(0, (result.trackTimeMillis ?? result.collectionTimeMillis ?? 0) / 1_000)
            )
        }
    }

    public func duration(for trackID: String) async throws -> Int? {
        guard var components = URLComponents(string: "https://itunes.apple.com/lookup") else {
            throw ProviderError.requestFailed("Could not construct the lookup URL.")
        }
        components.queryItems = [
            URLQueryItem(name: "id", value: trackID),
            URLQueryItem(name: "entity", value: "audiobook")
        ]
        guard let url = components.url else {
            throw ProviderError.requestFailed("Could not construct the lookup URL.")
        }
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
            throw ProviderError.requestFailed("Could not construct the search URL.")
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
        guard let url = components.url else {
            throw ProviderError.requestFailed("Could not construct the search URL.")
        }
        return url
    }

    private func results(from url: URL) async throws -> [ITunesResult] {
        let data: Data
        do {
            data = try await audiobookAPIData(
                from: url,
                service: .itunes,
                lifetime: .oneDay,
                timeout: 20,
                session: session
            )
        } catch let AudiobookAPIRequestError.requestFailed(reason) {
            throw ProviderError.requestFailed(reason)
        } catch let AudiobookAPIRequestError.httpStatus(statusCode, url, _) {
            throw ProviderError.requestFailed("The service returned HTTP \(statusCode) at \(url.host ?? "unknown host")\(url.path).")
        } catch AudiobookAPIRequestError.invalidResponse {
            throw ProviderError.invalidResponse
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

    private static func httpsURL(_ value: String?) -> URL? {
        guard let value, var components = URLComponents(string: value) else { return nil }
        if components.scheme == "http" {
            components.scheme = "https"
        }
        guard components.scheme == "https" else { return nil }
        return components.url
    }
}

public struct LibriVoxDurationProvider {
    public enum ProviderError: LocalizedError {
        case requestFailed(String)
        case invalidResponse
        case noMatchingAudiobook

        public var errorDescription: String? {
            switch self {
            case let .requestFailed(reason): "Could not reach the LibriVox catalog: \(reason)"
            case .invalidResponse: "LibriVox returned an unexpected response."
            case .noMatchingAudiobook: "LibriVox did not return a matching audiobook duration."
            }
        }
    }

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static func catalogURL(for query: String) -> URL? {
        guard var components = URLComponents(string: "https://librivox.org/api/feed/audiobooks/") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "title", value: query),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "extended", value: "1"),
            URLQueryItem(name: "coverart", value: "1"),
            URLQueryItem(name: "limit", value: "50")
        ]
        return components.url
    }

    public func rawSearchResponse(query: String) async throws -> String {
        guard let url = Self.catalogURL(for: query) else {
            throw ProviderError.requestFailed("Could not construct the catalog URL.")
        }
        do {
            let data = try await audiobookAPIData(
                from: url,
                service: .libriVox,
                lifetime: .oneDay,
                timeout: 20,
                session: session
            )
            return String(decoding: data, as: UTF8.self)
        } catch let AudiobookAPIRequestError.httpStatus(404, _, data) {
            return String(decoding: data, as: UTF8.self)
        } catch let AudiobookAPIRequestError.requestFailed(reason) {
            throw ProviderError.requestFailed(reason)
        } catch let AudiobookAPIRequestError.httpStatus(statusCode, url, _) {
            throw ProviderError.requestFailed(
                "The service returned HTTP \(statusCode) at \(url.host ?? "unknown host")\(url.path)."
            )
        } catch AudiobookAPIRequestError.invalidResponse {
            throw ProviderError.invalidResponse
        }
    }

    public func search(query: String) async throws -> [LibriVoxAudiobook] {
        let records = try await fetchRecords(query: query)
        return records.compactMap { record -> LibriVoxAudiobook? in
            guard let title = record.title, !title.isEmpty else { return nil }
            return LibriVoxAudiobook(
                catalogID: record.catalogID,
                identifier: record.archiveIdentifier,
                title: title,
                author: record.displayAuthor,
                duration: record.durationSeconds ?? 0,
                summary: record.plainTextDescription,
                coverURL: record.coverURL,
                year: record.copyrightYear,
                language: record.language,
                sectionCount: record.sectionCount,
                catalogURL: record.catalogPage,
                rssURL: record.rssFeed,
                archiveZipURL: record.archiveZip
            )
        }
    }

    public func duration(for title: Title) async throws -> Int {
        let matchingRecords = try await fetchRecords(query: title.name)
            .filter { Self.matches($0, title: title) }
            .sorted { lhs, rhs in
                Self.matchScore(lhs, title: title) > Self.matchScore(rhs, title: title)
            }
        guard let duration = matchingRecords.compactMap(\.durationSeconds).first(where: { $0 > 0 }) else {
            throw ProviderError.noMatchingAudiobook
        }
        return duration
    }

    private func fetchRecords(query: String) async throws -> [LibriVoxRecord] {
        guard let url = Self.catalogURL(for: query) else {
            throw ProviderError.requestFailed("Could not construct the catalog URL.")
        }

        let data: Data
        do {
            data = try await audiobookAPIData(
                from: url,
                service: .libriVox,
                lifetime: .oneDay,
                timeout: 20,
                session: session
            )
        } catch let AudiobookAPIRequestError.requestFailed(reason) {
            throw ProviderError.requestFailed(reason)
        } catch let AudiobookAPIRequestError.httpStatus(404, _, _) {
            return []
        } catch let AudiobookAPIRequestError.httpStatus(statusCode, url, _) {
            throw ProviderError.requestFailed(
                "The service returned HTTP \(statusCode) at \(url.host ?? "unknown host")\(url.path)."
            )
        } catch AudiobookAPIRequestError.invalidResponse {
            throw ProviderError.invalidResponse
        }

        return try Self.decodeRecords(from: data)
    }

    private static func decodeRecords(from data: Data) throws -> [LibriVoxRecord] {
        do {
            return try JSONDecoder().decode(LibriVoxResponse.self, from: data).books
        } catch is DecodingError {
            throw ProviderError.invalidResponse
        }
    }

    private static func matches(_ candidate: LibriVoxRecord, title: Title) -> Bool {
        let expectedTitle = normalized(title.name)
        guard let candidateTitle = candidate.title else { return false }
        let normalizedCandidateTitle = normalized(candidateTitle)
        guard !expectedTitle.isEmpty,
              normalizedCandidateTitle == expectedTitle
                || normalizedCandidateTitle.hasPrefix(expectedTitle + " ")
                || expectedTitle.hasPrefix(normalizedCandidateTitle + " ")
        else { return false }

        if let archiveIdentifier = candidate.archiveIdentifier,
           archiveIdentifier.localizedCaseInsensitiveCompare(title.id.value) == .orderedSame {
            return true
        }
        guard title.author != "Unknown author" else { return true }
        guard let candidateAuthors = candidate.authors, !candidateAuthors.isEmpty else { return true }

        let expected = Set(normalized(title.author).split(separator: " "))
        return candidateAuthors.contains { author in
            let actual = Set(normalized([author.firstName, author.lastName].compactMap { $0 }.joined(separator: " "))
                .split(separator: " "))
            return expected.isEmpty
                || !expected.isDisjoint(with: actual)
                && (expected.isSubset(of: actual) || actual.isSubset(of: expected))
        }
    }

    private static func matchScore(_ candidate: LibriVoxRecord, title: Title) -> Int {
        var score = candidate.title.map { normalized($0) == normalized(title.name) ? 2 : 1 } ?? 0
        if candidate.archiveIdentifier?.localizedCaseInsensitiveCompare(title.id.value) == .orderedSame {
            score += 4
        }
        return score
    }

    private static func normalized(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .joined(separator: " ")
    }
}

public struct LibriVoxAudiobook: Equatable, Sendable {
    public let catalogID: String?
    public let identifier: String?
    public let title: String
    public let author: String
    public let duration: Int
    public let summary: String?
    public let coverURL: URL?
    public let year: Int?
    public let language: String?
    public let sectionCount: Int?
    public let catalogURL: URL?
    public let rssURL: URL?
    public let archiveZipURL: URL?

    public init(
        catalogID: String? = nil,
        identifier: String?,
        title: String,
        author: String,
        duration: Int,
        summary: String? = nil,
        coverURL: URL? = nil,
        year: Int? = nil,
        language: String? = nil,
        sectionCount: Int? = nil,
        catalogURL: URL? = nil,
        rssURL: URL? = nil,
        archiveZipURL: URL? = nil
    ) {
        self.catalogID = catalogID
        self.identifier = identifier
        self.title = title
        self.author = author
        self.duration = duration
        self.summary = summary
        self.coverURL = coverURL
        self.year = year
        self.language = language
        self.sectionCount = sectionCount
        self.catalogURL = catalogURL
        self.rssURL = rssURL
        self.archiveZipURL = archiveZipURL
    }
}

public struct AudiobookSearchProvider: TitleSearchProvider {
    private let books: OpenLibrarySearchProvider
    private let libriVox: LibriVoxDurationProvider
    private let iTunes: ITunesAudiobookSearchProvider

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "ReaderTracker",
        category: "AudiobookSearch"
    )

    public init(
        books: OpenLibrarySearchProvider = OpenLibrarySearchProvider(),
        libriVox: LibriVoxDurationProvider = LibriVoxDurationProvider(),
        iTunes: ITunesAudiobookSearchProvider = ITunesAudiobookSearchProvider()
    ) {
        self.books = books
        self.libriVox = libriVox
        self.iTunes = iTunes
    }

    public func search(query: String) async throws -> [Title] {
        let bookTitles = try await books.search(query: query)
        var libriVoxResults: [LibriVoxAudiobook] = []
        do {
            libriVoxResults = try await libriVox.search(query: query)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Self.logger.error("LibriVox search failed: \(error.localizedDescription, privacy: .private)")
        }

        var iTunesResults: [ITunesAudiobook] = []
        do {
            iTunesResults = try await iTunes.search(query: query)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            Self.logger.error("iTunes audiobook search failed: \(error.localizedDescription, privacy: .private)")
        }

        var matchedTrackIDs = Set<Int>()
        let libriVoxTitles = libriVoxResults.map { audiobook in
            let matchingITunes = iTunesResults.first {
                Self.matches(audiobook: audiobook, candidateTitle: $0.title, candidateAuthor: $0.author)
            }
            if let matchingITunes { matchedTrackIDs.insert(matchingITunes.trackID) }
            let matchingBook = bookTitles.first {
                Self.matches(title: audiobook.title, author: audiobook.author, book: $0)
            }
            return Self.libriVoxTitle(
                audiobook,
                matchingBook: matchingBook,
                enrichedBy: matchingITunes
            )
        }

        let unmatchedITunesTitles = iTunesResults
            .filter { !matchedTrackIDs.contains($0.trackID) }
            .map { audio in
                Self.iTunesTitle(
                    audio,
                    matchingBook: bookTitles.first { Self.matches(book: $0, audio: audio) }
                )
            }

        return bookTitles + libriVoxTitles + unmatchedITunesTitles
    }

    private static func iTunesTitle(
        _ audio: ITunesAudiobook,
        matchingBook: Title?
    ) -> Title {
        return Title(
            id: TitleID(source: .iTunes, value: String(audio.trackID)),
            name: audio.title,
            author: enrichedAuthor(audio.author, fallback: matchingBook?.author),
            year: matchingBook?.year,
            format: .audio,
            total: audio.duration,
            summary: matchingBook?.summary,
            cover: audio.artworkURL.map(Cover.url) ?? matchingBook?.cover ?? .color(hex: "#000000"),
            audioPreviewURL: audio.previewURL
        )
    }

    private static func libriVoxTitle(
        _ audiobook: LibriVoxAudiobook,
        matchingBook: Title?,
        enrichedBy audio: ITunesAudiobook?
    ) -> Title {
        let source: Source
        let idValue: String
        if let identifier = audiobook.identifier {
            source = .libriVox
            idValue = identifier
        } else if let audio {
            source = .iTunes
            idValue = String(audio.trackID)
        } else {
            source = .libriVox
            idValue = "catalog:\(audiobook.catalogID ?? normalized(audiobook.title))"
        }

        let archiveIdentifiers = audiobook.identifier.map { [$0] }
            ?? matchingBook?.internetArchiveIdentifiers
        let author = enrichedAuthor(audiobook.author, fallback: audio?.author)
        return Title(
            id: TitleID(source: source, value: idValue),
            name: audiobook.title,
            author: enrichedAuthor(author, fallback: matchingBook?.author),
            year: audiobook.year ?? matchingBook?.year,
            format: .audio,
            total: audiobook.duration > 0 ? audiobook.duration : (audio?.duration ?? 0),
            summary: audiobook.summary ?? matchingBook?.summary,
            cover: audiobook.coverURL.map(Cover.url)
                ?? audio?.artworkURL.map(Cover.url)
                ?? matchingBook?.cover
                ?? .color(hex: "#000000"),
            internetArchiveIdentifiers: archiveIdentifiers,
            audioPreviewURL: audio?.previewURL,
            libriVoxCatalogID: audiobook.catalogID,
            audioLanguage: audiobook.language,
            audioSectionCount: audiobook.sectionCount,
            audioCatalogURL: audiobook.catalogURL,
            audioRSSURL: audiobook.rssURL,
            audioArchiveZipURL: audiobook.archiveZipURL
        )
    }

    private static func enrichedAuthor(
        _ author: String,
        fallback: String?
    ) -> String {
        guard isMissingAuthor(author) else { return author }
        if let fallback, !isMissingAuthor(fallback) { return fallback }
        return "Unknown author"
    }

    private static func matches(book: Title, audio: ITunesAudiobook) -> Bool {
        normalized(book.name) == normalized(audio.title)
            && authorsMatch(book.author, audio.author)
    }

    private static func matches(
        audiobook: LibriVoxAudiobook,
        candidateTitle: String,
        candidateAuthor: String
    ) -> Bool {
        normalized(audiobook.title) == normalized(candidateTitle)
            && authorsMatch(audiobook.author, candidateAuthor)
    }

    private static func matches(title: String, author: String, book: Title) -> Bool {
        normalized(title) == normalized(book.name)
            && authorsMatch(author, book.author)
    }

    private static func authorsMatch(_ expectedAuthor: String, _ candidateAuthor: String) -> Bool {
        guard !isMissingAuthor(expectedAuthor), !isMissingAuthor(candidateAuthor) else { return true }
        let expected = Set(normalized(expectedAuthor).split(separator: " "))
        let actual = Set(normalized(candidateAuthor).split(separator: " "))
        return expected.isEmpty || expected.isSubset(of: actual) || actual.isSubset(of: expected)
    }

    private static func isMissingAuthor(_ author: String) -> Bool {
        author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || author.localizedCaseInsensitiveCompare("Unknown author") == .orderedSame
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
            let archiveIdentifier = title.internetArchiveIdentifiers?.first
                ?? (title.id.value.hasPrefix("catalog:") ? nil : title.id.value)
            if let archiveIdentifier {
                do {
                    let urls = try await internetArchive.audioURLs(for: archiveIdentifier)
                    if !urls.isEmpty { return urls }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    guard title.audioPreviewURL != nil else { throw error }
                }
            }
            guard let previewURL = title.audioPreviewURL else { throw PlaybackError.previewUnavailable }
            return [previewURL]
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
    let catalogID: String?
    let title: String?
    let description: String?
    let totalTimeSeconds: Int?
    let totalTime: String?
    let authors: [LibriVoxAuthor]?
    let archiveURL: String?
    let coverArt: String?
    let coverArtThumbnail: String?
    let copyrightYear: Int?
    let language: String?
    let sectionCount: Int?
    let catalogPageURL: String?
    let rssURL: String?
    let archiveZipURL: String?

    var plainTextDescription: String? {
        guard let description else { return nil }
        let decoded = Self.decodeHTMLEntities(in: description)
        let lineBreaks = decoded.replacingOccurrences(
            of: #"(?i)<br\s*/?>"#,
            with: "\n",
            options: .regularExpression
        )
        let text = lineBreaks.replacingOccurrences(
            of: #"<[^>]+>"#,
            with: "",
            options: .regularExpression
        )
        let normalized = Self.decodeHTMLEntities(in: text)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }

    var coverURL: URL? {
        Self.httpsURL(coverArtThumbnail) ?? Self.httpsURL(coverArt)
    }

    var catalogPage: URL? {
        Self.httpsURL(catalogPageURL)
    }

    var rssFeed: URL? {
        Self.httpsURL(rssURL)
    }

    var archiveZip: URL? {
        Self.httpsURL(archiveZipURL)
    }

    var durationSeconds: Int? {
        if let totalTimeSeconds, totalTimeSeconds > 0 {
            return totalTimeSeconds
        }
        guard let totalTime else { return nil }
        let components = totalTime.split(separator: ":")
        guard !components.isEmpty,
              components.count <= 3
        else { return nil }
        let values = components.compactMap { Int($0) }
        guard values.count == components.count,
              values.allSatisfy({ $0 >= 0 }),
              values.dropFirst().allSatisfy({ $0 < 60 })
        else { return nil }
        return values.reduce(0) { $0 * 60 + $1 }
    }

    var archiveIdentifier: String? {
        guard let archiveURL,
              let url = URL(string: archiveURL),
              url.host?.localizedCaseInsensitiveContains("archive.org") == true
        else { return nil }
        return url.pathComponents.last(where: { $0 != "details" })
    }

    var displayAuthor: String {
        guard let authors, !authors.isEmpty else { return "Unknown author" }
        return authors.map {
            [$0.firstName, $0.lastName]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private static func httpsURL(_ value: String?) -> URL? {
        guard let value, var components = URLComponents(string: value) else { return nil }
        if components.scheme == "http" {
            components.scheme = "https"
        }
        guard components.scheme == "https" else { return nil }
        return components.url
    }

    private static func decodeHTMLEntities(in value: String) -> String {
        value
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    enum CodingKeys: String, CodingKey {
        case catalogID = "id"
        case title
        case description
        case totalTimeSeconds = "totaltimesecs"
        case totalTime = "totaltime"
        case authors
        case archiveURL = "url_iarchive"
        case coverArt = "coverart_jpg"
        case coverArtThumbnail = "coverart_thumbnail"
        case copyrightYear = "copyright_year"
        case language
        case sectionCount = "num_sections"
        case catalogPageURL = "url_librivox"
        case rssURL = "url_rss"
        case archiveZipURL = "url_zip_file"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        catalogID = Self.decodeString(container, forKey: .catalogID)
        title = Self.decodeString(container, forKey: .title)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        description = Self.decodeString(container, forKey: .description)
        totalTimeSeconds = Self.decodeInt(container, forKey: .totalTimeSeconds)
        totalTime = Self.decodeString(container, forKey: .totalTime)
        if let values = try? container.decode([LibriVoxAuthor].self, forKey: .authors) {
            authors = values
        } else if let value = try? container.decode(LibriVoxAuthor.self, forKey: .authors) {
            authors = [value]
        } else {
            authors = nil
        }
        archiveURL = Self.decodeString(container, forKey: .archiveURL)
        coverArt = Self.decodeString(container, forKey: .coverArt)
        coverArtThumbnail = Self.decodeString(container, forKey: .coverArtThumbnail)
        copyrightYear = Self.decodeInt(container, forKey: .copyrightYear)
        language = Self.decodeString(container, forKey: .language)
        sectionCount = Self.decodeInt(container, forKey: .sectionCount)
        catalogPageURL = Self.decodeString(container, forKey: .catalogPageURL)
        rssURL = Self.decodeString(container, forKey: .rssURL)
        archiveZipURL = Self.decodeString(container, forKey: .archiveZipURL)
    }

    private static func decodeString(
        _ container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> String? {
        if let value = try? container.decode(String.self, forKey: key) { return value }
        if let value = try? container.decode(Int.self, forKey: key) { return String(value) }
        if let value = try? container.decode(Double.self, forKey: key) { return String(value) }
        return nil
    }

    private static func decodeInt(
        _ container: KeyedDecodingContainer<CodingKeys>,
        forKey key: CodingKeys
    ) -> Int? {
        if let value = try? container.decode(Int.self, forKey: key) { return value }
        if let value = try? container.decode(String.self, forKey: key) {
            return Int(value) ?? Double(value).map { Int($0.rounded()) }
        }
        if let value = try? container.decode(Double.self, forKey: key) {
            return Int(value.rounded())
        }
        return nil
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

private enum AudiobookAPIRequestError: Error {
    case requestFailed(String)
    case httpStatus(Int, URL, Data)
    case invalidResponse
}

private enum AudiobookAPICacheLifetime {
    case oneDay
    case thirtyDays

    var interval: TimeInterval {
        switch self {
        case .oneDay: 24 * 60 * 60
        case .thirtyDays: 30 * 24 * 60 * 60
        }
    }
}

private enum AudiobookAPIService: String {
    case internetArchive
    case itunes
    case libriVox

    var minimumRequestInterval: TimeInterval {
        switch self {
        case .internetArchive, .libriVox: 1
        case .itunes: 3
        }
    }

    var maximumStaleCacheAge: TimeInterval {
        switch self {
        case .internetArchive, .libriVox: 30 * 24 * 60 * 60
        case .itunes: 24 * 60 * 60
        }
    }
}

private actor AudiobookAPIResponseCache {
    static let shared = AudiobookAPIResponseCache()

    private struct Entry: Codable {
        let data: Data
        let cachedAt: Date
    }

    private let directory: URL

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = cacheDirectory.appendingPathComponent(
                "ReaderTracker/AudiobookAPI/v1",
                isDirectory: true
            )
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    func load(_ url: URL, maxAge: TimeInterval) -> Data? {
        guard let entry = readEntry(for: url),
              Date.now.timeIntervalSince(entry.cachedAt) <= maxAge
        else { return nil }
        return entry.data
    }

    func save(_ data: Data, for url: URL) {
        guard data.count <= 5 * 1024 * 1024 else { return }
        let entry = Entry(data: data, cachedAt: .now)
        guard let encoded = try? JSONEncoder().encode(entry) else { return }
        try? encoded.write(to: fileURL(for: url), options: .atomic)
        pruneIfNeeded()
    }

    private func readEntry(for url: URL) -> Entry? {
        guard let encoded = try? Data(contentsOf: fileURL(for: url)) else { return nil }
        return try? JSONDecoder().decode(Entry.self, from: encoded)
    }

    private func pruneIfNeeded() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ), files.count > 500 else { return }

        let oldestFirst = files.sorted {
            let lhsDate = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rhsDate = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lhsDate < rhsDate
        }
        for file in oldestFirst.prefix(files.count - 500) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func fileURL(for url: URL) -> URL {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in url.absoluteString.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return directory.appendingPathComponent(String(format: "%016llx", hash)).appendingPathExtension("json")
    }
}

private actor AudiobookAPIRequestGate {
    static let shared = AudiobookAPIRequestGate()

    private var nextAllowedRequest: [AudiobookAPIService: Date] = [:]

    func waitForTurn(for service: AudiobookAPIService) async throws {
        let now = Date.now
        let next = nextAllowedRequest[service] ?? .distantPast
        let delay = max(0, next.timeIntervalSince(now))
        nextAllowedRequest[service] = max(now, next).addingTimeInterval(service.minimumRequestInterval)
        if delay > 0 {
            try await Task.sleep(for: .seconds(delay))
        }
    }

    func pause(_ service: AudiobookAPIService, for seconds: TimeInterval) {
        nextAllowedRequest[service] = Date.now.addingTimeInterval(max(seconds, 1))
    }
}

private func audiobookAPIData(
    from url: URL,
    service: AudiobookAPIService,
    lifetime: AudiobookAPICacheLifetime,
    timeout: TimeInterval,
    session: URLSession
) async throws -> Data {
    let cache = AudiobookAPIResponseCache.shared
    if let cached = await cache.load(url, maxAge: lifetime.interval) {
        return cached
    }

    try await AudiobookAPIRequestGate.shared.waitForTurn(for: service)
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    request.setValue("ReaderTracker/1.0", forHTTPHeaderField: "User-Agent")

    let data: Data
    let response: URLResponse
    do {
        (data, response) = try await session.data(for: request)
    } catch {
        if error is CancellationError { throw error }
        if let stale = await cache.load(url, maxAge: service.maximumStaleCacheAge) {
            return stale
        }
        throw AudiobookAPIRequestError.requestFailed(error.localizedDescription)
    }
    guard let http = response as? HTTPURLResponse else {
        throw AudiobookAPIRequestError.invalidResponse
    }
    guard (200...299).contains(http.statusCode) else {
        if http.statusCode == 429 || http.statusCode == 503 {
            await AudiobookAPIRequestGate.shared.pause(
                service,
                for: retryAfterInterval(from: http) ?? 60
            )
        }
        if let stale = await cache.load(url, maxAge: service.maximumStaleCacheAge) {
            return stale
        }
        throw AudiobookAPIRequestError.httpStatus(http.statusCode, http.url ?? url, data)
    }

    await cache.save(data, for: url)
    return data
}

private func retryAfterInterval(from response: HTTPURLResponse) -> TimeInterval? {
    guard let value = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
    if let seconds = TimeInterval(value) { return seconds }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "EEE',' dd MMM yyyy HH:mm:ss z"
    return formatter.date(from: value)?.timeIntervalSinceNow
}
