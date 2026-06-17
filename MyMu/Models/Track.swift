import Foundation

struct Track: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval
    var fileURL: URL
    var source: MusicSource
    var artworkData: Data?
    var lastPlayPosition: TimeInterval
    var bookmarkData: Data?      // security-scoped bookmark for Files app / NAS
    var isDownloaded: Bool       // true = copied to Documents (offline)

    init(
        id: UUID = UUID(),
        title: String,
        artist: String = "Unknown Artist",
        album: String = "Unknown Album",
        duration: TimeInterval = 0,
        fileURL: URL,
        source: MusicSource = .local,
        artworkData: Data? = nil,
        lastPlayPosition: TimeInterval = 0,
        bookmarkData: Data? = nil,
        isDownloaded: Bool = false
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.fileURL = fileURL
        self.source = source
        self.artworkData = artworkData
        self.lastPlayPosition = lastPlayPosition
        self.bookmarkData = bookmarkData
        self.isDownloaded = isDownloaded
    }
}

enum MusicSource: String, Codable, CaseIterable {
    case local = "local"
    case smbSynology = "smb_synology"
    case smbWindows = "smb_windows"
    case webdavSynology = "webdav_synology"
    case webdavWindows = "webdav_windows"

    var displayName: String {
        switch self {
        case .local: return "iPhone"
        case .smbSynology: return "Synology (SMB)"
        case .smbWindows: return "Windows (SMB)"
        case .webdavSynology: return "Synology (WebDAV)"
        case .webdavWindows: return "Windows (WebDAV)"
        }
    }
}
