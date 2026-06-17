import SwiftUI

struct SettingsView: View {
    @StateObject private var smbManager = SMBManager.shared
    @StateObject private var webdavManager = WebDAVManager.shared
    @State private var showAddSMB = false
    @State private var showAddWebDAV = false

    var body: some View {
        NavigationStack {
            List {
                // SMB Section
                Section {
                    ForEach(smbManager.servers) { server in
                        HStack {
                            Image(systemName: "server.rack")
                                .foregroundColor(.accentOrange)
                            VStack(alignment: .leading) {
                                Text(server.name).foregroundColor(.white)
                                Text("smb://\(server.host)/\(server.share)")
                                    .font(.caption)
                                    .foregroundColor(.textSecondary)
                            }
                        }
                    }
                    .onDelete { smbManager.removeServer(at: $0) }

                    Button {
                        showAddSMB = true
                    } label: {
                        Label("Add SMB Server", systemImage: "plus.circle")
                            .foregroundColor(.accentOrange)
                    }
                } header: {
                    Text("SMB Servers (Local Network)")
                }
                .listRowBackground(Color.bgSecondary)

                // WebDAV Section
                Section {
                    ForEach(webdavManager.servers) { server in
                        HStack {
                            Image(systemName: "network")
                                .foregroundColor(.accentOrange)
                            VStack(alignment: .leading) {
                                Text(server.name).foregroundColor(.white)
                                Text("\(server.useHTTPS ? "https" : "http")://\(server.host):\(server.port)")
                                    .font(.caption)
                                    .foregroundColor(.textSecondary)
                            }
                        }
                    }
                    .onDelete { webdavManager.removeServer(at: $0) }

                    Button {
                        showAddWebDAV = true
                    } label: {
                        Label("Add WebDAV Server", systemImage: "plus.circle")
                            .foregroundColor(.accentOrange)
                    }
                } header: {
                    Text("WebDAV Servers (Remote Access)")
                }
                .listRowBackground(Color.bgSecondary)

                // Lyrics Section
                Section {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("LRCLIB (자동 연결됨)")
                                .foregroundColor(.white)
                                .font(.system(size: 15, weight: .medium))
                            Text("무료 · API 키 불필요 · 싱크 가사 지원")
                                .font(.caption)
                                .foregroundColor(.textSecondary)
                        }
                    }
                } header: {
                    Text("가사 서비스")
                } footer: {
                    Text("곡 재생 시 자동으로 가사를 불러옵니다. 가사가 없는 곡은 표시되지 않습니다.")
                }
                .listRowBackground(Color.bgSecondary)

                // About
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0").foregroundColor(.textSecondary)
                    }
                    .foregroundColor(.white)
                    HStack {
                        Text("Bundle ID")
                        Spacer()
                        Text("com.jinhyukmok.mymu").foregroundColor(.textSecondary)
                    }
                    .foregroundColor(.white)
                } header: {
                    Text("About")
                }
                .listRowBackground(Color.bgSecondary)
            }
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
            .navigationTitle("Settings")
            .sheet(isPresented: $showAddSMB) { AddSMBServerView() }
            .sheet(isPresented: $showAddWebDAV) { AddWebDAVServerView() }
        }
    }
}

struct AddSMBServerView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var smbManager = SMBManager.shared
    @State private var name = ""
    @State private var host = ""
    @State private var share = ""
    @State private var username = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Server Info") {
                    TextField("Name (e.g. Synology NAS)", text: $name)
                    TextField("Host (e.g. 192.168.1.100)", text: $host)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                    TextField("Share (e.g. music)", text: $share)
                        .autocapitalization(.none)
                }
                Section("Credentials") {
                    TextField("Username", text: $username)
                        .autocapitalization(.none)
                    SecureField("Password", text: $password)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
            .navigationTitle("Add SMB Server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add") {
                        let server = SMBServer(name: name.isEmpty ? host : name, host: host, share: share, username: username, password: password)
                        smbManager.addServer(server)
                        dismiss()
                    }
                    .disabled(host.isEmpty || share.isEmpty)
                }
            }
        }
    }
}

struct AddWebDAVServerView: View {
    @Environment(\.dismiss) var dismiss
    @StateObject private var webdavManager = WebDAVManager.shared
    @State private var name = ""
    @State private var host = ""
    @State private var port = "443"
    @State private var basePath = "/"
    @State private var username = ""
    @State private var password = ""
    @State private var useHTTPS = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Server Info") {
                    TextField("Name (e.g. Synology WebDAV)", text: $name)
                    TextField("Host (e.g. mynas.synology.me)", text: $host)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                    HStack {
                        TextField("Port", text: $port)
                            .keyboardType(.numberPad)
                            .frame(width: 80)
                        Toggle("HTTPS", isOn: $useHTTPS)
                            .onChange(of: useHTTPS) { _, v in
                                port = v ? "443" : "80"
                            }
                    }
                    TextField("Base Path (e.g. /dav/music)", text: $basePath)
                        .autocapitalization(.none)
                }
                Section("Credentials") {
                    TextField("Username", text: $username)
                        .autocapitalization(.none)
                    SecureField("Password", text: $password)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.bgPrimary)
            .navigationTitle("Add WebDAV Server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add") {
                        let portInt = Int(port) ?? (useHTTPS ? 443 : 80)
                        let server = WebDAVServer(name: name.isEmpty ? host : name, host: host, port: portInt, basePath: basePath, username: username, password: password, useHTTPS: useHTTPS)
                        webdavManager.addServer(server)
                        dismiss()
                    }
                    .disabled(host.isEmpty)
                }
            }
        }
    }
}
