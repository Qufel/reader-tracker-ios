//
//  ReaderTrackerTests.swift
//  ReaderTrackerTests
//
//  Created by stud on 09/11/2026.
//

import Testing
import Foundation
@testable import ReaderTracker

private final class MockOpenLibraryURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let json = """
        {"docs":[{
          "key":"/works/OL893415W",
          "title":"Dune",
          "author_name":["Frank Herbert"],
          "first_publish_year":1965,
          "number_of_pages_median":533,
          "cover_i":123,
          "ratings_average":4.3,
          "first_sentence":["A beginning is the time for taking the most delicate care."]
        }]}
        """
        let response = HTTPURLResponse(url: request.url!, statusCode: 200,
                                       httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockGutendexURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body: Data
        if request.url?.host == "gutendex.com" {
            body = Data(
                """
                {"results":[
                  {
                    "id":42,
                    "title":"Dune",
                    "authors":[{"name":"Herbert, Frank"}],
                    "copyright":false,
                    "formats":{"text/plain; charset=utf-8":"https://www.gutenberg.org/cache/epub/42/pg42.txt.utf8"}
                  },
                  {
                    "id":43,
                    "title":"Protected Book",
                    "authors":[{"name":"Example Author"}],
                    "copyright":true,
                    "formats":{"text/plain; charset=utf-8":"https://www.gutenberg.org/cache/epub/43/pg43.txt.utf8"}
                  }
                ]}
                """.utf8
            )
        } else {
            body = Data(
                """
                *** START OF THE PROJECT GUTENBERG EBOOK DUNE ***

                This is the first opening paragraph.

                This is the second opening paragraph.

                This is the third opening paragraph.

                This is the fourth opening paragraph.

                This is the fifth opening paragraph.

                This text is beyond the sample.

                *** END OF THE PROJECT GUTENBERG EBOOK DUNE ***
                """.utf8
            )
        }

        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: GutendexReadingSampleProvider.ProviderError.invalidResponse)
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

struct ReaderTrackerTests {

