import Foundation

struct SMBServer: Identifiable, Codable {
    let id: UUID
    var name: String
    var host: String
    var port: Int
    var share: String
    var username: String
    var password: String

    init(id: UUID = UUID(), name: String, host: String, port: Int = 445, share: String, username: String = "", password: String = "") {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.share = share
        self.username = username
        self.password = password
    }

    var smbURL: URL? {
        URL(string: "smb://\(host)/\(share)")
    }
}

@MainActor
class SMBManager: ObservableObject {
    static let shared = SMBManager()

    @Published var servers: [SMBServer] = []
    @Published var isConnecting = false
    @Published var connectionError: String?

    private let serversKey = "smb_servers"

    init() {
        loadServers()
    }

    func addServer(_ server: SMBServer) {
        servers.append(server)
        saveServers()
    }

    func removeServer(at offsets: IndexSet) {
        servers.remove(atOffsets: offsets)
        saveServers()
    }

    // SMB browsing uses iOS Files app integration via UIDocumentPickerViewController.
    // Direct SMB file access is handled through the system's SMB client,
    // which opens in the Files app. We collect URLs from the picker result.

    func browseFiles(from server: SMBServer) async throws -> [URL] {
        // Actual SMB browsing is done via document picker in the UI layer.
        // This manager stores server configs and handles credential management.
        return []
    }

    func scanForAudioFiles(at url: URL) async -> [URL] {
        var results: [URL] = []
        let coordinator = NSFileCoordinator()
        var error: NSError?
        coordinator.coordinate(readingItemAt: url, options: .resolvesSymbolicLink, error: &error) { resolvedURL in
            if let enumerator = FileManager.default.enumerator(
                at: resolvedURL,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let fileURL as URL in enumerator {
                    if ["mp3", "flac"].contains(fileURL.pathExtension.lowercased()) {
                        results.append(fileURL)
                    }
                }
            }
        }
        return results
    }

    private func saveServers() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: serversKey)
        }
    }

    private func loadServers() {
        if let data = UserDefaults.standard.data(forKey: serversKey),
           let saved = try? JSONDecoder().decode([SMBServer].self, from: data) {
            servers = saved
        }
    }
}
