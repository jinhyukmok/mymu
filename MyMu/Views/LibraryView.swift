import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject var audioManager: AudioManager
    @EnvironmentObject var libraryManager: LibraryManager
    @State private var selectedSegment = 0
    @State private var searchText = ""
    @State private var showFilePicker = false
    @State private var showFolderPicker = false
    @State private var showScanAlert = false
    @State private var scanAlertMsg = ""

    private let segments = ["Songs", "Albums", "Artists"]
    private let audioTypes: [UTType] = [
        UTType(filenameExtension: "mp3") ?? .audio,
        UTType(filenameExtension: "flac") ?? .audio,
        UTType(filenameExtension: "m4a") ?? .audio,
        UTType(filenameExtension: "aac") ?? .audio,
        .audio
    ]

    var filteredTracks: [Track] {
        if searchText.isEmpty { return libraryManager.tracks }
        return libraryManager.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(searchText) ||
            $0.artist.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $selectedSegment) {
                    ForEach(0..<segments.count, id: \.self) { i in
                        Text(segments[i]).tag(i)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                Group {
                    switch selectedSegment {
                    case 0: SongsListView(tracks: filteredTracks)
                    case 1: AlbumsGridView()
                    case 2: ArtistsListView()
                    default: EmptyView()
                    }
                }
            }
            .navigationTitle("Library")
            .searchable(text: $searchText, prompt: "Songs, artists, albums")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            Task {
                                await libraryManager.scanLocalLibrary()
                                if libraryManager.tracks.isEmpty {
                                    scanAlertMsg = "음악 앱에 음악이 없거나 접근 권한이 필요합니다.\n설정 > 개인 정보 보호 > 미디어 및 Apple Music에서 MyMu를 허용해 주세요."
                                    showScanAlert = true
                                }
                            }
                        } label: {
                            Label("Scan iPhone Music", systemImage: "iphone")
                        }
                        Button {
                            showFolderPicker = true
                        } label: {
                            Label("폴더 전체 추가 (NAS/Files)", systemImage: "folder.badge.plus")
                        }
                        Button {
                            showFilePicker = true
                        } label: {
                            Label("파일 선택 추가", systemImage: "music.note")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 18, weight: .medium))
                    }
                }
            }
            .overlay {
                if libraryManager.isScanning {
                    ScanningOverlay()
                } else if libraryManager.tracks.isEmpty {
                    EmptyLibraryView()
                }
            }
            .fileImporter(
                isPresented: $showFilePicker,
                allowedContentTypes: audioTypes,
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task { await libraryManager.addFiles(urls: urls) }
                case .failure(let error):
                    print("File picker error: \(error)")
                }
            }
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        Task { await libraryManager.addFolder(url: url) }
                    }
                case .failure(let error):
                    print("Folder picker error: \(error)")
                }
            }
            .alert("음악 스캔", isPresented: $showScanAlert) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(scanAlertMsg)
            }
        }
        .background(Color.bgPrimary)
    }
}

struct SongsListView: View {
    @EnvironmentObject var audioManager: AudioManager
    @EnvironmentObject var libraryManager: LibraryManager
    let tracks: [Track]

    var body: some View {
        List {
            ForEach(tracks) { track in
                TrackRow(track: track)
                    .listRowBackground(Color.bgPrimary)
                    .onTapGesture {
                        let idx = tracks.firstIndex(of: track) ?? 0
                        audioManager.setQueue(tracks, startIndex: idx)
                    }
            }
            .onDelete { offsets in
                let toRemove = offsets.map { tracks[$0] }
                toRemove.forEach { libraryManager.removeTrack($0) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct TrackRow: View {
    @EnvironmentObject var libraryManager: LibraryManager
    let track: Track
    @State private var isDownloading = false

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(data: track.artworkData, size: 44)
                .cornerRadius(6)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(track.artist)
                        .font(.system(size: 13))
                        .foregroundColor(.textSecondary)
                        .lineLimit(1)
                    Text("·")
                        .font(.system(size: 13))
                        .foregroundColor(.textSecondary)
                    Text(track.source.displayName)
                        .font(.system(size: 11))
                        .foregroundColor(.accentOrange.opacity(0.7))
                        .lineLimit(1)
                }
            }
            Spacer()
            // 다운로드 상태 아이콘
            if !track.isDownloaded {
                Group {
                    if isDownloading {
                        ProgressView()
                            .tint(.accentOrange)
                            .scaleEffect(0.8)
                    } else {
                        Button {
                            isDownloading = true
                            Task {
                                await libraryManager.downloadTrack(track)
                                isDownloading = false
                            }
                        } label: {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 18))
                                .foregroundColor(.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 28)
            }
            Text(track.duration.formatted)
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
        }
        .padding(.vertical, 4)
    }
}

struct AlbumsGridView: View {
    @EnvironmentObject var audioManager: AudioManager
    @EnvironmentObject var libraryManager: LibraryManager
    let columns = [GridItem(.adaptive(minimum: 150), spacing: 16)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(libraryManager.albums) { album in
                    NavigationLink { AlbumDetailView(album: album) } label: {
                        AlbumCard(album: album)
                    }
                }
            }
            .padding()
        }
    }
}

