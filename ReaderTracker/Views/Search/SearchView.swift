import SwiftUI

struct SearchView: View {
    let vm: LibraryViewModel
    @State private var searchVM: SearchViewModel

    init(vm: LibraryViewModel) {
        self.vm = vm
        _searchVM = State(initialValue: .remote())
    }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = searchVM.errorMessage {
                    Section {
                        MockEmptyState(icon: "exclamationmark.triangle", title: "Search unavailable",
                                       message: errorMessage)
                    }
                } else if searchVM.isSearching {
                    Section {
                        HStack {
                            Spacer()
                            ProgressView("Searching Open Library…")
                            Spacer()
                        }
                    }
                } else if searchVM.results.isEmpty {
                    if searchVM.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if vm.library.recentTitles.isEmpty {
                            ContentUnavailableView(
                                "Search the catalog",
                                systemImage: "books.vertical",
                                description: Text("Find books by title or author in Open Library.")
                            )
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        } else {
                            Section("Recently Viewed") {
                                ForEach(vm.library.recentTitles) { title in
                                    NavigationLink(value: title) {
                                        SearchResultRow(title: title)
                                    }
                                }
                            }
                        }
                    } else if searchVM.hasSearched {
                        Section {
                            ContentUnavailableView.search(text: searchVM.query)
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                    }
                } else {
                    Section("Results") {
                        ForEach(searchVM.results) { title in
                            NavigationLink(value: title) {
                                SearchResultRow(title: title)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Search")
            .task(id: searchVM.query) {
                guard !searchVM.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return
                }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                await searchVM.search()
            }
            .navigationDestination(for: Title.self) { title in
                TitleDetailView(title: title, vm: vm)
                    .onAppear {
                        vm.recordRecentSearch(searchVM.query)
                        vm.recordRecentSearchSelection(title)
                    }
            }
        }
        .searchable(text: $searchVM.query, prompt: "Titles or authors") {
            if searchVM.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !vm.library.recentSearches.isEmpty {
                Section("Recent Searches") {
                    ForEach(vm.library.recentSearches, id: \.self) { query in
                        Text(query).searchCompletion(query)
                    }
                }
            }
        }
        .onSubmit(of: .search) {
            vm.recordRecentSearch(searchVM.query)
        }
    }
}

private struct SearchResultRow: View {
    let title: Title

    var body: some View {
        HStack(spacing: 12) {
            CoverView(cover: title.cover).frame(width: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(title.name).font(.headline)
                Text(title.author).font(.caption).foregroundStyle(.secondary)
                Text(title.format == .print ? "Book" : "Audiobook")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SearchView(vm: .preview)
}