    @Test func finishingEntryAddsOnlyTheMissingAmount() {
        let title = Title(
            id: TitleID(source: .custom, value: "test"),
            name: "Test",
            author: "Author",
            format: .print,
            total: 100,
            cover: .color(hex: "#000000"))
        var library = Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id)],
            sessions: [Session(titleID: title.id, date: .now, amount: 40)])

        LibraryService().finish(title.id, in: &library, on: .now)

        #expect(library.done(for: title.id) == 100)
        #expect(library.sessions.last?.amount == 60)
        #expect(library.entries.first?.status == .finished)
    }

    @Test func loggingSessionAddsSessionAndStartsEntry() {
        let store = InMemoryStore()
        let vm = LibraryViewModel(store: store)
        let title = Title(
            id: TitleID(source: .custom, value: "session-test"),
            name: "Session Test", author: "Author", format: .print,
            total: 100, cover: .color(hex: "#000000"))

        vm.logSession(title, amount: 25)

        #expect(vm.library.done(for: title.id) == 25)
        #expect(vm.library.entry(for: title.id)?.status == .inProgress)
        #expect(vm.library.sessions(for: title.id).count == 1)
    }

    @Test func loggingSessionNeverExceedsTitleTotal() {
        let title = Title(
            id: TitleID(source: .custom, value: "cap-test"),
            name: "Cap Test", author: "Author", format: .print,
            total: 500, cover: .color(hex: "#0F6B5C"))
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [Session(titleID: title.id, date: .now, amount: 451)]))
        let vm = LibraryViewModel(store: store)

        vm.logSession(title, amount: 100)

        #expect(vm.library.done(for: title.id) == 500)
        #expect(vm.library.sessions(for: title.id).contains { $0.amount == 49 })
        #expect(vm.library.entry(for: title.id)?.status == .finished)
    }

    @Test func loggingPositionAddsOnlyProgressSinceCurrentPage() {
        let title = Title(
            id: TitleID(source: .custom, value: "position-test"),
            name: "Position Test", author: "Author", format: .print,
            total: 500, cover: .color(hex: "#000000"))
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [Session(titleID: title.id, date: .now, amount: 451)]))
        let vm = LibraryViewModel(store: store)

        let didLog = vm.logSession(atPosition: 475, for: title)

        #expect(didLog)
        #expect(vm.library.done(for: title.id) == 475)
        #expect(vm.library.sessions(for: title.id).contains { $0.amount == 24 })
    }

    @Test func loggingPositionRejectsProgressBeyondBookOrBehindCurrentPage() {
        let title = Title(
            id: TitleID(source: .custom, value: "invalid-position-test"),
            name: "Invalid Position Test", author: "Author", format: .print,
            total: 500, cover: .color(hex: "#000000"))
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [Session(titleID: title.id, date: .now, amount: 451)]))
        let vm = LibraryViewModel(store: store)

        #expect(!vm.logSession(atPosition: 450, for: title))
        #expect(!vm.logSession(atPosition: 501, for: title))
        #expect(vm.library.done(for: title.id) == 451)
        #expect(vm.library.sessions(for: title.id).count == 1)
    }

    @Test func loggingAudiobookPositionCalculatesDeltaAndCapsAtDuration() {
        let title = Title(
            id: TitleID(source: .custom, value: "audio-position-test"),
            name: "Audio Position Test", author: "Author", format: .audio,
            total: 1_000, cover: .color(hex: "#000000"))
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [Session(titleID: title.id, date: .now, amount: 600)]))
        let vm = LibraryViewModel(store: store)

        let didLog = vm.logSession(atPosition: 17, for: title)

        #expect(didLog)
        #expect(vm.library.done(for: title.id) == 1_000)
        #expect(vm.library.sessions(for: title.id).contains { $0.amount == 400 })
        #expect(vm.library.entry(for: title.id)?.status == .finished)
    }

    @Test func removingSessionUpdatesProgressAndStatus() {
        let title = Title(
            id: TitleID(source: .custom, value: "remove-session"),
            name: "Remove Session", author: "Author", format: .print,
            total: 500, cover: .color(hex: "#0F6B5C"))
        let session = Session(titleID: title.id, date: .now, amount: 49)
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .finished)],
            sessions: [Session(titleID: title.id, date: .now, amount: 451), session]))
        let vm = LibraryViewModel(store: store)

        vm.removeSession(session.id, title: title)

        #expect(vm.library.done(for: title.id) == 451)
        #expect(vm.library.entry(for: title.id)?.status == .inProgress)
        #expect(vm.library.sessions(for: title.id).count == 1)
    }

    @Test func removingTitleFromLibraryPreservesEntryAndSessions() {
        let title = Title(
            id: TitleID(source: .openLibrary, value: "remove-from-library"),
            name: "Saved Title", author: "Author", format: .print,
            total: 500, cover: .color(hex: "#0F6B5C"))
        let session = Session(titleID: title.id, date: .now, amount: 125)
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [session]))
        let vm = LibraryViewModel(store: store)

        vm.removeFromLibrary(title.id)

        #expect(vm.library.isRemovedFromLibrary(title.id))
        #expect(vm.library.entry(for: title.id)?.status == .inProgress)
        #expect(vm.library.sessions(for: title.id) == [session])
        #expect(vm.isEmpty)

        vm.restoreToLibrary(title.id)

        #expect(!vm.library.isRemovedFromLibrary(title.id))
        #expect(vm.currentlyReading.count == 1)
        #expect(vm.library.done(for: title.id) == 125)
    }

    @Test func recentSearchSelectionMovesToFrontAndLimitsTen() {
        let store = InMemoryStore()
        let vm = LibraryViewModel(store: store)
        let first = Title(
            id: TitleID(source: .openLibrary, value: "recent-1"),
            name: "Recent 1", author: "Author", format: .print,
            total: 100, cover: .color(hex: "#000000"))
        let second = Title(
            id: TitleID(source: .openLibrary, value: "recent-2"),
            name: "Recent 2", author: "Author", format: .print,
            total: 100, cover: .color(hex: "#000000"))

        vm.recordRecentSearchSelection(first)
        vm.recordRecentSearchSelection(second)
        vm.recordRecentSearchSelection(first)

        #expect(vm.library.recentTitles.count == 2)
        #expect(vm.library.recentTitles.first == first)
    }

    @Test func recentSearchesMoveToFrontAndLimitTen() {
        let vm = LibraryViewModel(store: InMemoryStore())

        for index in 1...11 {
            vm.recordRecentSearch("Query \(index)")
        }
        vm.recordRecentSearch("  query 5 ")

        #expect(vm.library.recentSearches.count == 10)
        #expect(vm.library.recentSearches.first == "query 5")
        #expect(!vm.library.recentSearches.contains("Query 1"))
    }

    @Test func deletingCustomEntryRemovesAllRelatedData() {
        let title = Title(
            id: TitleID(source: .custom, value: "delete-test"),
            name: "Delete Test", author: "Author", format: .print,
            total: 100, cover: .color(hex: "#000000"))
        let store = InMemoryStore(library: Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [Session(titleID: title.id, date: .now, amount: 20)]))
        let vm = LibraryViewModel(store: store)

        vm.deleteCustomEntry(title.id)

        #expect(vm.library.titles.isEmpty)
        #expect(vm.library.entries.isEmpty)
        #expect(vm.library.sessions.isEmpty)
    }

    @Test func jsonStoreRoundTripsDates() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("library.json")
        let title = Title(
            id: TitleID(source: .custom, value: "test"),
            name: "Test",
            author: "Author",
            format: .print,
            total: 100,
            cover: .color(hex: "#000000"))
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let library = Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, startedAt: date)],
            sessions: [Session(titleID: title.id, date: date, amount: 10)])

        let store = JSONLibraryStore(url: url)
        try store.save(library)
        let loaded = try store.load()

        #expect(loaded == library)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func statsCalculateWithinCalendarWeek() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let title = Title(
            id: TitleID(source: .custom, value: "stats"),
            name: "Stats", author: "Author", format: .print,
            total: 100, cover: .color(hex: "#000000"))
        let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 23))!
        let sunday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 29))!
        let library = Library(
            titles: [title],
            entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
            sessions: [
                Session(titleID: title.id, date: monday, amount: 20),
                Session(titleID: title.id, date: sunday, amount: 30),
                Session(titleID: title.id, date: calendar.date(byAdding: .day, value: -8, to: monday)!, amount: 500)
            ])

        let stats = StatsCalculator().calculate(library: library, period: .week, now: monday, calendar: calendar)

        #expect(stats.pagesRead == 20)
    }

    @Test func openLibrarySearchMapsDocumentToPrintTitle() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockOpenLibraryURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let provider = OpenLibrarySearchProvider(session: session)

        let titles = try await provider.search(query: "Dune")

        #expect(titles.count == 1)
        #expect(titles.first?.name == "Dune")
        #expect(titles.first?.author == "Frank Herbert")
        #expect(titles.first?.format == .print)
        #expect(titles.first?.year == 1965)
        #expect(titles.first?.id.source == .openLibrary)
        #expect(titles.first?.cover == .url(URL(string: "https://covers.openlibrary.org/b/id/123-L.jpg")!))
    }

    @Test func readingSampleLoadsOnlyOpeningParagraphsFromVerifiedPublicDomainText() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockGutendexURLProtocol.self]
        let provider = GutendexReadingSampleProvider(session: URLSession(configuration: configuration))
        let title = Title(
            id: TitleID(source: .openLibrary, value: "OL123W"),
            name: "Dune", author: "Frank Herbert", format: .print,
            total: 500, cover: .color(hex: "#000000"))

        let lookup = try await provider.lookup(for: title)

        #expect(lookup.sample?.paragraphs.count == 5)
        #expect(lookup.sample?.paragraphs.first == "This is the first opening paragraph.")
        #expect(lookup.sample?.paragraphs.contains("This text is beyond the sample") == false)
        #expect(lookup.sourceURL == URL(string: "https://www.gutenberg.org/ebooks/42"))
    }

    @Test func readingSampleDoesNotDisplayCopyrightedText() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockGutendexURLProtocol.self]
        let provider = GutendexReadingSampleProvider(session: URLSession(configuration: configuration))
        let title = Title(
            id: TitleID(source: .openLibrary, value: "OL456W"),
            name: "Protected Book", author: "Example Author", format: .print,
            total: 300, cover: .color(hex: "#000000"))

        let lookup = try await provider.lookup(for: title)

        #expect(lookup.sample == nil)
        #expect(lookup.sourceURL.host == "www.gutenberg.org")
    }

    @Test func openLibrarySearchCacheNormalizesQueries() async throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let cache = OpenLibrarySearchCache(directory: temporaryDirectory)
        let title = Title(
            id: TitleID(source: .openLibrary, value: "cached"),
            name: "Cached", author: "Author", format: .print,
            total: 100, cover: .color(hex: "#000000"))

        await cache.save(query: "  Dune  ", titles: [title])
        let loaded = await cache.load(query: "dune")

        #expect(loaded == [title])
        try? FileManager.default.removeItem(at: temporaryDirectory)
    }

    @Test func openLibrarySearchIgnoresBlankQuery() async throws {
        let provider = OpenLibrarySearchProvider()
        #expect(try await provider.search(query: "   ") == [])
    }

    @Test func localSearchMatchesNameAndAuthor() async throws {
        let title = Title(
            id: TitleID(source: .custom, value: "search"),
            name: "The Left Hand", author: "Ursula Le Guin", format: .print,
            total: 300, cover: .color(hex: "#000000"))
        let provider = LocalTitleSearchProvider { [title] }

        #expect(try await provider.search(query: "guin") == [title])
        #expect(try await provider.search(query: "left") == [title])
    }

}
