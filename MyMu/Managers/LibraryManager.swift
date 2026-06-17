import Foundation
import AVFoundation
import MediaPlayer

@MainActor
class LibraryManager: ObservableObject {
    static let shared = LibraryManager()

    @Published var tracks: [Track] = []
    @Published var albums: [Album] = []
    @Published var artists: [String: [Track]] = [:]
    @Published var playlists: [Playlist] = []
    @Published var isScanning = false

    private let tracksKey = "saved_tracks"
    private let playlistsKey = "saved_playlists"

    init() {
        loadFromDisk()
    }

    // MARK: - iPhone 음악 앱 스캔 (스트리밍, 복사 없음)
    func scanLocalLibrary() async {
        let status = MPMediaLibrary.authorizationStatus()
        if status == .notDetermined {
            let granted = await withCheckedContinuation { cont in
                MPMediaLibrary.requestAuthorization { s in cont.resume(returning: s) }
            }
            if granted != .authorized { return }
        }
        guard MPMediaLibrary.authorizationStatus() == .authorized else { return }

        isScanning = true
        defer { isScanning = false }

        let query = MPMediaQuery.songs()
        guard let items = query.items else { return }

        var newTracks: [Track] = []
        for item in items {
            guard let url = item.assetURL else { continue }
            let title = item.title ?? "Unknown"
            let artist = item.artist ?? "Unknown Artist"
            let album = item.albumTitle ?? "Unknown Album"
            let duration = item.playbackDuration
            var artworkData: Data? = nil
            if let artwork = item.artwork {
                artworkData = artwork.image(at: CGSize(width: 300, height: 300))?.jpegData(compressionQuality: 0.8)
            }
            // MPMediaLibrary URLs are always accessible — no bookmark needed
            let track = Track(
                title: title, artist: artist, album: album,
                duration: duration, fileURL: url, source: .local,
                artworkData: artworkData, isDownloaded: true
            )
            newTracks.append(track)
        }

        tracks = mergeWithExisting(newTracks)
        rebuildIndexes()
        saveToDisk()
    }

    // MARK: - 파일 선택 추가 (스트리밍, 복사 없음)
    func addFiles(urls: [URL]) async {
        isScanning = true
        defer { isScanning = false }

        var newTracks: [Track] = []
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()

            // 북마크 생성 (앱 재시작 후에도 접근 유지)
            let bookmark = try? url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )

            if let track = await extractMetadata(from: url, source: .local) {
                var t = track
                t.bookmarkData = bookmark
                t.isDownloaded = false
                newTracks.append(t)
            }

