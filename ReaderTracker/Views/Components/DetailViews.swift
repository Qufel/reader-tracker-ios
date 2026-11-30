import Foundation
import SwiftUI
import AVFoundation

private struct DescriptionHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct ExpandableDescription: View {
    let text: String
    @State private var isExpanded = false
    @State private var needsExpansion = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.subheadline)
                .lineLimit(isExpanded ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
                .animation(.easeInOut(duration: 0.28), value: isExpanded)
                .background {
                    Text(text)
                        .font(.subheadline)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(0)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: DescriptionHeightPreferenceKey.self,
                                    value: proxy.size.height)
                            }
                        }
                }

            if needsExpansion {
                Button(isExpanded ? "Less" : "More") {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        isExpanded.toggle()
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppColors.primary)
                .transition(.opacity)
            }
        }
        .onPreferenceChange(DescriptionHeightPreferenceKey.self) { measuredHeight in
            let lineHeight = UIFont.preferredFont(forTextStyle: .subheadline).lineHeight
            needsExpansion = measuredHeight > lineHeight * 4 + 1
        }
    }
}

struct TitleDetailView: View {
    let title: Title
    let vm: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var detailVM: TitleDetailViewModel

    init(title: Title, vm: LibraryViewModel) {
        self.title = title
        self.vm = vm
        _detailVM = State(initialValue: TitleDetailViewModel(title: title, library: vm))
    }

    @State private var showingReadingSample = false
    @State private var showingAudioSample = false
    @State private var showingTrailer = false
    @State private var showingLogSession = false
    @State private var showingDeleteConfirmation = false

