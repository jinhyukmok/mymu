import SwiftUI

struct LyricsView: View {
    @EnvironmentObject var audioManager: AudioManager
    @StateObject private var lyricsManager = LyricsManager.shared
    @State private var scrollProxy: ScrollViewProxy?

    var body: some View {
        Group {
            if lyricsManager.isLoading {
                ProgressView()
                    .tint(.accentOrange)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !lyricsManager.hasLyrics {
                noLyricsView
            } else {
                syncedLyricsView
            }
        }
        .onChange(of: audioManager.currentTrack) { _, track in
            guard let track else { return }
            Task { await lyricsManager.fetchLyrics(track: track) }
        }
        .onChange(of: audioManager.currentTime) { _, time in
            lyricsManager.updateCurrentLine(for: time)
            withAnimation {
                scrollProxy?.scrollTo(lyricsManager.currentLineIndex, anchor: .center)
            }
        }
        .onAppear {
            if let track = audioManager.currentTrack {
                Task { await lyricsManager.fetchLyrics(track: track) }
            }
        }
    }

    var syncedLyricsView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 20) {
                    ForEach(Array(lyricsManager.lyrics.enumerated()), id: \.offset) { index, line in
                        Text(line.text)
                            .font(.system(size: index == lyricsManager.currentLineIndex ? 28 : 20,
                                          weight: index == lyricsManager.currentLineIndex ? .bold : .medium))
                            .foregroundColor(index == lyricsManager.currentLineIndex ? .white : .white.opacity(0.3))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                            .scaleEffect(index == lyricsManager.currentLineIndex ? 1.0 : 0.92)
                            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: lyricsManager.currentLineIndex)
                            .id(index)
                            .onTapGesture {
                                audioManager.seek(to: lyricsManager.lyrics[index].time)
                            }
                    }
                }
                .padding(.vertical, 40)
            }
            .onAppear { scrollProxy = proxy }
        }
    }

    var noLyricsView: some View {
        VStack(spacing: 12) {
            Image(systemName: "quote.bubble")
                .font(.system(size: 48))
                .foregroundColor(.textSecondary)
            Text("No Lyrics Found")
                .font(.title3.bold())
                .foregroundColor(.white)
            Text("파일에 가사가 없고 온라인에서도 찾지 못했습니다.")
                .font(.body)
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
