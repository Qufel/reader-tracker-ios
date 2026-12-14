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

private final class MockAudiobookSearchURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body: Data
        switch request.url?.host {
        case "openlibrary.org":
            body = Data(
                """
                {"docs":[{
                  "key":"/works/OL700001W",
                  "title":"Audiobook Search Sample",
                  "author_name":["Sample Writer"],
                  "first_publish_year":2020,
                  "number_of_pages_median":200,
                  "cover_i":123
                }]}
                """.utf8
            )
        case "archive.org":
            body = Data(#"{"response":{"docs":[]}}"#.utf8)
        case "itunes.apple.com":
            body = Data(
                """
                {"resultCount":1,"results":[{
                  "trackId":700001,
                  "trackName":"Audiobook Search Sample",
                  "artistName":"Sample Writer",
                  "artworkUrl100":"https://example.com/cover.jpg",
                  "previewUrl":"https://audio.example.com/preview.m4a",
                  "trackTimeMillis":180000
                }]}
                """.utf8
            )
        case "librivox.org":
            body = Data("<xml><books></books></xml>".utf8)
        default:
            body = Data()
        }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockAudiobookShortcutURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body: Data
        if request.url?.host == "openlibrary.org" {
            body = Data(
                """
                {"docs":[{
                  "key":"/works/OL700002W",
                  "title":"LibriVox Shortcut Sample",
                  "author_name":["Sample Writer"],
                  "ia":["sample_librivox_audio"]
                }]}
                """.utf8
            )
        } else if request.url?.host == "itunes.apple.com" {
            body = Data(#"{"resultCount":0,"results":[]}"#.utf8)
        } else {
            body = Data()
        }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockLibriVoxSearchURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body: Data
        switch request.url?.host {
        case "openlibrary.org":
            body = Data(
                """
                {"docs":[{
                  "key":"/works/OL700004W",
                  "title":"Letters of Two Brides",
                  "author_name":["Honoré de Balzac"]
                }]}
                """.utf8
            )
        case "librivox.org":
            body = Data(
                """
                <xml><books><book>
                  <id>52</id>
                  <title>Letters of Two Brides</title>
                  <description>Letters &amp; correspondence&lt;br /&gt;Community readers</description>
                  <totaltime>9:09:20</totaltime>
                  <totaltimesecs>32960</totaltimesecs>
                  <authors><author><first_name>Honoré de</first_name><last_name>Balzac</last_name></author></authors>
                  <coverart_thumbnail>https://archive.org/download/covers/letters-thumb.jpg</coverart_thumbnail>
                  <url_iarchive>https://archive.org/details/letters_brides_0709_librivox</url_iarchive>
                </book></books></xml>
                """.utf8
            )
        case "itunes.apple.com":
            body = Data(
                """
                {"resultCount":1,"results":[{
                  "trackId":700004,
                  "trackName":"Letters of Two Brides",
                  "previewUrl":"https://audio.example.com/preview.m4a",
                  "trackTimeMillis":0
                }]}
                """.utf8
            )
        case "archive.org":
            body = Data(#"{"response":{"docs":[]}}"#.utf8)
        default:
            body = Data(#"{"resultCount":0,"results":[]}"#.utf8)
        }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockLibriVoxNoMatchURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host
        let statusCode = host == "librivox.org" ? 404 : 200
        let body: Data
        switch host {
        case "openlibrary.org":
            body = Data(
                """
                {"docs":[{
                  "key":"/works/OL700005W",
                  "title":"LibriVox No Match Sample",
                  "author_name":["Sample Writer"]
                }]}
                """.utf8
            )
        case "itunes.apple.com":
            body = Data(
                """
                {"resultCount":1,"results":[{
                  "trackId":700005,
                  "trackName":"LibriVox No Match Sample",
                  "artistName":"Sample Writer",
                  "previewUrl":"https://audio.example.com/preview.m4a",
                  "trackTimeMillis":0
                }]}
                """.utf8
            )
        default:
            body = Data()
        }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: statusCode,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockArchiveMetadataURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = Data(
            """
            {"metadata":{"runtime":"01:30:00"},"files":[
              {"name":"chapter_02_64kb.mp3","format":"64Kbps MP3","length":"2400"},
              {"name":"chapter_01_64kb.mp3","format":"64Kbps MP3","length":"3000"},
              {"name":"sample.mp3","format":"MP3","length":"30"},
              {"name":"chapter_01_128kb.mp3","format":"128Kbps MP3","length":"3000"}
            ]}
            """.utf8
        )
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockArchiveMetadataWithoutRuntimeURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = Data(
            """
            {"files":[
              {"name":"chapter_01_64kb.mp3","format":"64Kbps MP3","length":"100000000"},
              {"name":"chapter_02_64kb.mp3","format":"64Kbps MP3","length":"200000000"}
            ]}
            """.utf8
        )
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockLibriVoxDurationURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = Data(
            """
            <?xml version="1.0" encoding="utf-8"?>
            <xml><books>
              <book>
                <id>53</id>
                <title>Letters of Two Brides</title>
                <totaltime>1:00:00</totaltime>
                <totaltimesecs>3600</totaltimesecs>
                <url_iarchive>https://archive.org/details/letters_brides_other</url_iarchive>
                <authors><author><first_name>Other</first_name><last_name>Author</last_name></author></authors>
              </book>
              <book>
                <id>52</id>
                <title>Letters of Two Brides</title>
                <description>Letters &amp; correspondence</description>
                <totaltime>9:09:19</totaltime>
                <totaltimesecs>32960</totaltimesecs>
                <authors><author><first_name>Honoré de</first_name><last_name>Balzac</last_name></author></authors>
              </book>
            </books></xml>
            """.utf8
        )
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class MockLibriVoxFormattedDurationURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body = Data(
            """
            <xml><books><book>
              <title>Formatted Runtime Sample</title>
              <totaltime>2:03:04</totaltime>
              <authors><author><first_name>Sample</first_name><last_name>Writer</last_name></author></authors>
            </book></books></xml>
            """.utf8
        )
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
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
        #expect(vm.library.sessions(for: title.id).contains { $0.amount == 400         }

        @Test func loggingAudiobookPositionInSecondsCapsAtDuration() {
            let title = Title(
                id: TitleID(source: .custom, value: "audio-seconds-position-test"),
                name: "Audio Seconds Position Test", author: "Author", format: .audio,
                total: 3_600, cover: .color(hex: "#000000"))
            let store = InMemoryStore(library: Library(
                titles: [title],
                entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
                sessions: [Session(titleID: title.id, date: .now, amount: 1_200)]))
            let vm = LibraryViewModel(store: store)

            #expect(vm.logSession(atPositionSeconds: 1_801, for: title))
            #expect(vm.library.done(for: title.id) == 1_801)
            #expect(vm.library.sessions(for: title.id).last?.amount == 601)

            #expect(vm.logSession(atPositionSeconds: 10_000, for: title))
            #expect(vm.library.done(for: title.id) == 3_600)
            #expect(vm.library.entries.first?.status == .finished)
        }

        @Test func librarySeparatesActiveBooksFromAudiobooksButKeepsShelvesTogether() {
            let book = Title(
                id: TitleID(source: .custom, value: "active-book"),
                name: "Active Book", author: "Author", format: .print,
                total: 100, cover: .color(hex: "#000000"))
            let audiobook = Title(
                id: TitleID(source: .custom, value: "active-audio"),
                name: "Active Audio", author: "Author", format: .audio,
                total: 0, cover: .color(hex: "#000000"))
            let wantedAudiobook = Title(
                id: TitleID(source: .custom, value: "wanted-audio"),
                name: "Wanted Audio", author: "Author", format: .audio,
                total: 7_200, cover: .color(hex: "#000000"))
            let library = Library(
                titles: [book, audiobook, wantedAudiobook],
                entries: [
                    LibraryEntry(titleID: book.id, status: .inProgress),
                    LibraryEntry(titleID: audiobook.id, status: .inProgress),
                    LibraryEntry(titleID: wantedAudiobook.id, status: .want)
                ],
                sessions: [Session(titleID: audiobook.id, date: .now, amount: 1_800)])
            let vm = LibraryViewModel(store: InMemoryStore(library: library))

            #expect(vm.currentlyReading.map(\.id) == [book.id])
            #expect(vm.currentlyListening.map(\.id) == [audiobook.id])
            #expect(vm.shelves.map(\.id) == [wantedAudiobook.id])
            #expect(vm.currentlyListening.first?.progress == nil)
            #expect(vm.currentlyListening.first?.progressText?.contains("duration unavailable") == true)
        })

        @Test func updatingAudiobookDurationPersistsItAndUpdatesRecentSnapshot() {
            let title = Title(
                id: TitleID(source: .libriVox, value: "duration-update"),
                name: "Duration Update", author: "Author", format: .audio,
                total: 0, cover: .color(hex: "#000000"))
            let vm = LibraryViewModel(store: InMemoryStore(library: Library(
                titles: [title],
                entries: [LibraryEntry(titleID: title.id, status: .inProgress)],
                recentTitles: [title]
            )))

            vm.updateTitleDuration(title.id, duration: 7_200)

            #expect(vm.title(for: title.id)?.total == 7_200)
            #expect(vm.library.recentTitles.first?.total == 7_200)
            #expect(vm.currentlyListening.first?.progress == 0)
        })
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

    @Test func audiobookSearchUsesITunesAsThePrimaryAudioSource() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockAudiobookSearchURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let provider = AudiobookSearchProvider(
            books: OpenLibrarySearchProvider(session: session),
            libriVox: LibriVoxDurationProvider(session: session),
            iTunes: ITunesAudiobookSearchProvider(session: session)
        )

        let titles = try await provider.search(query: "Audiobook Search Sample")

        #expect(titles.filter { $0.format == .print }.count == 1)
        let audiobook = try #require(titles.first { $0.format == .audio })
        #expect(audiobook.id == TitleID(source: .iTunes, value: "700001"))
        #expect(audiobook.total == 180)
        #expect(audiobook.isPlayableAudiobook)
    }

    @Test func itunesLookupProvidesAudiobookDuration() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockAudiobookSearchURLProtocol.self]
        let provider = ITunesAudiobookSearchProvider(
            session: URLSession(configuration: configuration)
        )

        #expect(try await provider.duration(for: "700001") == 180)
    }

    @Test func audiobookSearchDoesNotAddOpenLibraryLibriVoxShortcutWithoutITunesResult() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockAudiobookShortcutURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let provider = AudiobookSearchProvider(
            books: OpenLibrarySearchProvider(session: session),
            libriVox: LibriVoxDurationProvider(session: session),
            iTunes: ITunesAudiobookSearchProvider(session: session)
        )

        let titles = try await provider.search(query: "LibriVox Shortcut Sample")

        #expect(titles.filter { $0.format == .audio }.isEmpty)
    }

    @Test func audiobookSearchEnrichesITunesWithLibriVoxMetadata() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockLibriVoxSearchURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let provider = AudiobookSearchProvider(
            books: OpenLibrarySearchProvider(session: session),
            libriVox: LibriVoxDurationProvider(session: session),
            iTunes: ITunesAudiobookSearchProvider(session: session)
        )

        let titles = try await provider.search(query: "Letters of Two Brides")
        let audiobooks = titles.filter { $0.format == .audio }

        #expect(audiobooks.count == 1)
        #expect(audiobooks.first?.id == TitleID(source: .iTunes, value: "700004"))
        #expect(audiobooks.first?.author == "Honoré de Balzac")
        #expect(audiobooks.first?.audioPreviewURL == URL(string: "https://audio.example.com/preview.m4a"))
        #expect(audiobooks.first?.total == 32_960)
        #expect(audiobooks.first?.summary == "Letters & correspondence\nCommunity readers")
        #expect(audiobooks.first?.cover == .url(URL(string: "https://archive.org/download/covers/letters-thumb.jpg")!))
        #expect(audiobooks.first?.internetArchiveIdentifiers == ["letters_brides_0709_librivox"])
    }

    @Test func audiobookSearchKeepsITunesResultWhenLibriVoxReturnsNoMatches() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockLibriVoxNoMatchURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let provider = AudiobookSearchProvider(
            books: OpenLibrarySearchProvider(session: session),
            libriVox: LibriVoxDurationProvider(session: session),
            iTunes: ITunesAudiobookSearchProvider(session: session)
        )

        let titles = try await provider.search(query: "LibriVox No Match Sample")
        let audiobook = try #require(titles.first { $0.format == .audio })

        #expect(audiobook.id == TitleID(source: .iTunes, value: "700005"))
        #expect(audiobook.total == 0)
        #expect(audiobook.isPlayableAudiobook)
    }

    @Test func internetArchivePlaybackFindsOrderedFullAudiobookChapters() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockArchiveMetadataURLProtocol.self]
        let provider = InternetArchiveAudiobookSearchProvider(
            session: URLSession(configuration: configuration)
        )

        let urls = try await provider.audioURLs(for: "librivox-test")

        #expect(urls == [
            URL(string: "https://archive.org/download/librivox-test/chapter_01_64kb.mp3")!,
            URL(string: "https://archive.org/download/librivox-test/chapter_02_64kb.mp3")!
        ])
    }

    @Test func internetArchiveMetadataProvidesFullAudiobookDuration() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockArchiveMetadataURLProtocol.self]
        let provider = InternetArchiveAudiobookSearchProvider(
            session: URLSession(configuration: configuration)
        )

        #expect(try await provider.duration(for: "librivox-test") == 5_400)
    }

    @Test func internetArchiveFileSizesAreNotReportedAsAudioDuration() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockArchiveMetadataWithoutRuntimeURLProtocol.self]
        let provider = InternetArchiveAudiobookSearchProvider(
            session: URLSession(configuration: configuration)
        )

        #expect(try await provider.duration(for: "librivox-test") == nil)
    }

    @Test func libriVoxXMLProvidesDurationByMatchingTitleAndAuthor() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockLibriVoxDurationURLProtocol.self]
        let provider = LibriVoxDurationProvider(
            session: URLSession(configuration: configuration)
        )
        let title = Title(
            id: TitleID(source: .libriVox, value: "letters_brides_librivox"),
            name: "Letters of Two Brides", author: "Honore de Balzac", format: .audio,
            total: 0, cover: .color(hex: "#000000"))

        #expect(try await provider.duration(for: title) == 32_960)
    }

    @Test func libriVoxCatalogURLUsesExactQueryAndSupportedFields() throws {
        let url = try #require(
            LibriVoxDurationProvider.catalogURL(for: "Letters & Two Brides")
        )
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let queryItems = try #require(components.queryItems)

        #expect(components.host == "librivox.org")
        #expect(components.path == "/api/feed/audiobooks/")
        #expect(queryItems.first(where: { $0.name == "title" })?.value == "Letters & Two Brides")
        #expect(queryItems.first(where: { $0.name == "format" })?.value == "xml")
        #expect(queryItems.first(where: { $0.name == "extended" })?.value == "1")
        #expect(queryItems.first(where: { $0.name == "coverart" })?.value == "1")
        #expect(queryItems.first(where: { $0.name == "limit" })?.value == "50")
    }

    @Test func libriVoxXMLFallsBackToFormattedTotalTime() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockLibriVoxFormattedDurationURLProtocol.self]
        let provider = LibriVoxDurationProvider(
            session: URLSession(configuration: configuration)
        )
        let title = Title(
            id: TitleID(source: .libriVox, value: "formatted-runtime-sample"),
            name: "Formatted Runtime Sample", author: "Sample Writer", format: .audio,
            total: 0, cover: .color(hex: "#000000"))

        #expect(try await provider.duration(for: title) == 7_384)
    }

    @Test func titleDecodingSupportsAudioMetadataAndOlderSavedTitles() throws {
        let title = Title(
            id: TitleID(source: .iTunes, value: "123"),
            name: "Preview", author: "Author", format: .audio, total: 180,
            cover: .color(hex: "#000000"),
            audioPreviewURL: URL(string: "https://audio.example.com/preview.m4a")
        )
        let encoded = try JSONEncoder().encode(title)
        #expect(try JSONDecoder().decode(Title.self, from: encoded) == title)

        var oldTitle = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Title(
                id: TitleID(source: .openLibrary, value: "legacy"),
                name: "Legacy", author: "Author", format: .print, total: 100,
                cover: .color(hex: "#000000")
            ))) as? [String: Any]
        )
        oldTitle.removeValue(forKey: "internetArchiveIdentifiers")
        oldTitle.removeValue(forKey: "isbn")
        oldTitle.removeValue(forKey: "audioPreviewURL")
        let legacyData = try JSONSerialization.data(withJSONObject: oldTitle)
        let decodedLegacy = try JSONDecoder().decode(Title.self, from: legacyData)
        #expect(decodedLegacy.name == "Legacy")
        #expect(decodedLegacy.audioPreviewURL == nil)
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

    @Test func appCacheClearsDiskAndURLResponseCaches() throws {
        let temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        try Data("cached".utf8).write(to: temporaryDirectory.appendingPathComponent("entry"))

        let url = URL(string: "https://example.com/cache-test")!
        let request = URLRequest(url: url)
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Cache-Control": "max-age=3600"]
        )!
        let urlCache = URLCache(memoryCapacity: 1024, diskCapacity: 0, directory: nil)
        urlCache.storeCachedResponse(CachedURLResponse(response: response, data: Data("cached".utf8)), for: request)
        #expect(urlCache.cachedResponse(for: request) != nil)

        AppCache.clear(directory: temporaryDirectory, urlCache: urlCache)

        #expect(FileManager.default.fileExists(atPath: temporaryDirectory.path) == false)
        #expect(urlCache.cachedResponse(for: request) == nil)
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
