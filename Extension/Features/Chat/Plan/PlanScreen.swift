import SwiftUI

/// The account has no Chat plan (or it ended): what Chat is, and the way to the plan.
struct LockedView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        EmptyState(
            title: "Chưa đăng ký gói Chat", symbol: "bubble.left.and.exclamationmark.bubble.right",
            text: String(localized: "Gói Chat gộp tin nhắn Facebook Page, Telegram và Zalo vào một hộp thư. Dùng được ngay sau khi chuyển khoản được xác nhận.", bundle: .app),
            action: EmptyAction(title: "Xem gói Chat", symbol: "creditcard") { router.chatPath.append(.plan) })
    }
}

/// Paying for Chat by bank transfer: pick a plan, transfer with the VietQR code, then "Tôi đã chuyển khoản"; an
/// admin checks the bank and approves.
struct PlanScreen: View {
    @Environment(AuthStore.self) private var auth
    @Environment(ChatStore.self) private var chat
    @State private var plan: PlanState?
    @State private var months = 1
    @State private var busy = false
    @State private var copied = 0
    @State private var error: String?

    var body: some View {
        List {
            if let plan {
                Section {
                    if plan.admin {
                        Label("Tài khoản quản trị: dùng Chat không giới hạn.", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else if plan.active, let until = plan.until {
                        Label("Đang dùng đến \(until.formatted(date: .long, time: .omitted))", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                    } else {
                        Label("Chưa có gói Chat đang dùng.", systemImage: "seal")
                    }
                    if let r = plan.request {
                        Label("Đã nhận thông báo chuyển khoản gói \(r.months) tháng lúc \(r.at.formatted(date: .abbreviated, time: .shortened)). Đang chờ xác nhận.",
                              systemImage: "clock.fill")
                            .foregroundStyle(.orange)
                    }
                } footer: {
                    Text("Mỗi gói kết nối tối đa \(plan.maxPages) kênh (Page, tài khoản Telegram và Zalo tính chung).")
                }

                if !plan.admin {
                    Section("Chọn gói") {
                        Picker("Thời hạn", selection: $months) {
                            ForEach(plan.prices) { p in
                                Text("\(p.months) tháng · \(money(p.amount))").tag(p.months)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }

                    if let bank = plan.bank {
                        Section {
                            RemoteImage(url: qrURL(plan, bank), size: 300, contentMode: .fit) {
                                ProgressView().frame(height: 280)
                            }
                            .frame(maxWidth: 300)
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.white)
                            LabeledContent("Ngân hàng", value: bank.bank)
                            LabeledContent("Số tài khoản", value: bank.accountNo)
                            LabeledContent("Chủ tài khoản", value: bank.accountName)
                            LabeledContent("Số tiền", value: money(amount(plan)))
                            HStack(spacing: Space.s) {
                                LabeledContent("Nội dung", value: plan.note)
                                Button {
                                    UIPasteboard.general.string = plan.note
                                    copied += 1
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(Text("Sao chép nội dung"))
                            }
                        } header: {
                            Text("Chuyển khoản")
                        } footer: {
                            Text("Mở ứng dụng ngân hàng, quét mã QR (hoặc nhập đúng số tài khoản, số tiền và nội dung). Giữ nguyên nội dung để tài khoản của bạn được xác nhận nhanh.")
                        }
                    } else {
                        Section {
                            Text("Liên hệ Page VideoToolkit để nhận thông tin chuyển khoản.")
                            Link("Nhắn Page VideoToolkit", destination: facebookPage)
                        }
                    }

                    Section {
                        Button(action: request) {
                            HStack(spacing: Space.s) {
                                Spacer()
                                if busy { ProgressView() } else { Text("Tôi đã chuyển khoản").bold() }
                                Spacer()
                            }
                        }
                        .disabled(busy)
                    }
                }
            } else {
                HStack(spacing: Space.s) { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Gói Chat")
        .refreshable { await load() }
        .task { await load() }
        .errorAlert($error)
        .sensoryFeedback(.success, trigger: copied)
    }

    private func amount(_ plan: PlanState) -> Int { plan.prices.first { $0.months == months }?.amount ?? 0 }

    private func money(_ n: Int) -> String {
        n.formatted(.currency(code: "VND").precision(.fractionLength(0)))
    }

    /// VietQR: the bank app reads the account, the amount and the note from it.
    private func qrURL(_ plan: PlanState, _ bank: BankAccount) -> URL? {
        var c = URLComponents(string: "https://img.vietqr.io/image/\(bank.bank)-\(bank.accountNo)-compact2.png")
        c?.queryItems = [
            .init(name: "amount", value: String(amount(plan))),
            .init(name: "addInfo", value: plan.note),
            .init(name: "accountName", value: bank.accountName),
        ]
        return c?.url
    }

    private func load() async {
        do {
            let p: PlanState = try await chat.api.send("GET", "billing/chat")
            plan = p
            if !p.prices.contains(where: { $0.months == months }) { months = p.request?.months ?? p.prices.first?.months ?? 1 }
            if p.active, chat.locked {
                await auth.reload()
                await chat.unlock()
            }
        } catch {
            if !error.isCancellation { self.error = error.shownText }
        }
    }

    private func request() {
        busy = true
        Task {
            defer { busy = false }
            do {
                plan = try await chat.api.send("POST", "billing/chat/request", json: ["months": months])
            } catch {
                self.error = error.shownText
            }
        }
    }
}
