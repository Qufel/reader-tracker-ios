import Foundation
import Testing
@testable import ReaderTracker

private final class MockTMDBTrailerURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let body: Data
        if request.url?.path == "/3/search/movie" {
            body = Data(
                """
                {"results":[{
                  "id":123,
                  "title":"Dune",
                  "release_date":"2021-10-22"
                }]}
                """.utf8
            )
        } else {
            body = Data(
                """
                {"id":123,"title":"Dune","release_date":"2021-10-22","videos":{"results":[
                  {"key":"official","name":"Official Trailer","site":"YouTube","type":"Trailer","official":true},
                  {"key":"unofficial","name":"Fan Trailer","site":"YouTube","type":"Trailer","official":false},
                  {"key":"other-site","name":"Other Site Trailer","site":"Vimeo","type":"Trailer","official":true}
                ]}}
                """.utf8
            )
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

struct TMDBTrailerProviderTests {
    @Test func searchesMoviesAndLoadsYouTubeTrailers() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockTMDBTrailerURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let provider = TMDBTrailerProvider(apiKey: "test-key", session: session)

        let matches = try await provider.searchMovies(query: "Dune")
        #expect(matches.count == 1)
        #expect(matches[0].title == "Dune")
        #expect(matches[0].releaseYear == "2021")

        let movie = try await provider.movie(id: matches[0].id)
        #expect(movie.trailers.count == 2)
        #expect(movie.trailers[0].key == "official")
        let embedURL = try #require(movie.trailers[0].youtubeEmbedURL)
        let embedComponents = try #require(URLComponents(url: embedURL, resolvingAgainstBaseURL: false))
        #expect(embedComponents.host == "www.youtube-nocookie.com")
        #expect(embedComponents.path == "/embed/official")
        #expect(embedComponents.queryItems?.first(where: { $0.name == "origin" })?.value ==
                "https://www.youtube-nocookie.com")
    }

    @Test func rejectsInvalidYouTubeVideoKeys() {
        let video = TMDBVideo(
            key: "bad/key",
            name: "Invalid",
            site: "YouTube",
            type: "Trailer",
            official: true
        )

        #expect(video.youtubeEmbedURL == nil)
    }

    @Test func trailerPlayerBlocksNavigationOutsideEmbeddedPlayer() throws {
        let embeddedPlayerURL = try #require(
            URL(string: "https://www.youtube-nocookie.com/embed/abc123")
        )
        let youtubeWatchURL = try #require(URL(string: "https://www.youtube.com/watch?v=abc123"))
        let externalSiteURL = try #require(URL(string: "https://example.com/"))
        let appURL = try #require(URL(string: "youtube://watch/abc123"))

        #expect(YouTubeTrailerPlayer.allowsMainFrameNavigation(to: embeddedPlayerURL))
        #expect(!YouTubeTrailerPlayer.allowsMainFrameNavigation(to: youtubeWatchURL))
        #expect(!YouTubeTrailerPlayer.allowsMainFrameNavigation(to: externalSiteURL))
        #expect(!YouTubeTrailerPlayer.allowsMainFrameNavigation(to: appURL))
    }

    @Test func reportsMissingAPIKey() async {
        let provider = TMDBTrailerProvider(apiKey: "")

        do {
            _ = try await provider.searchMovies(query: "Dune")
            Issue.record("Expected a missing API key error.")
        } catch let error as TMDBTrailerProvider.ProviderError {
            #expect(error == .missingAPIKey)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
