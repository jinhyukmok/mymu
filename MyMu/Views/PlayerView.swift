import SwiftUI
import AVFoundation

struct PlayerView: View {
    @EnvironmentObject var audioManager: AudioManager
    @State private var showLyrics = false
    @State private var showVisual = true   // visual on by default
    @Environment(\.dismiss) var dismiss

    var body: some View {
        ZStack {
            // Background: EDM visual or solid dark
            if showVisual {
                VisualView()
                    .ignoresSafeArea()
            } else {
                Color.bgPrimary.ignoresSafeArea()
            }

            VStack(spacing: 0) {
                // Handle
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color.white.opacity(0.3))
                    .frame(width: 36, height: 5)
                    .padding(.top, 8)

                // Header
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        Text("Now Playing")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.7))
                        if let source = audioManager.currentTrack?.source {
                            Text(source.displayName)
                                .font(.system(size: 11))
                                .foregroundColor(.accentOrange)
                        }
                    }
                    Spacer()
                    Button {
                        showVisual.toggle()
                    } label: {
                        Image(systemName: showVisual ? "waveform.circle.fill" : "waveform.circle")
                            .font(.system(size: 22))
                            .foregroundColor(showVisual ? .accentOrange : .white.opacity(0.7))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)

                if showLyrics {
                    LyricsView()
                        .padding(.top, 20)
                } else {
                    mainPlayerContent
                }
            }
        }
    }

    // MARK: - Main player content

    var mainPlayerContent: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            ArtworkView(data: audioManager.currentTrack?.artworkData, size: 230)
                .cornerRadius(16)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                .padding(.horizontal, 36)

            Spacer(minLength: 32)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(audioManager.currentTrack?.title ?? "Not Playing")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(audioManager.currentTrack?.artist ?? "")
                        .font(.system(size: 17))
                        .foregroundColor(.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    showLyrics.toggle()
                } label: {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 22))
                        .foregroundColor(showLyrics ? .accentOrange : .textSecondary)
                }
            }
            .padding(.horizontal, 24)

            SeekBar()
                .padding(.horizontal, 24)
                .padding(.top, 20)

            PlaybackControls()
                .padding(.horizontal, 24)
                .padding(.top, 24)

            VolumeSlider()
                .padding(.horizontal, 36)
                .padding(.top, 24)

            Spacer(minLength: 32)
        }
    }
}

struct MiniPlayerView: View {
    @EnvironmentObject var audioManager: AudioManager
    @Binding var showPlayer: Bool

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(data: audioManager.currentTrack?.artworkData, size: 40)
                .cornerRadius(6)

            VStack(alignment: .leading, spacing: 2) {
                Text(audioManager.currentTrack?.title ?? "")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(audioManager.currentTrack?.artist ?? "")
                    .font(.system(size: 12))
                    .foregroundColor(.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            Button { audioManager.togglePlayPause() } label: {
                Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.white)
            }

            Button { audioManager.playNext() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.accentOrange)
                .frame(height: 2)
                .frame(width: UIScreen.main.bounds.width * CGFloat(audioManager.currentTime / max(audioManager.duration, 1)))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .cornerRadius(12)
        .padding(.horizontal, 8)
        .onTapGesture { showPlayer = true }
    }
}

struct SeekBar: View {
    @EnvironmentObject var audioManager: AudioManager
    @State private var isDragging = false
    @State private var dragValue: Double = 0

    var progress: Double {
        let dur = audioManager.duration
        guard dur > 0 else { return 0 }
        return (isDragging ? dragValue : audioManager.currentTime) / dur
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.2))
                        .frame(height: 4)
                    Capsule()
                        .fill(Color.white)
                        .frame(width: geo.size.width * CGFloat(progress), height: 4)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    isDragging = true
                    dragValue = Double(value.location.x / geo.size.width) * audioManager.duration
                    dragValue = max(0, min(dragValue, audioManager.duration))
                }.onEnded { _ in
                    audioManager.seek(to: dragValue)
                    isDragging = false
                })
            }
            .frame(height: 16)

            HStack {
                Text((isDragging ? dragValue : audioManager.currentTime).formatted)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Text(audioManager.duration.formatted)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.6))
            }
        }
    }
}

struct PlaybackControls: View {
    @EnvironmentObject var audioManager: AudioManager

    var body: some View {
        HStack(spacing: 0) {
            Button {
                audioManager.isShuffled.toggle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 20))
                    .foregroundColor(audioManager.isShuffled ? .accentOrange : .white.opacity(0.6))
            }

            Spacer()

            Button { audioManager.playPrevious() } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
            }

            Spacer()

            Button { audioManager.togglePlayPause() } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 72, height: 72)
                    Image(systemName: audioManager.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28))
                        .foregroundColor(.black)
                }
            }

            Spacer()

            Button { audioManager.playNext() } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
            }

            Spacer()

            Button {
                switch audioManager.repeatMode {
                case .none: audioManager.repeatMode = .all
                case .all: audioManager.repeatMode = .one
                case .one: audioManager.repeatMode = .none
                }
            } label: {
                Image(systemName: repeatIcon)
                    .font(.system(size: 20))
                    .foregroundColor(audioManager.repeatMode == .none ? .white.opacity(0.6) : .accentOrange)
            }
        }
    }

    var repeatIcon: String {
        switch audioManager.repeatMode {
        case .none: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

struct VolumeSlider: View {
    @EnvironmentObject var audioManager: AudioManager

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
            Slider(value: $audioManager.volume, in: 0...1)
                .tint(.white)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.5))
        }
    }
}

enum AVAudioSessionVolumeHelper {
    static func setVolume(_ value: Float) {}
}
