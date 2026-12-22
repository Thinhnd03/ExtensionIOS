import AuthenticationServices
import SwiftUI

/// The VideoToolkit Page, where people ask to be added as testers of the Facebook app.
let facebookPage = URL(string: "https://www.facebook.com/profile.php?id=61595970523754")!

/// The channels of the account (Facebook Pages, Telegram and Zalo accounts) and how to add one.
struct ConnectionsScreen: View {
    @Environment(ChatStore.self) private var chat
    @Environment(\.webAuthenticationSession) private var webAuth
    @State private var connectingFacebook = false
    @State private var telegram = false
    @State private var zalo = false
    @State private var info: String?
    @State private var error: String?
    @State private var done = 0

    var body: some View {
        List {
            if chat.channels.isEmpty, !chat.channelsLoaded {
                HStack(spacing: Space.s) { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
            } else if !chat.channels.isEmpty {
                Section("Đã kết nối") {
                    ForEach(chat.channels) { ch in
                        NavigationLink {
                            ChannelScreen(channelId: ch.id)
                        } label: {
                            ChannelRow(channel: ch)
                        }
                    }
                }
            }

            Section {
                Button(action: connectFacebook) {
                    AddRow(provider: .facebook, title: "Facebook Page",
                           text: "Tin nhắn Messenger của Page bạn quản lý.", busy: connectingFacebook)
                }
                .disabled(connectingFacebook)
                if chat.telegramReady {
                    Button { telegram = true } label: {
                        AddRow(provider: .telegram, title: "Telegram", text: "Tài khoản Telegram cá nhân, đăng nhập bằng số điện thoại.")
                    }
                }
                if chat.zaloReady {
                    Button { zalo = true } label: {
                        AddRow(provider: .zalo, title: "Zalo", text: "Tài khoản Zalo cá nhân, đăng nhập bằng mã QR.")
                    }
                }
            } header: {
                Text("Thêm kênh")
            } footer: {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Kết nối Facebook Page hiện được mở theo đăng ký. Hãy nhắn cho chúng tôi để được kích hoạt trước khi kết nối.")
                    Link("Nhắn Page VideoToolkit", destination: facebookPage)
                }
            }
        }
        .navigationTitle("Kết nối kênh")
        .refreshable { await chat.loadChannels() }
        .sheet(isPresented: $telegram) { TelegramConnectSheet() }
        .sheet(isPresented: $zalo) { ZaloConnectSheet() }
        .alert("Facebook", isPresented: Binding(get: { info != nil }, set: { if !$0 { info = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(info ?? "")
        }
        .errorAlert($error)
        .sensoryFeedback(.success, trigger: done)
        .task { await chat.loadChannels() }
    }

    /// Facebook's login in the system's sign-in sheet (it shares Safari's Facebook sign-in), then back to the app
    /// (vtkext://facebook?code&state), which finishes the connection signed in.
    private func connectFacebook() {
        struct Start: Decodable { var url: String }
        connectingFacebook = true
        Task {
            defer { connectingFacebook = false }
            do {
                let start: Start = try await chat.api.send("POST", "chat/facebook/connect", json: ["client": "ios"])
                guard let url = URL(string: start.url) else { throw APIError(code: "CONNECT_FAILED") }
                let back = try await webAuth.authenticate(using: url, callbackURLScheme: AppConfig.scheme)
                let items = URLComponents(url: back, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let value = { (name: String) in items.first { $0.name == name }?.value }
                if let code = value("error") { throw APIError(code: code) }
                guard let code = value("code"), let state = value("state") else { throw APIError(code: "CONNECT_FAILED") }
                let r: FacebookResult = try await chat.api.send(
                    "POST", "chat/facebook/finish", json: ["code": code, "state": state])
                await chat.loadChannels()
                done += 1
                var lines = [String(localized: "Đã kết nối \(r.connected) Page.", bundle: .app)]
                if r.taken > 0 { lines.append(String(localized: "\(r.taken) Page đang được kết nối với tài khoản Extension khác.", bundle: .app)) }
                if r.over > 0 { lines.append(String(localized: "\(r.over) Page vượt quá giới hạn \(r.max) kênh của gói.", bundle: .app)) }
                info = lines.joined(separator: "\n")
            } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
                // closed by the person
            } catch {
                if !error.isCancellation { self.error = error.shownText }
            }
        }
    }
}

private struct AddRow: View {
    let provider: Provider
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    var busy = false

    var body: some View {
        HStack(spacing: Space.m) {
            ProviderMark(provider: provider, size: Size.toolTile)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).foregroundStyle(.primary).font(.body.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if busy { ProgressView() } else { Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.tint) }
        }
        .padding(.vertical, Space.xs)
    }
}

struct ChannelRow: View {
    let channel: Channel

    var body: some View {
        HStack(spacing: Space.m) {
            Avatar(name: channel.name, url: channel.pictureUrl, size: Size.toolTile)
                .overlay(alignment: .bottomTrailing) { ProviderMark(provider: channel.provider, size: 16, ring: true).offset(x: Space.xxs, y: Space.xxs) }
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(channel.name).font(.body.weight(.semibold)).lineLimit(1)
                if channel.isActive {
                    Text(channel.isShown ? "Đang nhận tin" : "Đang nhận tin · ẩn khỏi hộp thư")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Label(APIError.text(for: channel.error ?? "TOKEN_EXPIRED"), systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, Space.xs)
    }
}
