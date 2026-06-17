import Foundation
import AVFoundation

struct LyricLine: Identifiable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

@MainActor
class LyricsManager: ObservableObject {
    static let shared = LyricsManager()

    @Published var lyrics: [LyricLine] = []
    @Published var currentLineIndex: Int = 0
    @Published var isLoading = false
    @Published var hasLyrics = false

    private var cachedLyrics: [String: [LyricLine]] = [:]
    private let baseURL = "https://lrclib.net/api"

    func fetchLyrics(track: Track) async {
        let cacheKey = "\(track.artist)-\(track.title)"
        if let cached = cachedLyrics[cacheKey] {
            lyrics = cached
            hasLyrics = !cached.isEmpty
            return
        }

        isLoading = true
        defer { isLoading = false }

        // 1순위: 파일 내 임베디드 가사
        if let embedded = await extractEmbeddedLyrics(from: track) {
            cachedLyrics[cacheKey] = embedded
            lyrics = embedded
            hasLyrics = true
            return
        }

        // 2순위: LRCLIB 온라인 가사
        do {
            let result = try await fetchFromLRCLIB(artist: track.artist, title: track.title, album: track.album)
            cachedLyrics[cacheKey] = result
            lyrics = result
            hasLyrics = !result.isEmpty
        } catch {
            lyrics = []
            hasLyrics = false
        }
    }

    // MARK: - 임베디드 가사 추출 (ID3 / iTunes 태그)
    private func extractEmbeddedLyrics(from track: Track) async -> [LyricLine]? {
        let url: URL
        if let bm = track.bookmarkData {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bm, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale) {
                url = resolved
            } else {
                url = track.fileURL
            }
        } else {
            url = track.fileURL
        }

        let asset = AVURLAsset(url: url)

        do {
            let metadata = try await asset.load(.metadata)

            // ID3 싱크 가사 (LRC 타임스탬프 포함)
            let syncedItems = AVMetadataItem.metadataItems(
                from: metadata,
                filteredByIdentifier: AVMetadataIdentifier(rawValue: "id3/SYLT")
            )
            // ID3 비동기 가사 (USLT)
            let unsyncItems = AVMetadataItem.metadataItems(
                from: metadata,
                filteredByIdentifier: .id3MetadataUnsynchronizedLyric
            )
            // iTunes 가사
            let itunesItems = AVMetadataItem.metadataItems(
                from: metadata,
                filteredByIdentifier: .iTunesMetadataLyrics
            )

            // USLT 우선 (대부분의 MP3)
            if let item = unsyncItems.first,
               let text = try? await item.load(.stringValue), !text.isEmpty {
                // LRC 형식이면 파싱, 아니면 plain
                let parsed = parseLRC(text)
                if !parsed.isEmpty { return parsed }
                return plainToLines(text)
            }

            // iTunes lyrics
            if let item = itunesItems.first,
               let text = try? await item.load(.stringValue), !text.isEmpty {
                let parsed = parseLRC(text)
                if !parsed.isEmpty { return parsed }
                return plainToLines(text)
            }

            // 공통 메타데이터에도 없으면 nil
            _ = syncedItems  // SYLT는 binary — skip for now
            return nil
        } catch {
            return nil
        }
    }

    func updateCurrentLine(for time: TimeInterval) {
        guard !lyrics.isEmpty else { return }
        let idx = lyrics.lastIndex(where: { $0.time <= time }) ?? 0
        if idx != currentLineIndex { currentLineIndex = idx }
    }

    private func fetchFromLRCLIB(artist: String, title: String, album: String) async throws -> [LyricLine] {
        var components = URLComponents(string: "\(baseURL)/get")!
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "album_name", value: album)
        ]

        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            // Try without album
            return try await fetchFromLRCLIBNoAlbum(artist: artist, title: title)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        // Prefer synced lyrics (LRC)
        if let syncedLyrics = json?["syncedLyrics"] as? String, !syncedLyrics.isEmpty {
            let parsed = parseLRC(syncedLyrics)
            if !parsed.isEmpty { return parsed }
        }

        // Fall back to plain lyrics with fake timing
        if let plainLyrics = json?["plainLyrics"] as? String, !plainLyrics.isEmpty {
            return plainToLines(plainLyrics)
        }

        throw LyricsError.lyricsNotFound
    }

    private func fetchFromLRCLIBNoAlbum(artist: String, title: String) async throws -> [LyricLine] {
        var components = URLComponents(string: "\(baseURL)/get")!
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: title)
        ]

        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw LyricsError.lyricsNotFound
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        if let syncedLyrics = json?["syncedLyrics"] as? String, !syncedLyrics.isEmpty {
            let parsed = parseLRC(syncedLyrics)
            if !parsed.isEmpty { return parsed }
        }
        if let plainLyrics = json?["plainLyrics"] as? String, !plainLyrics.isEmpty {
            return plainToLines(plainLyrics)
        }
        throw LyricsError.lyricsNotFound
    }

    private func parseLRC(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let pattern = #/\[(\d+):(\d+[.,]\d+)\]\s*(.*)/#
        for line in lrc.components(separatedBy: "\n") {
            guard let match = line.firstMatch(of: pattern) else { continue }
            let minutes = Double(match.1) ?? 0
            let secStr = String(match.2).replacingOccurrences(of: ",", with: ".")
            let seconds = Double(secStr) ?? 0
            let time = minutes * 60 + seconds
            let text = String(match.3).trimmingCharacters(in: .whitespaces)
            if !text.isEmpty { result.append(LyricLine(time: time, text: text)) }
        }
        return result.sorted { $0.time < $1.time }
    }

    private func plainToLines(_ plain: String) -> [LyricLine] {
        plain.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("[") }
            .enumerated()
            .map { LyricLine(time: Double($0.offset) * 4, text: $0.element) }
    }
}

enum LyricsError: Error {
    case trackNotFound
    case lyricsNotFound
}