struct AlbumCard: View {
    let album: Album
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtworkView(data: album.artworkData, size: 150)
                .cornerRadius(8)
            Text(album.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white).lineLimit(1)
            Text(album.artist)
                .font(.system(size: 12))
                .foregroundColor(.textSecondary).lineLimit(1)
        }
    }
}

struct AlbumDetailView: View {
    @EnvironmentObject var audioManager: AudioManager
    let album: Album
    var body: some View {
        List(album.tracks) { track in
            TrackRow(track: track)
                .listRowBackground(Color.bgPrimary)
                .onTapGesture {
                    audioManager.setQueue(album.tracks, startIndex: album.tracks.firstIndex(of: track) ?? 0)
                }
        }
        .navigationTitle(album.title)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
    }
}

struct ArtistsListView: View {
    @EnvironmentObject var libraryManager: LibraryManager
    var artistNames: [String] { Array(libraryManager.artists.keys).sorted() }
    var body: some View {
        List(artistNames, id: \.self) { artist in
            NavigationLink {
                ArtistDetailView(artist: artist, tracks: libraryManager.artists[artist] ?? [])
            } label: {
                HStack {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.textSecondary)
                    VStack(alignment: .leading) {
                        Text(artist).foregroundColor(.white)
                        Text("\(libraryManager.artists[artist]?.count ?? 0) songs")
                            .font(.caption).foregroundColor(.textSecondary)
                    }
                }
            }
            .listRowBackground(Color.bgPrimary)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct ArtistDetailView: View {
    @EnvironmentObject var audioManager: AudioManager
    let artist: String
    let tracks: [Track]
    var body: some View {
        List(tracks) { track in
            TrackRow(track: track)
                .listRowBackground(Color.bgPrimary)
                .onTapGesture {
                    audioManager.setQueue(tracks, startIndex: tracks.firstIndex(of: track) ?? 0)
                }
        }
        .navigationTitle(artist)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
    }
}

struct ScanningOverlay: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView().tint(.accentOrange)
            Text("Scanning music...").foregroundColor(.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bgPrimary.opacity(0.9))
    }
}

struct EmptyLibraryView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note.list")
                .font(.system(size: 60))
                .foregroundColor(.textSecondary)
            Text("No Music Yet")
                .font(.title2.bold()).foregroundColor(.white)
            VStack(spacing: 8) {
                Text("+ → Scan iPhone Music")
                    .font(.body).foregroundColor(.textSecondary)
                Text("iPhone 음악 앱의 곡을 가져옵니다")
                    .font(.caption).foregroundColor(.textSecondary)
                Divider().background(Color.textSecondary)
                Text("+ → Add Files (Files App / SMB)")
                    .font(.body).foregroundColor(.textSecondary)
                Text("파일 앱 또는 NAS의 MP3/FLAC 파일을 추가합니다")
                    .font(.caption).foregroundColor(.textSecondary)
            }
            .padding(.horizontal, 40)
            .multilineTextAlignment(.center)
        }
    }
}

struct PlaylistsView: View {
    @EnvironmentObject var libraryManager: LibraryManager
    @State private var showCreate = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List(libraryManager.playlists) { playlist in
                NavigationLink {
                    PlaylistDetailView(playlist: playlist)
                } label: {
                    HStack {
                        Image(systemName: "music.note.list").foregroundColor(.accentOrange)
                        VStack(alignment: .leading) {
                            Text(playlist.name).foregroundColor(.white)
                            Text("\(playlist.trackIDs.count) songs")
                                .font(.caption).foregroundColor(.textSecondary)
                        }
                    }
                }
                .listRowBackground(Color.bgPrimary)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle("Playlists")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showCreate = true } label: { Image(systemName: "plus") }
                }
            }
            .alert("New Playlist", isPresented: $showCreate) {
                TextField("Name", text: $newName)
                Button("Create") {
                    if !newName.isEmpty { libraryManager.createPlaylist(name: newName); newName = "" }
                }
                Button("Cancel", role: .cancel) { newName = "" }
            }
            .overlay {
                if libraryManager.playlists.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 50)).foregroundColor(.textSecondary)
                        Text("No Playlists").font(.title2.bold()).foregroundColor(.white)
                        Text("Tap + to create a playlist")
                            .foregroundColor(.textSecondary)
                    }
                }
            }
        }
        .background(Color.bgPrimary)
    }
}

struct PlaylistDetailView: View {
    @EnvironmentObject var audioManager: AudioManager
    @EnvironmentObject var libraryManager: LibraryManager
    let playlist: Playlist
    var tracks: [Track] { libraryManager.tracks(for: playlist) }
    var body: some View {
        List(tracks) { track in
            TrackRow(track: track)
                .listRowBackground(Color.bgPrimary)
                .onTapGesture {
                    audioManager.setQueue(tracks, startIndex: tracks.firstIndex(of: track) ?? 0)
                }
        }
        .navigationTitle(playlist.name)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.bgPrimary)
    }
}
