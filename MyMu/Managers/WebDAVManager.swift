import Foundation

struct WebDAVServer: Identifiable, Codable {
    let id: UUID
    var name: String
    var host: String
    var port: Int
    var basePath: String
    var username: String
    var password: String
    var useHTTPS: Bool

    init(id: UUID = UUID(), name: String, host: String, port: Int = 443, basePath: String = "/", username: String = "", password: String = "", useHTTPS: Bool = true) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
        self.basePath = basePath
        self.username = username
        self.password = password
        self.useHTTPS = useHTTPS
    }

    var baseURL: URL? {
        let scheme = useHTTPS ? "https" : "http"
        return URL(string: "\(scheme)://\(host):\(port)\(basePath)")
    }
}

struct WebDAVItem {
    let name: String
    let url: URL
    let isDirectory: Bool
    let size: Int64
    let contentType: String?
}

@MainActor
class WebDAVManager: ObservableObject {
    static let shared = WebDAVManager()

    @Published var servers: [WebDAVServer] = []
    @Published var isLoading = false
    @Published var error: String?

    private let serversKey = "webdav_servers"
    private var session: URLSession

    init() {
        session = URLSession(configuration: .default)
        loadServers()
    }

    func addServer(_ server: WebDAVServer) {
        servers.append(server)
        saveServers()
    }

    func removeServer(at offsets: IndexSet) {
        servers.remove(atOffsets: offsets)
        saveServers()
    }

    func listDirectory(server: WebDAVServer, path: String = "/") async throws -> [WebDAVItem] {
        guard let baseURL = server.baseURL else { throw WebDAVError.invalidURL }

        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = "PROPFIND"
        request.setValue("1", forHTTPHeaderField: "Depth")
        request.setValue("application/xml", forHTTPHeaderField: "Content-Type")
        request.setValue(basicAuthHeader(username: server.username, password: server.password), forHTTPHeaderField: "Authorization")
        request.httpBody = """
        <?xml version="1.0" encoding="utf-8"?>
        <D:propfind xmlns:D="DAV:">
          <D:prop>
            <D:displayname/>
            <D:getcontenttype/>
            <D:getcontentlength/>
            <D:resourcetype/>
          </D:prop>
        </D:propfind>
        """.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) || httpResponse.statusCode == 207 else {
            throw WebDAVError.requestFailed
        }

        return parseWebDAVResponse(data: data, baseURL: url)
    }

    func audioFileURL(server: WebDAVServer, path: String) -> URL? {
        guard let baseURL = server.baseURL else { return nil }
        var components = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        components?.user = server.username
        components?.password = server.password
        return components?.url
    }

    func downloadFile(server: WebDAVServer, path: String, to destination: URL) async throws {
        guard let baseURL = server.baseURL else { throw WebDAVError.invalidURL }
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.setValue(basicAuthHeader(username: server.username, password: server.password), forHTTPHeaderField: "Authorization")

        let (tempURL, _) = try await session.download(for: request)
        try FileManager.default.moveItem(at: tempURL, to: destination)
    }

    private func basicAuthHeader(username: String, password: String) -> String {
        let credentials = "\(username):\(password)"
        let encoded = Data(credentials.utf8).base64EncodedString()
        return "Basic \(encoded)"
    }

    private func parseWebDAVResponse(data: Data, baseURL: URL) -> [WebDAVItem] {
        let parser = WebDAVXMLParser(data: data, baseURL: baseURL)
        return parser.parse()
    }

    private func saveServers() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: serversKey)
        }
    }

    private func loadServers() {
        if let data = UserDefaults.standard.data(forKey: serversKey),
           let saved = try? JSONDecoder().decode([WebDAVServer].self, from: data) {
            servers = saved
        }
    }
}

enum WebDAVError: Error, LocalizedError {
    case invalidURL
    case requestFailed
    case parseError

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid server URL"
        case .requestFailed: return "WebDAV request failed"
        case .parseError: return "Failed to parse server response"
        }
    }
}

class WebDAVXMLParser: NSObject, XMLParserDelegate {
    private let data: Data
    private let baseURL: URL
    private var items: [WebDAVItem] = []

    private var currentElement = ""
    private var currentHref = ""
    private var currentDisplayName = ""
    private var currentContentType = ""
    private var currentContentLength: Int64 = 0
    private var isCollection = false
    private var inResponse = false

    init(data: Data, baseURL: URL) {
        self.data = data
        self.baseURL = baseURL
    }

    func parse() -> [WebDAVItem] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return items.dropFirst().map { $0 } // drop root collection
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String] = [:]) {
        currentElement = elementName
        if elementName == "D:response" || elementName == "response" {
            inResponse = true
            currentHref = ""
            currentDisplayName = ""
            currentContentType = ""
            currentContentLength = 0
            isCollection = false
        }
        if elementName == "D:collection" || elementName == "collection" {
            isCollection = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        switch currentElement {
        case "D:href", "href": currentHref += trimmed
        case "D:displayname", "displayname": currentDisplayName += trimmed
        case "D:getcontenttype", "getcontenttype": currentContentType += trimmed
        case "D:getcontentlength", "getcontentlength": currentContentLength = Int64(trimmed) ?? 0
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "D:response" || elementName == "response" {
            if let url = URL(string: currentHref, relativeTo: baseURL) ?? URL(string: currentHref) {
                let name = currentDisplayName.isEmpty ? url.lastPathComponent : currentDisplayName
                items.append(WebDAVItem(name: name, url: url, isDirectory: isCollection, size: currentContentLength, contentType: currentContentType.isEmpty ? nil : currentContentType))
            }
            inResponse = false
        }
    }
}
