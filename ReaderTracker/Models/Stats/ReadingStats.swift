import Foundation

public struct ActivityBucket: Identifiable, Equatable, Sendable {
    public let id: Date
    public let label: String
    public let pagesRead: Int
    public let audioMinutes: Double

    public init(id: Date, label: String, pagesRead: Int, audioMinutes: Double) {
        self.id = id
        self.label = label
        self.pagesRead = pagesRead
        self.audioMinutes = audioMinutes
    }
}

public struct ReadingStats: Equatable, Sendable {
    public let finishedBooksCount: Int
    public let finishedAudiobooksCount: Int
    public let pagesRead: Int
    public let audioMinutes: Int
    public let readingStreakDays: Int
    public let activity: [ActivityBucket]
    public let recentHighlights: [Title]

    public init(finishedBooksCount: Int, finishedAudiobooksCount: Int,
                pagesRead: Int, audioMinutes: Int,
                readingStreakDays: Int, activity: [ActivityBucket], recentHighlights: [Title]) {
        self.finishedBooksCount = finishedBooksCount
        self.finishedAudiobooksCount = finishedAudiobooksCount
        self.pagesRead = pagesRead
        self.audioMinutes = audioMinutes
        self.readingStreakDays = readingStreakDays
        self.activity = activity
        self.recentHighlights = recentHighlights
    }
}
