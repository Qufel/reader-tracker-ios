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
                            ProgressView("Searching books and audiobooks…")
                            Spacer()
                        }
                    }
                } else if searchVM.results.isEmpty {
                    if searchVM.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if vm.library.recentTitles.isEmpty {
                            ContentUnavailableView(
                                "Search the catalog",
                                systemImage: "books.vertical",
                                description: Text("Find books and audiobooks by title or author.")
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
                    let books = searchVM.results.filter { $0.format == .print }
                    let audiobooks = searchVM.results.filter { $0.format == .audio }
                    if !books.isEmpty {
                        Section("Books") {
                            ForEach(books) { title in
                                NavigationLink(value: title) {
                                    SearchResultRow(title: title)
                                }
                            }
                        }
                    }
                    if !audiobooks.isEmpty {
                        Section("Audiobooks") {
                            ForEach(audiobooks) { title in
                                NavigationLink(value: title) {
                                    SearchResultRow(title: title)
                                }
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
                Label(title.format == .print ? "Book" : "Audiobook",
                      systemImage: title.format == .print ? "book" : "headphones")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(title.format == .print ? AppColors.primary : AppColors.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    SearchView(vm: .preview)
}
