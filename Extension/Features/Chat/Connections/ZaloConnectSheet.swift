import SwiftUI

/// Zalo sign-in by QR code, after reading the risks. On this same phone, the code is saved to Photos (or shared)
/// and Zalo's scanner opens it from the library; on another phone it is scanned from the screen.
struct ZaloConnectSheet: View {
    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss
    @State private var agreed = false
    @State private var loginId: String?
    @State private var qr: UIImage?
    @State private var status: ZaloStatus?
    @State private var busy = false
    @State private var error: String?
    @State private var done = 0
    @State private var saved = 0

    var body: some View {
        NavigationStack {
            Group {
                if let qr { scan(qr) } else { risks }
            }
            .navigationTitle("Kết nối Zalo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ", role: .cancel) { cancel() }
                }
            }
            .sensoryFeedback(.success, trigger: done)
            .sensoryFeedback(.success, trigger: saved)
        }
        .interactiveDismissDisabled(loginId != nil)
        .task(id: loginId) { await follow() }
    }

    private var risks: some View {
        Form {
            Section {
                Label("Zalo chưa có cách kết nối chính thức cho tài khoản cá nhân. Extension kết nối giống như khi bạn mở Zalo trên trình duyệt (Zalo Web).", systemImage: "info.circle")
                Label("Zalo có thể hạn chế hoặc khoá tài khoản dùng công cụ không chính thức. Nên dùng tài khoản bán hàng riêng.", systemImage: "exclamationmark.shield")
                Label("Khi mở chat.zalo.me trên trình duyệt, kết nối ở đây tạm dừng; bấm \"Mở lại\" để nhận tin tiếp. Ứng dụng Zalo trên điện thoại vẫn dùng bình thường.", systemImage: "rectangle.on.rectangle")
                Label("Chỉ dùng để trả lời khách, không gửi tin hàng loạt hoặc nhắn cho người lạ.", systemImage: "hand.raised")
            } header: {
                Text("Đọc kỹ trước khi kết nối")
            }
            .font(.subheadline)
            Section {
                Toggle("Tôi đã hiểu và tự chịu trách nhiệm với tài khoản Zalo của mình", isOn: $agreed)
            }
            if let error {
                Section { Label(error, systemImage: "exclamationmark.circle.fill").foregroundStyle(.red) }
            }
            Section {
                Button(action: start) {
                    HStack(spacing: Space.s) {
                        Spacer()
                        if busy { ProgressView() } else { Text("Tiếp tục, hiện mã QR").bold() }
                        Spacer()
                    }
                }
                .disabled(!agreed || busy)
            }
        }
    }

    private func scan(_ image: UIImage) -> some View {
        ScrollView {
            VStack(spacing: Space.xl) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 260)
                    .padding(Space.l)
                    .background(.white, in: .rect(cornerRadius: Radius.card, style: .continuous))
                    .shadow(color: .black.opacity(0.08), radius: Space.m, y: Space.xs)

                stateLine

                VStack(alignment: .leading, spacing: Space.s) {
                    Label("Máy khác: mở Zalo, chọn quét mã QR rồi quét mã trên màn hình này.", systemImage: "qrcode.viewfinder")
                    Label("Chính máy này: lưu mã vào Ảnh, mở Zalo, chọn quét mã QR rồi chọn ảnh vừa lưu.", systemImage: "photo.badge.arrow.down")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)

                GlassEffectContainer(spacing: Space.m) {
                    HStack(spacing: Space.m) {
                        Button {
                            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                            saved += 1
                        } label: {
                            Label(saved > 0 ? "Đã lưu" : "Lưu vào Ảnh", systemImage: saved > 0 ? "checkmark" : "square.and.arrow.down")
                        }
                        .buttonStyle(.glassProminent)
                        ShareLink(item: Image(uiImage: image), preview: SharePreview("Mã QR Zalo", image: Image(uiImage: image))) {
                            Label("Chia sẻ", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.glass)
                    }
                    .controlSize(.large)
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private var stateLine: some View {
        switch status?.state {
        case "scanned":
            Label("\(scannedBy) đã quét mã. Bấm Đăng nhập trên điện thoại để hoàn tất.", systemImage: "iphone.gen3")
                .foregroundStyle(.tint)
        case "expired", "declined", "failed":
            VStack(spacing: Space.s) {
                Text(status?.state == "declined" ? "Bạn đã từ chối đăng nhập trên điện thoại." : "Mã QR đã hết hạn.")
                    .foregroundStyle(.red)
                Button("Tạo mã mới", action: start).buttonStyle(.glass)
            }
        default:
            Label("Đang chờ quét mã…", systemImage: "hourglass").foregroundStyle(.secondary)
        }
    }

    private var scannedBy: String { status?.name ?? "Zalo" }

    // ---- sign-in ----

    private func start() {
        struct Started: Decodable { var loginId: String; var qr: String }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                if let loginId { cancelLogin(loginId) }
                let s: Started = try await chat.api.send("POST", "chat/zalo/start", json: ["agree": true])
                status = nil
                qr = Self.image(fromDataURL: s.qr)
                loginId = s.loginId
            } catch {
                self.error = error.shownText
            }
        }
    }

    /// Every 2 s until signed in (the channel), refused or expired.
    private func follow() async {
        guard let id = loginId else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            do {
                let s: ZaloStatus = try await chat.api.send("POST", "chat/zalo/status", json: ["loginId": id])
                status = s
                if let ch = s.channel {
                    loginId = nil
                    chat.upsert(ch)
                    done += 1
                    Task { await chat.loadConversations() }
                    dismiss()
                    return
                }
                if ["expired", "declined", "failed"].contains(s.state ?? "") { return }
            } catch let e as APIError where e.code == "ZALO_LOGIN_EXPIRED" {
                status = ZaloStatus(state: "expired")
                return
            } catch {
                if error.isCancellation { return }
            }
        }
    }

    private func cancel() {
        if let loginId { cancelLogin(loginId) }
        dismiss()
    }

    private func cancelLogin(_ id: String) {
        let api = chat.api
        Task { let _: Empty? = try? await api.send("POST", "chat/zalo/cancel", json: ["loginId": id]) }
    }

    /// "data:image/png;base64,...." → the picture.
    static func image(fromDataURL text: String) -> UIImage? {
        guard let comma = text.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(text[text.index(after: comma)...])).flatMap(UIImage.init(data:))
    }
}
