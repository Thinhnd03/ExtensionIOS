import SwiftUI

/// "Gia hạn toàn bộ": says what Zeus will do (renew every app it manages, not only Extension), runs the person's own
/// Shortcut only when they confirm, and checks the result when the app comes back. Then the apps inside can be
/// checked and signed again where needed.
struct IPARenewSheet: View {
    let library: IPALibrary
    let renewal: IPARenewal
    @State private var run: IPAResignRun?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Hết hạn") {
                        if let expires = renewal.signing.expires {
                            VStack(alignment: .trailing, spacing: Space.xxs) {
                                Text(expires.formatted(date: .abbreviated, time: .shortened))
                                Text(expires, style: .relative).foregroundStyle(renewal.isExpiringSoon ? .orange : .secondary)
                            }
                        } else {
                            Text("Chưa xác định")
                        }
                    }
                    if renewal.isExpiringSoon {
                        Label("Còn dưới 48 giờ. Hãy gia hạn sớm để Extension không bị khoá.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                } footer: {
                    Text("Zeus làm mới mọi ứng dụng nó quản lý, không chỉ Extension.")
                }

                if let outcome = renewal.outcome {
                    Section {
                        outcomeView(outcome)
                        Button("Kiểm tra lại") { Task { await renewal.refresh() } }
                    }
                }

                if renewal.shortcutURL() != nil || renewal.canOpenZeus {
                    Section {
                        VStack(spacing: Space.s) {
                            if renewal.shortcutURL() != nil {
                                Button {
                                    Task { _ = await renewal.runShortcut() }
                                } label: {
                                    Label("Chạy phím tắt “\(renewal.shortcutName)”", systemImage: "bolt.fill")
                                        .font(.body.weight(.semibold))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, minHeight: Size.control)
                                }
                                .buttonStyle(.glassProminent)
                            }
                            if renewal.canOpenZeus {
                                Button {
                                    Task { await renewal.openZeus() }
                                } label: {
                                    Label("Mở Zeus", systemImage: "arrow.up.forward.app")
                                        .font(.body.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: Size.control)
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    } header: {
                        Text("Gia hạn Extension")
                    } footer: {
                        Text("Phím tắt “\(IPARenewal.defaultShortcut)” (tạo trong ứng dụng Phím tắt) chạy tác vụ “Refresh All Apps” của Zeus. Extension đọc lại hạn khi bạn quay lại.")
                    }
                }

                Section {
                    Button {
                        let run = IPAResignRun()
                        self.run = run
                        Task { await run.run(library) }
                    } label: {
                        Label("Kiểm tra và ký lại app cần thiết", systemImage: "signature")
                    }
                    .disabled(run?.running == true || library.apps.isEmpty)
                    if let run {
                        IPAResignResults(run: run, library: library)
                    }
                } header: {
                    Text("Ứng dụng trong Extension")
                } footer: {
                    Text("Chạy sau khi Zeus gia hạn. Ứng dụng còn hợp lệ được bỏ qua.")
                }
            }
            .navigationTitle("Gia hạn toàn bộ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
            .onChange(of: phase) { _, now in
                if now == .active { Task { await renewal.refresh() } }
            }
        }
    }

    @ViewBuilder private func outcomeView(_ outcome: IPARenewal.Outcome) -> some View {
        switch outcome {
        case .renewed(let date):
            Label {
                if let date {
                    Text("Đã gia hạn tới \(date.formatted(date: .abbreviated, time: .shortened)).")
                } else {
                    Text("Đã gia hạn.")
                }
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
        case .unconfirmed:
            Label("Chưa xác nhận được gia hạn: hạn của Extension chưa đổi. Hãy mở Zeus → Library → Refresh All rồi quay lại đây.",
                  systemImage: "questionmark.circle.fill")
                .foregroundStyle(.orange)
        case .cancelled:
            Label("Phím tắt đã bị huỷ, chưa gia hạn gì.", systemImage: "xmark.circle.fill")
                .foregroundStyle(.secondary)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }
}

/// What a check-and-sign run found, by group: signed, still valid, busy, failed (with "Thử lại" for the failed ones).
struct IPAResignResults: View {
    let run: IPAResignRun
    let library: IPALibrary

    var body: some View {
        if run.running {
            HStack {
                ProgressView()
                Text("Đang kiểm tra \(run.done + 1)/\(max(run.total, 1))…").foregroundStyle(.secondary)
            }
        } else if run.total > 0 || !run.results.isEmpty {
            if !run.signed.isEmpty {
                group("Đã ký", run.signed, "checkmark.seal.fill", .green)
            }
            if !run.valid.isEmpty {
                group("Còn hợp lệ", run.valid, "checkmark.circle", .secondary)
            }
            if !run.busy.isEmpty {
                group("Đang bận, để sau", run.busy, "hourglass", .orange)
            }
            ForEach(run.failed, id: \.0) { id, why in
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Label(run.names[id] ?? id, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                    Text(why).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if !run.failed.isEmpty || !run.busy.isEmpty {
                Button("Thử lại các ứng dụng chưa xong") {
                    let ids = run.failed.map(\.0) + run.busy
                    Task { await run.run(library, only: ids) }
                }
            }
            if run.signed.isEmpty && run.failed.isEmpty && run.busy.isEmpty && run.valid.count == run.total && run.total > 0 {
                Label("Không có ứng dụng nào cần ký lại.", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        }
    }

    private func group(_ title: LocalizedStringKey, _ ids: [String], _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Label(title, systemImage: symbol).foregroundStyle(color)
            Text(ids.map { run.names[$0] ?? $0 }.sorted().joined(separator: ", "))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

/// The run started from the library's menu, as a sheet.
struct IPAResignSheet: View {
    let run: IPAResignRun
    let library: IPALibrary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    IPAResignResults(run: run, library: library)
                } footer: {
                    Text("Duyệt mọi ứng dụng đã cài, kể cả ứng dụng đang bị lọc; chỉ ký những ứng dụng iOS không còn chấp nhận chữ ký.")
                }
            }
            .navigationTitle("Kiểm tra chữ ký")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() }.disabled(run.running) }
            }
        }
        .interactiveDismissDisabled(run.running)
    }
}

/// How Extension itself is signed: the profile (when the app stops opening), the certificate, the team. The apps
/// inside have signatures of their own (their rows say when one needs signing).
struct IPAHostSigningSheet: View {
    let signing: IPAHostSigning
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !signing.hasProfile {
                    Section {
                        Label("Không đọc được hồ sơ cấp phép của Extension (embedded.mobileprovision). Hãy xem hạn trong Zeus.",
                              systemImage: "questionmark.circle")
                    }
                }
                Section {
                    row("Hết hạn", signing.expires)
                    row("Tạo lúc", signing.created)
                    if let name = signing.profileName { LabeledContent("Tên hồ sơ", value: name) }
                } header: {
                    Text("Hồ sơ cấp phép (Extension)")
                } footer: {
                    Text("Khi hồ sơ hết hạn, iOS không mở Extension nữa cho tới khi Zeus gia hạn.")
                }
                Section("Chứng chỉ ký") {
                    if let name = signing.certificateName { LabeledContent("Chứng chỉ", value: name) }
                    row("Hết hạn", signing.certificateExpires)
                    if let team = signing.teamName { LabeledContent("Team", value: team) }
                    if let id = signing.teamID { LabeledContent("Team ID", value: id) }
                }
                Section("Quyền") {
                    LabeledContent("App Group", value: signing.appGroups.isEmpty ? String(localized: "Không có") : signing.appGroups.joined(separator: "\n"))
                    LabeledContent("Keychain groups", value: "\(signing.keychainGroupCount)")
                    LabeledContent("get-task-allow", value: signing.getTaskAllow ? String(localized: "Có") : String(localized: "Không"))
                }
            }
            .navigationTitle("Chữ ký của Extension")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ date: Date?) -> some View {
        LabeledContent(title) {
            if let date {
                VStack(alignment: .trailing, spacing: Space.xxs) {
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                    Text(date, style: .relative).foregroundStyle(.secondary)
                }
            } else {
                Text("Chưa xác định")
            }
        }
    }
}
