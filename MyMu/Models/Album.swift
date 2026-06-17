import Foundation

struct Album: Identifiable, Hashable {
    let id: UUID
    var title: String
    var artist: String
    var tracks: [Track]
    var artworkData: Data?

    var trackCount: Int { tracks.count }
    var totalDuration: TimeInterval { tracks.reduce(0) { $0 + $1.duration } }

    init(id: UUID = UUID(), title: String, artist: String, tracks: [Track] = [], artworkData: Data? = nil) {
        self.id = id
        self.title = title
        self.artist = artist
        self.tracks = tracks
        self.artworkData = artworkData
    }
}
