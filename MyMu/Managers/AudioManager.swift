import AVFoundation
import MediaPlayer
import Combine

@MainActor
class AudioManager: NSObject, ObservableObject {
    static let shared = AudioManager()

    @Published var currentTrack: Track?
    @Published var isPlaying = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var volume: Float = 1.0
    @Published var repeatMode: RepeatMode = .none
    @Published var isShuffled = false
    @Published var queue: [Track] = []
    @Published var currentQueueIndex: Int = 0

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var cancellables = Set<AnyCancellable>()
    private var currentScopedURL: URL?  // security-scoped URL currently open

    enum RepeatMode { case none, one, all }

    override init() {
        super.init()
        setupAudioSession()
        setupRemoteCommandCenter()
    }

    private func setupAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("AudioSession error: \(error)")
        }
    }

    func play(track: Track) {
        saveCurrentPosition()

        // Close previous security scope
        currentScopedURL?.stopAccessingSecurityScopedResource()
        currentScopedURL = nil

        // Resolve bookmark → URL (스트리밍)
        let playURL: URL
        if let bm = track.bookmarkData {
            var stale = false
            if let resolved = try? URL(resolvingBookmarkData: bm, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale) {
                _ = resolved.startAccessingSecurityScopedResource()
                currentScopedURL = resolved
                playURL = resolved
            } else {
                playURL = track.fileURL
            }
        } else {
            playURL = track.fileURL
        }

        currentTrack = track
        let playerItem = AVPlayerItem(url: playURL)

        if player == nil {
            player = AVPlayer(playerItem: playerItem)
        } else {
            player?.replaceCurrentItem(with: playerItem)
        }

        if track.lastPlayPosition > 0 {
            player?.seek(to: CMTime(seconds: track.lastPlayPosition, preferredTimescale: 1000))
        }

        player?.play()
        isPlaying = true
        setupTimeObserver()
        setupNowPlayingInfo()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: playerItem
        )
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            player.pause()
        } else {
            player.play()
        }
        isPlaying.toggle()
        updateNowPlayingPlaybackState()
    }

    func seek(to time: TimeInterval) {
        player?.seek(to: CMTime(seconds: time, preferredTimescale: 1000))
        currentTime = time
    }

    func playNext() {
        guard !queue.isEmpty else { return }
        var nextIndex = currentQueueIndex + 1
        if nextIndex >= queue.count {
            if repeatMode == .all { nextIndex = 0 } else { return }
        }
        currentQueueIndex = nextIndex
        play(track: queue[nextIndex])
    }

    func playPrevious() {
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard !queue.isEmpty else { return }
        let prevIndex = max(0, currentQueueIndex - 1)
        currentQueueIndex = prevIndex
        play(track: queue[prevIndex])
    }

    func setQueue(_ tracks: [Track], startIndex: Int = 0) {
        queue = tracks
        currentQueueIndex = startIndex
        if !tracks.isEmpty {
            play(track: tracks[startIndex])
        }
    }

    private func setupTimeObserver() {
        timeObserver.map { player?.removeTimeObserver($0) }
        timeObserver = player?.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 1000),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                self?.currentTime = time.seconds
                if let duration = self?.player?.currentItem?.duration.seconds, duration.isFinite {
                    self?.duration = duration
                }
            }
        }
    }

    @objc private func playerDidFinishPlaying() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            player?.play()
        case .all, .none:
            playNext()
        }
    }

    private func saveCurrentPosition() {
        guard var track = currentTrack else { return }
        track.lastPlayPosition = currentTime
        // Persist via LibraryManager
        LibraryManager.shared.updateTrackPosition(track)
    }

    private func setupNowPlayingInfo() {
        guard let track = currentTrack else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let artworkData = track.artworkData, let image = UIImage(data: artworkData) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func updateNowPlayingPlaybackState() {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemoteCommandCenter() {
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.addTarget { [weak self] _ in
            self?.togglePlayPause(); return .success
        }
        cc.pauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause(); return .success
        }
        cc.nextTrackCommand.addTarget { [weak self] _ in
            self?.playNext(); return .success
        }
        cc.previousTrackCommand.addTarget { [weak self] _ in
            self?.playPrevious(); return .success
        }
        cc.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let e = event as? MPChangePlaybackPositionCommandEvent {
                self?.seek(to: e.positionTime)
            }
            return .success
        }
    }
}
