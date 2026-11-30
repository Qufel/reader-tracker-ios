import Foundation
import Observation

@MainActor
@Observable
public final class SearchViewModel {
    public var query: String = "" {
        didSet {
            guard oldValue != query else { return }
            results = []
            hasSearched = false
            isSearching = false
            errorMessage = nil
        }
    }
    public private(set) var results: [Title] = []
    public private(set) var isSearching = false
    public private(set) var hasSearched = false
    public private(set) var errorMessage: String?

    private let provider: any TitleSearchProvider

    public init(provider: any TitleSearchProvider) {
        self.provider = provider
        results = []
    }

    public func search() async {
        let searchQuery = query
        let normalizedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedQuery.isEmpty else {
            results = []
            isSearching = false
            hasSearched = false
            errorMessage = nil
            return
        }

        isSearching = true
        hasSearched = true
        defer {
            if query == searchQuery {
                isSearching = false
            }
        }
        errorMessage = nil
        do {
            let found = try await provider.search(query: normalizedQuery)
            guard query == searchQuery else { return }
            results = found
        } catch {
            guard query == searchQuery else { return }
            results = []
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "Could not complete the search."
        }
    }

    public static func local(library: LibraryViewModel) -> SearchViewModel {
        SearchViewModel(provider: LocalTitleSearchProvider { library.library.titles })
    }

    public static func remote() -> SearchViewModel {
        SearchViewModel(provider: OpenLibrarySearchProvider())
    }
}
