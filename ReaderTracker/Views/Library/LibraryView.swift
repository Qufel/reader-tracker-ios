import SwiftUI

struct LibraryView: View {
    let vm: LibraryViewModel
    @State private var showingCustomEntry = false

    var body: some View {
        NavigationStack {
            List {
                if vm.isEmpty {
                    MockEmptyState(icon: "books.vertical",
                                   title: "Your Library Is Empty",
                                   message: "Add a book or audiobook to start tracking your reading.")
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else {
                    if !vm.currentlyReading.isEmpty {
                        Section("Currently Reading") {
                            ForEach(vm.currentlyReading) { card in
                                NavigationLink(value: card.id) {
                                    EntryCardView(state: card)
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .swipeActions(edge: .trailing) {
                                    Button("Remove", systemImage: "tray.and.arrow.down", role: .destructive) {
                                        vm.removeFromLibrary(card.id)
                                    }
                                }
                            }
                        }
                    }

                    if !vm.currentlyListening.isEmpty {
                        Section("Currently Listening") {
                            ForEach(vm.currentlyListening) { card in
                                NavigationLink(value: card.id) {
                                    EntryCardView(state: card)
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .swipeActions(edge: .trailing) {
                                    Button("Remove", systemImage: "tray.and.arrow.down", role: .destructive) {
                                        vm.removeFromLibrary(card.id)
                                    }
                                }
                            }
                        }
                    }

                    if !vm.shelves.isEmpty {
                        Section("Shelves") {
                            ForEach(vm.shelves) { card in
                                NavigationLink(value: card.id) {
                                    EntryCardView(state: card)
                                }
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .swipeActions(edge: .trailing) {
                                    Button("Remove", systemImage: "tray.and.arrow.down", role: .destructive) {
                                        vm.removeFromLibrary(card.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listRowSpacing(8)
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingCustomEntry = true } label: {
                        Label("Add Custom Entry", systemImage: "plus")
                    }
                }
            }
            .navigationDestination(for: TitleID.self) { id in
                if let title = vm.title(for: id) {
                    TitleDetailView(title: title, vm: vm)
                }
            }
            .sheet(isPresented: $showingCustomEntry) {
                CustomEntryView(vm: vm)
            }
        }
    }
}
