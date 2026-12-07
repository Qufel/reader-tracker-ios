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
    @State private var resolvedDuration: Int?
    @State private var durationLookupError: String?

    private var displayTitle: Title {
        guard let resolvedDuration else { return title }
        var updated = title
        updated.total = resolvedDuration
        return updated
    }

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
                            FormatBadge(format: title.format)
                            if let status = vm.library.entry(for: title.id)?.status {
                                StatusBadge(status: status, format: title.format)
                            }
                        }
                        if displayTitle.total > 0 {
                            Text(title.format == .print ? "\(displayTitle.total) Pages" : Self.durationText(displayTitle.total))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if title.format == .audio {
                            Text(durationLookupError.map { "Duration unavailable: \($0)" } ?? "Duration unavailable")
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
                        ProgressCard(title: displayTitle, vm: vm)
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
                    if title.format == .audio {
                        AudiobookDataDebugView(
                            title: displayTitle,
                            entry: entry,
                            sessions: vm.library.sessions(for: title.id)
                        )
                    }
                } else {
                    primaryAction(title.format == .print ? "Start Reading" : "Start Listening",
                                  icon: title.format == .print ? "book" : "headphones") {
                        vm.addTitle(displayTitle, status: .inProgress)
                    }
                    Button("Add to Want", systemImage: "bookmark") {
                        vm.addTitle(displayTitle, status: .want)
                    }
                    .frame(maxWidth: .infinity)
                    .buttonStyle(.bordered)
                    .tint(themeColor)
                    mediaActions
                    NotesEditor(title: title, vm: vm, entry: nil)
                    if title.format == .audio {
                        AudiobookDataDebugView(title: displayTitle, entry: nil, sessions: [])
                    }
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
        .task(id: title.id) { await resolveAudiobookDuration() }
        .sheet(isPresented: $showingReadingSample) {
            ReadingSampleView(title: title)
        }
        .sheet(isPresented: $showingAudioSample) {
            AudioSampleView(title: title)
        }
        .sheet(isPresented: $showingTrailer) {
            TrailerView(title: title, library: vm)
        }
        .sheet(isPresented: $showingLogSession) {
            LogSessionView(title: displayTitle, vm: vm)
        }
    }

    @MainActor
    private func resolveAudiobookDuration() async {
        guard title.format == .audio else { return }
        guard title.total <= 0 || title.id.source == .libriVox else { return }
        var lookupErrors: [String] = []

        if title.id.source == .libriVox {
            do {
                let duration = try await LibriVoxDurationProvider().duration(for: title)
                guard !Task.isCancelled else { return }
                saveResolvedDuration(duration)
                return
            } catch is CancellationError {
                return
            } catch {
                lookupErrors.append("LibriVox: \(error.localizedDescription)")
            }
        }

        if title.id.source == .libriVox {
            do {
                if let duration = try await InternetArchiveAudiobookSearchProvider().duration(for: title.id.value) {
                    guard !Task.isCancelled else { return }
                    saveResolvedDuration(duration)
                    return
                }
            } catch is CancellationError {
                return
            } catch {
                lookupErrors.append("Internet Archive: \(error.localizedDescription)")
            }
        }

        do {
            let provider = ITunesAudiobookSearchProvider()
            let duration: Int?
            if title.id.source == .iTunes {
                if let trackDuration = try await provider.duration(for: title.id.value) {
                    duration = trackDuration
                } else {
                    duration = try await provider.duration(for: title)
                }
            } else {
                duration = try await provider.duration(for: title)
            }
            guard !Task.isCancelled else { return }
            if let duration {
                saveResolvedDuration(duration)
            } else {
                durationLookupError = lookupErrors.isEmpty
                    ? "No runtime was reported by LibriVox, Internet Archive, or iTunes."
                    : lookupErrors.joined(separator: " ")
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            lookupErrors.append("iTunes: \(error.localizedDescription)")
            durationLookupError = lookupErrors.joined(separator: " ")
        }
    }

    @MainActor
    private func saveResolvedDuration(_ duration: Int) {
        resolvedDuration = duration
        vm.updateTitleDuration(title.id, duration: duration)
        durationLookupError = nil
    }

    private static func durationText(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        if hours == 0 { return "\(minutes)m" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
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
                Text(progressHeading(done: done, progress: progress))
                    .font(.title3.bold())
                Spacer()
                if title.total > 0 {
                    Text(progressDetail(done: done))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if title.total > 0 {
                ProgressView(value: progress)
                    .tint(AppColors.primary)
            } else if title.format == .audio {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(AppColors.primary)
            }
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

    private func progressHeading(done: Int, progress: Double) -> String {
        if title.format == .audio, title.total <= 0 {
            return "\(Self.durationText(done)) listened"
        }
        return "\(Int(progress * 100))%"
    }

    private func progressDetail(done: Int) -> String {
        guard title.format == .audio else { return "\(done) of \(title.total) pages" }
        let left = max(title.total - done, 0)
        return "\(Self.durationText(done)) of \(Self.durationText(title.total)) · \(Self.durationText(left)) left"
    }

    private static func durationText(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        if hours == 0 { return "\(minutes)m" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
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
                        Text(title.format == .print
                             ? "+\(session.amount) Pages"
                             : "+\(Self.durationText(session.amount)) listened")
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

    private static func durationText(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        let remainder = seconds % 60
        if hours > 0 {
            return remainder > 0 ? "\(hours)h \(minutes)m" : (minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h")
        }
        return remainder > 0 ? "\(minutes)m \(remainder)s" : "\(minutes)m"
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

private struct AudiobookDataDebugView: View {
    let title: Title
    let entry: LibraryEntry?
    let sessions: [Session]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Audiobook Data (Temporary)")
                .font(.title3.bold())

            Group {
                row("ID source", title.id.source.rawValue)
                row("ID value", title.id.value)
                row("Title", title.name)
                row("Author", title.author)
                row("Year", title.year.map(String.init) ?? "—")
                row("Format", title.format.rawValue)
                row("Duration (seconds)", String(title.total))
                row("Duration (formatted)", title.total > 0 ? Self.durationText(title.total) : "Unavailable")
                row("Summary", title.summary ?? "—")
                row("Rating", title.rating.map(String.init(describing:)) ?? "—")
                row("Cover", coverDescription)
                row("Internet Archive IDs", title.internetArchiveIdentifiers?.joined(separator: ", ") ?? "—")
                row("ISBN", title.isbn?.joined(separator: ", ") ?? "—")
                row("Audio preview URL", title.audioPreviewURL?.absoluteString ?? "—")
                row("Playable", title.isPlayableAudiobook ? "Yes" : "No")
                row("Custom entry", title.isCustom ? "Yes" : "No")
                row("Library status", entry?.status.rawValue ?? "Not in library")
                row("Started at", entry?.startedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                row("Finished at", entry?.finishedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                row("Notes", entry.map { $0.notes.isEmpty ? "—" : $0.notes } ?? "—")
                row("Logged listening time (seconds)", String(sessions.reduce(0) { $0 + $1.amount }))
                row("Sessions", sessions.isEmpty ? "—" : sessions.map {
                    "\($0.date.formatted(date: .abbreviated, time: .shortened)): \($0.amount) seconds"
                }.joined(separator: "\n"))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.systemGray4), lineWidth: 0.5))
    }

    private var coverDescription: String {
        switch title.cover {
        case .url(let url): "URL: \(url.absoluteString)"
        case .asset(let name): "Asset: \(name)"
        case .color(let hex): "Color: \(hex)"
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static func durationText(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        let remainingSeconds = seconds % 60
        return "\(hours)h \(minutes)m \(remainingSeconds)s"
    }
}

struct LogSessionView: View {
    let title: Title
    let vm: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var positionText = ""
    @State private var selectedHour: Int
    @State private var selectedMinute: Int
    @State private var isDismissing = false
    @FocusState private var isPositionFocused: Bool

    init(title: Title, vm: LibraryViewModel) {
        self.title = title
        self.vm = vm
        let currentSeconds = vm.library.done(for: title.id)
        let currentMinutes = currentSeconds / 60 + (currentSeconds % 60 == 0 ? 0 : 1)
        let maximumMinutes = title.total > 0
            ? min(title.total / 60 + (title.total % 60 == 0 ? 0 : 1), 999 * 60 + 59)
            : 999 * 60 + 59
        let initialPosition = min(currentMinutes, maximumMinutes)
        _selectedHour = State(initialValue: initialPosition / 60)
        _selectedMinute = State(initialValue: initialPosition % 60)
    }

    private var position: Int? {
        guard let position = Int(positionText), position > 0 else { return nil }
        return position
    }

    private var maximumAudioPositionMinutes: Int {
        guard title.total > 0 else { return 999 * 60 + 59 }
        return min(title.total / 60 + (title.total % 60 == 0 ? 0 : 1), 999 * 60 + 59)
    }

    private var maximumAudioHour: Int {
        maximumAudioPositionMinutes / 60
    }

    private var maximumAudioMinute: Int {
        selectedHour == maximumAudioHour ? maximumAudioPositionMinutes % 60 : 59
    }

    private var audioPositionSeconds: Int {
        let selectedSeconds = selectedHour * 3600 + selectedMinute * 60
        return title.total > 0 ? min(selectedSeconds, title.total) : selectedSeconds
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
        if title.format == .audio {
            return audioPositionSeconds > vm.library.done(for: title.id)
                && (title.total <= 0 || audioPositionSeconds <= title.total)
        }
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
        if title.format == .audio {
            return canSave ? nil : "Choose a position after your current listening progress."
        }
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
                    if title.format == .audio {
                        HStack(spacing: 0) {
                            Picker("Hours", selection: $selectedHour) {
                                ForEach(0...maximumAudioHour, id: \.self) { hour in
                                    Text("\(hour) hr").tag(hour)
                                }
                            }
                            .pickerStyle(.wheel)

                            Picker("Minutes", selection: $selectedMinute) {
                                ForEach(0...maximumAudioMinute, id: \.self) { minute in
                                    Text("\(minute) min").tag(minute)
                                }
                            }
                            .pickerStyle(.wheel)
                        }
                        .frame(height: 130)
                        Text(title.total > 0
                             ? "Maximum position: \(Self.durationText(title.total))"
                             : "Duration unavailable · maximum position 999h 59m")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        TextField(positionPrompt, text: $positionText, prompt: Text(positionPlaceholder))
                            .keyboardType(.numberPad)
                            .focused($isPositionFocused)
                    }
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
            .onChange(of: selectedHour) { _, _ in
                selectedMinute = min(selectedMinute, maximumAudioMinute)
            }
            .onChange(of: title.total) { _, _ in
                selectedHour = min(selectedHour, maximumAudioHour)
                selectedMinute = min(selectedMinute, maximumAudioMinute)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        isDismissing = true
                        let didSave: Bool
                        if title.format == .audio {
                            didSave = vm.logSession(
                                atPositionSeconds: audioPositionSeconds,
                                for: title,
                                date: date
                            )
                        } else if let position {
                            didSave = vm.logSession(atPosition: position, for: title, date: date)
                        } else {
                            didSave = false
                        }
                        guard didSave else {
                            isDismissing = false
                            return
                        }
                        dismiss()
                    }
                    .disabled(!canSave)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    if title.format == .print {
                        Spacer()
                        Button("Done") { isPositionFocused = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private static func durationText(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        if hours == 0 { return "\(minutes)m" }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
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
            lookup = try await ProjectGutenbergReadingSampleProvider().lookup(for: title)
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
    let library: LibraryViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TMDBTrailerProvider.apiKeyDefaultsKey) private var apiKey = ""
    @State private var searchQuery: String
    @State private var movies: [TMDBMovie] = []
    @State private var selectedMovieID: Int?
    @State private var selectedMovie: TMDBMovie?
    @State private var selectedTrailerKey: String?
    @State private var playerInstanceID = UUID()
    @State private var isLoading = false
    @State private var errorMessage: String?

    init(title: Title, library: LibraryViewModel) {
        self.title = title
        self.library = library
        _searchQuery = State(initialValue: title.name)
        _selectedMovieID = State(initialValue: library.library.adaptationMovieID(for: title.id))
    }

    var body: some View {
        NavigationStack {
            Group {
                if apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "TMDB API Key Required",
                        systemImage: "key",
                        description: Text("Add your key in Settings to find adaptations and trailers.")
                    )
                } else if selectedMovieID != nil {
                    selectedAdaptation
                } else {
                    movieSearch
                }
            }
            .navigationTitle("Adaptations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                if let selectedMovieID {
                    await loadMovie(id: selectedMovieID)
                } else {
                    await searchMovies()
                }
            }
            .onAppear {
                playerInstanceID = UUID()
            }
        }
    }

    private var movieSearch: some View {
        List {
            Section {
                TextField("Search movie title", text: $searchQuery)
                    .onSubmit { Task { await searchMovies() } }
                Button("Search") { Task { await searchMovies() } }
                    .disabled(searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
            }

            if isLoading {
                Section { ProgressView("Searching TMDB…") }
            } else if let errorMessage {
                Section {
                    Text(errorMessage).foregroundStyle(.secondary)
                    Button("Try Again") { Task { await searchMovies() } }
                }
            } else if movies.isEmpty {
                Section {
                    Text("No movie matches found. Try another search, then choose the adaptation.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("Choose the adaptation") {
                    ForEach(movies) { movie in
                        Button {
                            select(movie)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(movie.title).foregroundStyle(.primary)
                                    if let year = movie.releaseYear {
                                        Text(year).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }

            Section {
                Text("Movie data from TMDB. Trailers play here and are hosted by YouTube.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var selectedAdaptation: some View {
        Group {
            if let selectedMovie {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let video = activeTrailer {
                            YouTubeTrailerPlayer(video: video)
                                .aspectRatio(16 / 9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .accessibilityLabel("Trailer player")
                                .id(playerInstanceID)
                        } else {
                            ContentUnavailableView(
                                "No Trailer Available",
                                systemImage: "play.rectangle",
                                description: Text("TMDB has no YouTube trailer for this adaptation.")
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                            .background(.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(selectedMovie.title)
                                .font(.title2.bold())
                            if let year = selectedMovie.releaseYear {
                                Text(year)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if selectedMovie.trailers.count > 1 {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Choose a video")
                                    .font(.headline)
                                ForEach(selectedMovie.trailers) { video in
                                    Button {
                                        selectedTrailerKey = video.key
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: video.key == activeTrailer?.key
                                                  ? "play.circle.fill" : "play.circle")
                                                .font(.title3)
                                                .foregroundStyle(.tint)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(video.name)
                                                    .font(.subheadline.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                Text(video.type)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if video.official {
                                                Text("Official")
                                                    .font(.caption2.weight(.semibold))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .padding(12)
                                        .background(.background, in: RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Button("Choose a different adaptation") {
                            selectedMovieID = nil
                            self.selectedMovie = nil
                            selectedTrailerKey = nil
                            errorMessage = nil
                            Task { await searchMovies() }
                        }
                        .buttonStyle(.bordered)

                        Button("Remove adaptation", role: .destructive) {
                            library.updateAdaptationMovie(nil, for: title.id)
                            selectedMovieID = nil
                            self.selectedMovie = nil
                            selectedTrailerKey = nil
                            errorMessage = nil
                            Task { await searchMovies() }
                        }
                        .buttonStyle(.bordered)

                        Text("Movie data from TMDB. Video hosted by YouTube.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                }
            } else if isLoading {
                ProgressView("Loading adaptation…")
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn’t Load Adaptation", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Try Again") {
                        guard let selectedMovieID else { return }
                        Task { await loadMovie(id: selectedMovieID) }
                    }
                }
            } else {
                ContentUnavailableView {
                    Label("Adaptation Not Loaded", systemImage: "film")
                } description: {
                    Text("Load the selected adaptation to play its trailer.")
                } actions: {
                    Button("Load Adaptation") {
                        guard let selectedMovieID else { return }
                        Task { await loadMovie(id: selectedMovieID) }
                    }
                }
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private var activeTrailer: TMDBVideo? {
        guard let selectedMovie else { return nil }
        return selectedMovie.trailers.first { $0.key == selectedTrailerKey }
            ?? selectedMovie.trailers.first
    }

    @MainActor
    private func searchMovies() async {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            movies = try await TMDBTrailerProvider(apiKey: apiKey).searchMovies(query: query)
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func select(_ movie: TMDBMovie) {
        library.updateAdaptationMovie(movie.id, for: title.id)
        selectedMovieID = movie.id
        selectedMovie = nil
        selectedTrailerKey = nil
        errorMessage = nil
        Task { await loadMovie(id: movie.id) }
    }

    @MainActor
    private func loadMovie(id: Int) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            selectedMovie = try await TMDBTrailerProvider(apiKey: apiKey).movie(id: id)
            selectedTrailerKey = selectedMovie?.trailers.first?.key
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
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
