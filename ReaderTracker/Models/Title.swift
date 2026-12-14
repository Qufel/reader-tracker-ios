import Foundation

public struct Title: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: TitleID
    public var name: String
    public var author: String
    public var year: Int?
    public var format: Format
    public var total: Int            // pages, or seconds if audio
    public var summary: String?
    public var rating: Double?       // 0...5
    public var cover: Cover
    public var internetArchiveIdentifiers: [String]?
    public var isbn: [String]?
    public var audioPreviewURL: URL?
    public var libriVoxCatalogID: String?
    public var audioLanguage: String?
    public var audioSectionCount: Int?
    public var audioCatalogURL: URL?
    public var audioRSSURL: URL?
    public var audioArchiveZipURL: URL?
    public var isCustom: Bool { id.source == .custom }  // derived. Not stored.

    public init(id: TitleID, name: String, author: String, year: Int? = nil,
                format: Format, total: Int, summary: String? = nil,
                rating: Double? = nil, cover: Cover,
                internetArchiveIdentifiers: [String]? = nil,
                isbn: [String]? = nil, audioPreviewURL: URL? = nil,
                libriVoxCatalogID: String? = nil, audioLanguage: String? = nil,
                audioSectionCount: Int? = nil, audioCatalogURL: URL? = nil,
                audioRSSURL: URL? = nil, audioArchiveZipURL: URL? = nil) {
        self.id = id; self.name = name; self.author = author
        self.year = year; self.format = format; self.total = total
        self.summary = summary; self.rating = rating; self.cover = cover
        self.internetArchiveIdentifiers = internetArchiveIdentifiers
        self.isbn = isbn
        self.audioPreviewURL = audioPreviewURL
        self.libriVoxCatalogID = libriVoxCatalogID
        self.audioLanguage = audioLanguage
        self.audioSectionCount = audioSectionCount
        self.audioCatalogURL = audioCatalogURL
        self.audioRSSURL = audioRSSURL
        self.audioArchiveZipURL = audioArchiveZipURL
    }

    public var isPlayableAudiobook: Bool {
        format == .audio && (
            (id.source == .libriVox && (
                internetArchiveIdentifiers?.isEmpty == false
                    || (!id.value.isEmpty && !id.value.hasPrefix("catalog:"))
                    || audioPreviewURL != nil
            ))
                || (id.source == .iTunes && audioPreviewURL != nil)
        )
    }
}