            if accessing { url.stopAccessingSecurityScopedResource() }
        }

        tracks = mergeWithExisting(newTracks)
        rebuildIndexes()
        saveToDisk()
    }

    // MARK: - 폴더 전체 스캔 (스트리밍, 복사 없음)
    func addFolder(url: URL) async {
        isScanning = true
        defer { isScanning = false }

        let accessed = url.startAccessingSecurityScopedResource()

        let audioExts: Set<String> = ["mp3", "flac", "m4a", "aac", "wav", "aiff"]
        var audioURLs: [URL] = []

        if let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                if audioExts.contains(fileURL.pathExtension.lowercased()) {
                    audioURLs.append(fileURL)
                }
            }
        }

        var newTracks: [Track] = []
        for fileURL in audioURLs {
            // 각 파일에 대해 북마크 생성
            let bookmark = try? fileURL.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            if let track = await extractMetadata(from: fileURL, source: .local) {
                var t = track
                t.bookmarkData = bookmark
                t.isDownloaded = false
                newTracks.append(t)
            }
        }

        if accessed { url.stopAccessingSecurityScopedResource() }

        tracks = mergeWithExisting(newTracks)
        rebuildIndexes()
        saveToDisk()
    }

    // MARK: - 오프라인 다운로드
    func downloadTrack(_ track: Track) async {
        guard !track.isDownloaded else { return }

        let playURL = resolvedURL(for: track)
        guard let sourceURL = playURL else { return }

        let dest = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(track.id.uuidString + "_" + sourceURL.lastPathComponent)

        var accessing = false
        if let bm = track.bookmarkData {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bm, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale) {
                accessing = resolved.startAccessingSecurityScopedResource()
                do {
                    try FileManager.default.copyItem(at: resolved, to: dest)
                } catch {}
                if accessing { resolved.stopAccessingSecurityScopedResource() }
            }
        } else {
            do { try FileManager.default.copyItem(at: sourceURL, to: dest) } catch {}
        }

        if FileManager.default.fileExists(atPath: dest.path),
           let idx = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[idx].fileURL = dest
            tracks[idx].isDownloaded = true
            tracks[idx].bookmarkData = nil
            rebuildIndexes()
            saveToDisk()
        }
    }

    // MARK: - URL 해석 (북마크 → URL)
    func resolvedURL(for track: Track) -> URL? {
        guard let bookmarkData = track.bookmarkData else { return track.fileURL }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: .withoutUI,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return track.fileURL }
        return url
    }

    // MARK: - WebDAV 트랙 추가
    func addWebDAVTracks(_ items: [WebDAVItem], server: WebDAVServer) async {
        isScanning = true
        defer { isScanning = false }

        var newTracks: [Track] = []
        for item in items where !item.isDirectory {
            let ext = item.url.pathExtension.lowercased()
            guard ["mp3", "flac"].contains(ext) else { continue }
            guard let streamURL = WebDAVManager.shared.audioFileURL(server: server, path: item.url.path) else { continue }

            let title = item.name.replacingOccurrences(of: ".\(ext)", with: "")
            let source: MusicSource = server.name.lowercased().contains("synology") ? .webdavSynology : .webdavWindows
            let track = Track(title: title, fileURL: streamURL, source: source, isDownloaded: false)
            newTracks.append(track)
        }

        tracks = mergeWithExisting(newTracks)
        rebuildIndexes()
        saveToDisk()
    }

    func updateTrackPosition(_ track: Track) {
        if let idx = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[idx].lastPlayPosition = track.lastPlayPosition
            saveToDisk()
        }
    }

    func createPlaylist(name: String, tracks: [Track] = []) {
        let playlist = Playlist(name: name, trackIDs: tracks.map(\.id))
        playlists.append(playlist)
        saveToDisk()
    }

    func addTrack(_ track: Track, toPlaylist playlistID: UUID) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        if !playlists[idx].trackIDs.contains(track.id) {
            playlists[idx].trackIDs.append(track.id)
            saveToDisk()
        }
    }

    func tracks(for playlist: Playlist) -> [Track] {
        playlist.trackIDs.compactMap { id in tracks.first(where: { $0.id == id }) }
    }

    func removeTrack(_ track: Track) {
        // 로컬 다운로드 파일이면 삭제
        if track.isDownloaded {
            try? FileManager.default.removeItem(at: track.fileURL)
        }
        tracks.removeAll { $0.id == track.id }
        rebuildIndexes()
        saveToDisk()
    }

    private func extractMetadata(from url: URL, source: MusicSource) async -> Track? {
        let asset = AVURLAsset(url: url)
        let title: String
        let artist: String
        let album: String
        var duration: TimeInterval = 0
        var artworkData: Data? = nil

        do {
            let metadata = try await asset.load(.commonMetadata)
            title = (try? await AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierTitle).first?.load(.stringValue)) ?? url.deletingPathExtension().lastPathComponent
            artist = (try? await AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtist).first?.load(.stringValue)) ?? "Unknown Artist"
            album = (try? await AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierAlbumName).first?.load(.stringValue)) ?? "Unknown Album"
            artworkData = try? await AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtwork).first?.load(.dataValue)
            let cmDuration = try await asset.load(.duration)
            duration = cmDuration.seconds
        } catch {
            return nil
        }

        return Track(title: title, artist: artist, album: album, duration: duration, fileURL: url, source: source, artworkData: artworkData)
    }

    private func mergeWithExisting(_ newTracks: [Track]) -> [Track] {
        var result = tracks
        for newTrack in newTracks {
            if !result.contains(where: { $0.fileURL == newTrack.fileURL }) {
                result.append(newTrack)
            }
        }
        return result
    }

    private func rebuildIndexes() {
        var albumMap: [String: Album] = [:]
        var artistMap: [String: [Track]] = [:]

        for track in tracks {
            let key = "\(track.album)-\(track.artist)"
            if albumMap[key] == nil {
                albumMap[key] = Album(title: track.album, artist: track.artist, artworkData: track.artworkData)
            }
            albumMap[key]?.tracks.append(track)
            artistMap[track.artist, default: []].append(track)
        }

        albums = albumMap.values.sorted { $0.title < $1.title }
        artists = artistMap
    }

    private func saveToDisk() {
        if let data = try? JSONEncoder().encode(tracks) {
            UserDefaults.standard.set(data, forKey: tracksKey)
        }
        if let data = try? JSONEncoder().encode(playlists) {
            UserDefaults.standard.set(data, forKey: playlistsKey)
        }
    }

    private func loadFromDisk() {
        if let data = UserDefaults.standard.data(forKey: tracksKey),
           let saved = try? JSONDecoder().decode([Track].self, from: data) {
            tracks = saved
            rebuildIndexes()
        }
        if let data = UserDefaults.standard.data(forKey: playlistsKey),
           let saved = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = saved
        }
    }
}
