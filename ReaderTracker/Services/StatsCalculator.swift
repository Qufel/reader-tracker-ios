import Foundation

public struct StatsCalculator {
    public init() {}

    public func calculate(library: Library, period: StatsPeriod, now: Date = .now,
                          calendar: Calendar = .current) -> ReadingStats {
        let intervalStart = startOfInterval(for: period, now: now, calendar: calendar)
        let sessions = library.sessions.filter { $0.date >= intervalStart && $0.date <= now }
        let formatsByTitleID = library.titles.reduce(into: [TitleID: Format]()) { formats, title in
            formats[title.id] = title.format
        }

        var pages = 0
        var audioSeconds = 0
        for session in sessions {
            switch formatsByTitleID[session.titleID] {
            case .some(.print): pages += session.amount
            case .some(.audio): audioSeconds += session.amount
            case nil: break
            }
        }

        let finishedEntries = library.entries.filter { $0.status == .finished }
        let highlights = library.entries
            .filter { $0.status == .finished }
            .compactMap { entry in library.titles.first(where: { $0.id == entry.titleID }) }
            .prefix(3)

        return ReadingStats(
            finishedBooksCount: finishedEntries.filter { formatsByTitleID[$0.titleID] == .print }.count,
            finishedAudiobooksCount: finishedEntries.filter { formatsByTitleID[$0.titleID] == .audio }.count,
            pagesRead: pages,
            audioMinutes: audioSeconds / 60,
            readingStreakDays: readingStreak(in: library.sessions, calendar: calendar, now: now),
            activity: groupedActivity(sessions: sessions, formatsByTitleID: formatsByTitleID,
                                      period: period, now: now, calendar: calendar),
            recentHighlights: Array(highlights))
    }

    public func startOfInterval(for period: StatsPeriod, now: Date, calendar: Calendar) -> Date {
        switch period {
        case .week:
            return calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
        case .month:
            return calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        case .year:
            return calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
        }
    }

    private func groupedActivity(sessions: [Session], formatsByTitleID: [TitleID: Format],
                                 period: StatsPeriod, now: Date,
                                 calendar: Calendar) -> [ActivityBucket] {
        let start = startOfInterval(for: period, now: now, calendar: calendar)
        let formatter = DateFormatter()
        formatter.calendar = calendar

        switch period {
        case .week:
            formatter.dateFormat = "EEE"
            return (0..<7).compactMap { offset in
                guard let date = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
                let day = calendar.startOfDay(for: date)
                guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
                return activityBucket(id: day, label: formatter.string(from: day), sessions: sessions,
                                      formatsByTitleID: formatsByTitleID, start: day, end: nextDay)
            }

        case .month:
            formatter.dateFormat = "MMM d"
            guard let monthEnd = calendar.date(byAdding: .month, value: 1, to: start) else { return [] }
            var cursor = start
            var buckets: [ActivityBucket] = []
            while cursor < monthEnd {
                let bucketEnd = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor) ?? monthEnd
                let end = min(bucketEnd, monthEnd)
                buckets.append(activityBucket(id: cursor, label: formatter.string(from: cursor),
                                              sessions: sessions, formatsByTitleID: formatsByTitleID,
                                              start: cursor, end: end))
                cursor = end
            }
            return buckets

        case .year:
            formatter.dateFormat = "MMM"
            return (0..<12).compactMap { offset in
                guard let date = calendar.date(byAdding: .month, value: offset, to: start) else { return nil }
                let key = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
                let next = calendar.date(byAdding: .month, value: 1, to: key) ?? date
                return activityBucket(id: key, label: formatter.string(from: key), sessions: sessions,
                                      formatsByTitleID: formatsByTitleID, start: key, end: next)
            }
        }
    }

    private func activityBucket(id: Date, label: String, sessions: [Session],
                                formatsByTitleID: [TitleID: Format],
                                start: Date, end: Date) -> ActivityBucket {
        let totals = sessions.reduce(into: (pages: 0, audioSeconds: 0)) { totals, session in
            guard session.date >= start && session.date < end else { return }
            switch formatsByTitleID[session.titleID] {
            case .some(.print): totals.pages += session.amount
            case .some(.audio): totals.audioSeconds += session.amount
            case nil: break
            }
        }
        return ActivityBucket(id: id, label: label, pagesRead: totals.pages,
                              audioMinutes: Double(totals.audioSeconds) / 60)
    }

    private func readingStreak(in sessions: [Session], calendar: Calendar, now: Date) -> Int {
        let activeDays = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        guard !activeDays.isEmpty else { return 0 }
        var cursor = calendar.startOfDay(for: now)
        if !activeDays.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while activeDays.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }
}
