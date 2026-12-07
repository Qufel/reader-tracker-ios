import SwiftUI
import Charts

struct StatsView: View {
    let vm: LibraryViewModel
    @State private var statsVM: StatsViewModel

    init(vm: LibraryViewModel) {
        self.vm = vm
        _statsVM = State(initialValue: StatsViewModel(library: vm))
    }

    private var stats: ReadingStats { statsVM.stats }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Period", selection: $statsVM.period) {
                        Text("Week").tag(StatsPeriod.week)
                        Text("Month").tag(StatsPeriod.month)
                        Text("Year").tag(StatsPeriod.year)
                    }
                    .pickerStyle(.segmented)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        MockStatCard(title: "Books Finished", value: "\(stats.finishedBooksCount)", icon: "checkmark.circle.fill", tint: AppColors.primary)
                        MockStatCard(title: "Pages Read", value: "\(stats.pagesRead)", icon: "book.pages.fill", tint: AppColors.primary)
                        MockStatCard(title: "Audiobooks Finished", value: "\(stats.finishedAudiobooksCount)", icon: "checkmark.circle.fill", tint: AppColors.secondary)
                        MockStatCard(title: "Minutes Listened", value: "\(stats.audioMinutes)", icon: "headphones", tint: AppColors.secondary)
                        MockStatCard(title: "Activity Streak", value: "\(stats.readingStreakDays) days", icon: "flame.fill", tint: AppColors.primary)
                    }

                    SectionHeader(title: "Reading Activity")
                    Chart {
                        ForEach(stats.activity) { bucket in
                            BarMark(
                                x: .value("Period", bucket.label),
                                y: .value("Pages read", bucket.pagesRead)
                            )
                            .foregroundStyle(by: .value("Activity", "Pages read"))
                            .position(by: .value("Activity", "Pages read"))

                            BarMark(
                                x: .value("Period", bucket.label),
                                y: .value("Minutes listened", bucket.audioMinutes)
                            )
                            .foregroundStyle(by: .value("Activity", "Minutes listened"))
                            .position(by: .value("Activity", "Minutes listened"))
                        }
                    }
                    .chartForegroundStyleScale([
                        "Pages read": AppColors.primary,
                        "Minutes listened": AppColors.secondary
                    ])
                    .chartLegend(position: .bottom, alignment: .leading)
                    .frame(height: 220)
                    .padding()
                    .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                    SectionHeader(title: "Recent Highlights")
                    ForEach(stats.recentHighlights) { title in
                        HStack {
                            Image(systemName: "trophy.fill").foregroundStyle(AppColors.secondary)
                            Text("Finished \(title.name)").font(.subheadline)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                }
                .padding()
            }
            .navigationTitle("Stats")
        }
    }
}

#Preview {
    StatsView(vm: .preview)
}
