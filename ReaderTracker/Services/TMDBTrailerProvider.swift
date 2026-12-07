import Foundation

public struct TMDBMovie: Decodable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let releaseDate: String?
    public let videos: TMDBVideoCollection?

    public var releaseYear: String? {
        guard let releaseDate, releaseDate.count >= 4 else { return nil }
        return String(releaseDate.prefix(4))
    }

    public var trailers: [TMDBVideo] {
        (videos?.results ?? [])
            .filter { $0.site == "YouTube" && ($0.type == "Trailer" || $0.type == "Teaser") }
            .sorted { $0.official && !$1.official }
    }
}

public struct TMDBVideo: Decodable, Equatable, Identifiable, Sendable {
    public let key: String
    public let name: String
    public let site: String
    public let type: String
    public let official: Bool

    public var id: String { key }

    public var youtubeEmbedURL: URL? {
        guard site == "YouTube",
              !key.isEmpty,
              key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.youtube-nocookie.com"
        components.path = "/embed/\(key)"
        components.queryItems = [
            URLQueryItem(name: "playsinline", value: "1"),
            URLQueryItem(name: "controls", value: "1"),
            URLQueryItem(name: "rel", value: "0"),
            URLQueryItem(name: "origin", value: "https://www.youtube-nocookie.com")
        ]
        return components.url
    }
}

public struct TMDBVideoCollection: Decodable, Equatable, Sendable {
    public let results: [TMDBVideo]
}

public struct TMDBTrailerProvider {
    public enum ProviderError: LocalizedError, Equatable {
        case missingAPIKey
        case invalidURL
        case invalidResponse
        case requestFailed
        case httpStatus(Int)

        public var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                "Add a TMDB API key in Settings to search for adaptations."
            case .invalidURL, .invalidResponse:
                "TMDB returned an unexpected response."
            case .requestFailed:
                "Could not reach TMDB."
            case .httpStatus(let status):
                status == 401
                    ? "TMDB rejected the API key. Check it in Settings."
                    : "TMDB request failed (HTTP \(status))."
            }
        }
    }

    public static let apiKeyDefaultsKey = "tmdbAPIKey"

    private let apiKey: String
    private let session: URLSession

    public init(
        apiKey: String = UserDefaults.standard.string(forKey: apiKeyDefaultsKey) ?? "",
        session: URLSession = .shared
    ) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.session = session
    }

    public func searchMovies(query: String) async throws -> [TMDBMovie] {
        var components = URLComponents(string: "https://api.themoviedb.org/3/search/movie")
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "query", value: query)
        ]
        let response: TMDBSearchResponse = try await request(components: components)
        return response.results
    }

    public func movie(id: Int) async throws -> TMDBMovie {
        var components = URLComponents(string: "https://api.themoviedb.org/3/movie/\(id)")
        components?.queryItems = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "append_to_response", value: "videos")
        ]
        return try await request(components: components)
    }

    private func request<Response: Decodable>(
        components: URLComponents?
    ) async throws -> Response {
        guard !apiKey.isEmpty else { throw ProviderError.missingAPIKey }
        guard let url = components?.url else { throw ProviderError.invalidURL }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ProviderError.requestFailed
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ProviderError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw ProviderError.httpStatus(httpResponse.statusCode)
        }

        do {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            return try decoder.decode(Response.self, from: data)
        } catch {
            throw ProviderError.invalidResponse
        }
    }
}

private struct TMDBSearchResponse: Decodable {
    let results: [TMDBMovie]
}