    private var themeColor: Color {
        title.format == .print ? AppColors.primary : AppColors.secondary
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    CoverView(cover: title.cover)
                        .frame(width: 112, height: 168)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 7) {
                        Text(title.name)
                            .font(.title3.bold())
                            .lineLimit(3)
                        Text(title.author)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let year = title.year {
                            Text(year.description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if let rating = title.rating {
                            HStack(spacing: 2) {
                                ForEach(0..<5, id: \.self) { index in
                                    Image(systemName: Double(index) < rating ? "star.fill" : "star")
                                        .font(.caption)
                                        .foregroundStyle(.primary)
                                }
                                Text(String(format: " %.1f", rating)).font(.caption)
                            }
                        }
                        HStack(spacing: 6) {
                            Text(title.format == .print ? "Book" : "Audiobook")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(themeColor)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(themeColor.opacity(0.12), in: Capsule())
                            if let status = vm.library.entry(for: title.id)?.status {
                                StatusBadge(status: status)
                            }
                        }
                        if title.total > 0 {
                            Text(title.format == .print ? "\(title.total) Pages" : "\(title.total / 60) Minutes")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if title.format == .audio {
                            Text("Duration unavailable")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let summary = title.summary {
                    ExpandableDescription(text: summary)
                }

                if let entry = vm.library.entry(for: title.id) {
                    if entry.status == .inProgress || entry.status == .finished {
                        ProgressCard(title: title, vm: vm)
                    }

                    if vm.library.isRemovedFromLibrary(title.id) {
                        primaryAction("Add Back to Library", icon: "tray.and.arrow.up") {
                            vm.restoreToLibrary(title.id)
                        }
                    } else if entry.status == .inProgress {
                        VStack(spacing: 10) {
                            primaryAction(title.format == .print ? "Log Reading Session" : "Log Listening Session",
                                          icon: "plus.circle") {
                                showingLogSession = true
                            }
                            Button("Mark Finished", systemImage: "checkmark") {
                                detailVM.markFinished()
                            }
                            .frame(maxWidth: .infinity)
                            .buttonStyle(.bordered)
                            .tint(themeColor)
                        }
                    } else if entry.status == .want {
                        primaryAction(title.format == .print ? "Start Reading" : "Start Listening",
                                      icon: title.format == .print ? "book" : "headphones") {
                            detailVM.startReading()
                        }
                    }

                    mediaActions
                    SessionList(title: title, vm: vm)
                    NotesEditor(title: title, vm: vm, entry: entry)
                } else {
                    primaryAction(title.format == .print ? "Start Reading" : "Start Listening",
                                  icon: title.format == .print ? "book" : "headphones") {
                        vm.addTitle(title, status: .inProgress)
                    }
                    Button("Add to Want", systemImage: "bookmark") {
                        detailVM.addToLibrary()
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.bordered)
                    .tint(themeColor)
                    mediaActions
                    NotesEditor(title: title, vm: vm, entry: nil)
                }

                if title.isCustom {
                    Button("Delete Custom Entry", role: .destructive) { showingDeleteConfirmation = true }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .confirmationDialog("Delete Custom Entry?", isPresented: $showingDeleteConfirmation) {
                            Button("Delete", role: .destructive) {
                                vm.deleteCustomEntry(title.id)
                                dismiss()
                            }
                        } message: {
                            Text("This removes the title and all of its reading sessions.")
                        }
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 8)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(title.format == .print ? "Book Details" : "Audiobook Details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingReadingSample) {
            ReadingSampleView(title: title)
        }
        .sheet(isPresented: $showingAudioSample) {
            AudioSampleView(title: title)
        }
        .sheet(isPresented: $showingTrailer) {
            TrailerView(title: title)
        }
        .sheet(isPresented: $showingLogSession) {
            LogSessionView(title: title, vm: vm)
        }
    }

    private func primaryAction(
        _ title: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundStyle(.white)
                .background(themeColor, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var mediaActions: some View {
        HStack(spacing: 8) {
            if title.format == .print {
                Button {
                    showingReadingSample = true
                } label: {
                    Label("Read Sample", systemImage: "book")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(themeColor)
            } else if title.isPlayableAudiobook {
                Button {
                    showingAudioSample = true
                } label: {
                    Label("Listen", systemImage: "headphones")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(themeColor)
            }

            if title.format == .print {
                Button {
                    showingTrailer = true
                } label: {
                    Label("Trailer", systemImage: "play.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(themeColor)
            }
        }
    }
}

struct ProgressCard: View {
    let title: Title
    let vm: LibraryViewModel

    var body: some View {
        let done = vm.library.done(for: title.id)
        let progress = title.total > 0 ? min(Double(done) / Double(title.total), 1) : 0
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(Int(progress * 100))%").font(.title3.bold())
                Spacer()
                Text(title.format == .print
                     ? "\(done) of \(title.total) pages"
                     : "\(done / 3600)h \(done % 3600 / 60)m listened")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: progress)
                .tint(title.format == .print ? AppColors.primary : AppColors.secondary)
            let entry = vm.library.entry(for: title.id)
            if let started = entry?.startedAt {
                let startedText = "Started \(started.formatted(.dateTime.day().month(.abbreviated).year()))"
                if let finished = entry?.finishedAt {
                    Text("\(startedText) · Finished \(finished.formatted(.dateTime.day().month(.abbreviated).year()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(startedText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.systemGray4), lineWidth: 0.5))
    }
}

struct SessionList: View {
    let title: Title
    let vm: LibraryViewModel

    var body: some View {
        let sessions = vm.library.sessions(for: title.id)
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Last Sessions").font(.title3.bold())
                ForEach(sessions.prefix(5)) { session in
                    HStack {
                        Text(session.date.formatted(.dateTime.day().month(.abbreviated).weekday(.wide).year()))
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("+\(title.format == .print ? "\(session.amount) Pages" : "\(session.amount / 60) Minutes")")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.systemGray4), lineWidth: 0.5))
                    .swipeActions(edge: .trailing) {
                        Button("Delete", role: .destructive) {
                            vm.removeSession(session.id, title: title)
                        }
                    }
                }
            }
        }
    }
}

struct NotesEditor: View {
    let title: Title
    let vm: LibraryViewModel
    let entry: LibraryEntry?
    @State private var notes = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes").font(.title3.bold())
            TextField("Add a thought or quote…", text: $notes, axis: .vertical)
                .textFieldStyle(.plain)
                .padding(12)
                .frame(minHeight: 60, alignment: .top)
                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.systemGray4), lineWidth: 0.5))
                .onAppear { notes = entry?.notes ?? "" }
                .onChange(of: notes) { _, newValue in
                    vm.updateNotes(title.id, notes: newValue)
                }
        }
    }
}

struct LogSessionView: View {
    let title: Title
    let vm: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var positionText = ""
    @State private var isDismissing = false
    @FocusState private var isPositionFocused: Bool

    private var position: Int? {
        guard let position = Int(positionText), position > 0 else { return nil }
        return position
    }

    private var maximumPosition: Int? {
        guard title.total > 0 else { return nil }
        let unit = title.format == .audio ? 60 : 1
        return title.total / unit + (title.total % unit == 0 ? 0 : 1)
    }

    private func targetAmount(for position: Int) -> Int? {
        guard title.format == .audio else { return position }
        let (amount, overflow) = position.multipliedReportingOverflow(by: 60)
        guard !overflow else { return nil }
        return title.total > 0 ? min(amount, title.total) : amount
    }

    private var canSave: Bool {
        guard let position else { return false }
        if let maximumPosition, position > maximumPosition { return false }
        let currentAmount = vm.library.done(for: title.id)
        guard let targetAmount = targetAmount(for: position) else { return false }
        return targetAmount > currentAmount && (title.total <= 0 || targetAmount <= title.total)
    }

    private var positionPrompt: String {
        title.format == .print ? "Current page" : "Current minute"
    }

    private var positionPlaceholder: String {
        title.format == .print ? "Page" : "Minute"
    }

    private var validationMessage: String? {
        guard !isDismissing else { return nil }
        guard let position else { return nil }
        if !canSave {
            if let maximumPosition, position > maximumPosition {
                return "Enter a position no higher than \(maximumPosition)."
            }
            return "Enter a position beyond your current progress."
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Session") {
                    TextField(positionPrompt, text: $positionText, prompt: Text(positionPlaceholder))
                        .keyboardType(.numberPad)
                        .focused($isPositionFocused)
                    if let validationMessage {
                        Text(validationMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    DatePicker("Date", selection: $date, displayedComponents: [.date])
                }
            }
            .navigationTitle(title.format == .print ? "Log Reading Session" : "Log Listening Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let position else { return }
                        isDismissing = true
                        guard vm.logSession(atPosition: position, for: title, date: date) else {
                            isDismissing = false
                            return
                        }
                        dismiss()
                    }
                    .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isPositionFocused = false }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }
}

struct ReadingSampleView: View {
    let title: Title
    @Environment(\.dismiss) private var dismiss
    @State private var lookup: ReadingSampleLookup?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var retryCount = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .frame(maxWidth: 620, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 28)
            }
            .navigationTitle("Reading Sample")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .task(id: retryCount) { await loadSample() }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            ProgressView("Finding a public-domain sample…")
                .frame(maxWidth: .infinity, minHeight: 220)
        } else if let errorMessage {
            VStack(alignment: .leading, spacing: 16) {
                Text(errorMessage)
                    .foregroundStyle(.secondary)
                if let gutenbergSearchURL {
                    Link("Open Project Gutenberg search", destination: gutenbergSearchURL)
                        .font(.footnote.weight(.medium))
                }
                Button("Try Again") { retryCount += 1 }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, minHeight: 220, alignment: .center)
        } else if let lookup, let sample = lookup.sample {
            VStack(alignment: .leading, spacing: 18) {
                Text(title.name)
                    .font(.title2.weight(.semibold))
                Text(title.author)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, -12)

                ForEach(Array(sample.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.system(.body, design: .serif))
                        .lineSpacing(7)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Link("Read more at Project Gutenberg", destination: sample.sourceURL)
                    .font(.footnote.weight(.medium))
                    .padding(.top, 8)
            }
        } else if let lookup {
            VStack(alignment: .leading, spacing: 12) {
                Text("No verified public-domain full text was found for this book.")
                    .font(.body)
                Link("Search Project Gutenberg", destination: lookup.sourceURL)
                    .font(.footnote.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 220, alignment: .center)
        }
    }

    private var gutenbergSearchURL: URL? {
        guard var components = URLComponents(string: "https://www.gutenberg.org/ebooks/search/") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "query", value: "\(title.name) \(title.author)")
        ]
        return components.url
    }

    @MainActor
    private func loadSample() async {
        isLoading = true
        lookup = nil
        errorMessage = nil
        do {
            lookup = try await GutendexReadingSampleProvider().lookup(for: title)
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct AudioSampleView: View {
    let title: Title
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVQueuePlayer?
    @State private var isPlaying = false
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                CoverView(cover: title.cover)
                    .frame(width: 140, height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Image(systemName: isPlaying ? "waveform" : "headphones")
                    .font(.system(size: 64))
                    .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                Text(title.name).font(.title3.bold())
                Text(title.id.source == .libriVox ? "Full public-domain audiobook" : "iTunes preview")
                    .foregroundStyle(.secondary)
                if isLoading {
                    ProgressView("Preparing audio…")
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                    Button("Try Again") { Task { await loadAudio() } }
                        .buttonStyle(.bordered)
                }
                HStack(spacing: 28) {
                    Button {
                        togglePlayback()
                    } label: {
                        Label(isPlaying ? "Pause" : "Play",
                              systemImage: isPlaying ? "pause.fill" : "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isLoading || errorMessage != nil || player == nil)
                    if title.id.source == .libriVox {
                        Button {
                            player?.advanceToNextItem()
                        } label: {
                            Label("Next chapter", systemImage: "forward.end.fill")
                        }
                        .disabled(isLoading || (player?.items().count ?? 0) < 2)
                    }
                }
                Spacer()
            }
            .padding()
            .task(id: title.id) { await loadAudio() }
            .onDisappear {
                player?.pause()
                player?.removeAllItems()
            }
            .navigationTitle("Listen")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }

    @MainActor
    private func loadAudio() async {
        isLoading = true
        errorMessage = nil
        do {
            let urls = try await AudiobookPlaybackProvider().audioURLs(for: title)
            guard !Task.isCancelled else { return }
            player = AVQueuePlayer(items: urls.map { AVPlayerItem(url: $0) })
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    private func togglePlayback() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                player.play()
                isPlaying = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct TrailerView: View {
    let title: Title
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.9))
                VStack(spacing: 16) {
                    Image(systemName: "play.circle.fill").font(.system(size: 64)).foregroundStyle(.white)
                    Text(title.name).font(.headline).foregroundStyle(.white)
                    Text("Official audiobook trailer") .foregroundStyle(.white.opacity(0.75))
                }
            }
            .aspectRatio(16/9, contentMode: .fit)
            .padding()
            .navigationTitle("Trailer")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

struct CustomEntryView: View {
    let vm: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var entryVM: CustomEntryViewModel

    init(vm: LibraryViewModel) {
        self.vm = vm
        _entryVM = State(initialValue: CustomEntryViewModel(library: vm))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Title", text: $entryVM.name)
                    TextField("Author", text: $entryVM.author)
                    TextField("Year", text: $entryVM.yearText).keyboardType(.numberPad)
                    Picker("Format", selection: $entryVM.format) {
                        Text("Book").tag(Format.print)
                        Text("Audiobook").tag(Format.audio)
                    }
                    TextField(entryVM.format == .print ? "Pages" : "Duration (minutes)", text: $entryVM.totalText)
                        .keyboardType(.numberPad)
                }
                Section("Shelf") {
                    Picker("Status", selection: $entryVM.status) {
                        Text("Want to Read").tag(ProgressStatus.want)
                        Text("Currently Reading").tag(ProgressStatus.inProgress)
                        Text("Finished").tag(ProgressStatus.finished)
                    }
                }
            }
            .navigationTitle("Add Custom Entry")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entryVM.save()
                        dismiss()
                    }.disabled(!entryVM.isValid)
                }
            }
        }
    }
}
