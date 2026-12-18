"""English and Chinese for the texts of Ứng dụng IPA (Extension/Features/IPA), merged into TEXTS by strings.py.
Same shape as TEXTS: code text -> (en, zh), or code text -> (catalog key, en, zh) when it has \\(...)."""

IPA_TEXTS = {
    "1. Mở ứng dụng Phím tắt, chạm + để tạo phím tắt mới.": (
        "1. Open the Shortcuts app and tap + to make a new shortcut.", "1. 打开“快捷指令”应用，点击 + 新建快捷指令。"),
    "2. Thêm tác vụ của Zeus: “Refresh All Apps”.": (
        "2. Add Zeus's action “Refresh All Apps”.", "2. 添加 Zeus 的操作“Refresh All Apps”。"),
    "3. Đặt tên “\\(IPARenewal.defaultShortcut)” (hoặc tên bạn nhập ở trên) rồi lưu.": (
        "3. Đặt tên “%@” (hoặc tên bạn nhập ở trên) rồi lưu.",
        "3. Name it “%@” (or the name you typed above) and save it.", "3. 将其命名为“%@”（或你在上方输入的名称）并保存。"),
    "Apple xác nhận chứng chỉ": ("Apple's check of the certificate", "Apple 验证证书"),
    "Bản Extension này không có bộ chạy IPA. Hãy cài bản IPA đầy đủ (build từ GitHub Actions) qua Zeus.": (
        "This Extension build has no IPA runtime. Install the full IPA (built by GitHub Actions) with Zeus.",
        "此 Extension 版本不含 IPA 运行环境。请用 Zeus 安装完整的 IPA（由 GitHub Actions 构建）。"),
    "Bản Extension này không có phần mở rộng để mở ứng dụng trong cửa sổ, nên chỉ mở toàn màn hình.": (
        "This Extension build has no extension to open apps in a window, so apps open full screen only.",
        "此 Extension 版本没有在窗口中打开应用的扩展，因此只能全屏打开。"),
    "Bản mới hơn bản đang cài (\\(target.versionText)).": (
        "Bản mới hơn bản đang cài (%@).", "Newer than the installed version (%@).", "比已安装的版本（%@）更新。"),
    "Bản này cũ hơn bản đang cài (\\(target.versionText)). Hạ cấp có thể làm ứng dụng không đọc được dữ liệu mới.": (
        "Bản này cũ hơn bản đang cài (%@). Hạ cấp có thể làm ứng dụng không đọc được dữ liệu mới.",
        "This is older than the installed version (%@). After a downgrade the app may not read its newer data.",
        "此版本比已安装的版本（%@）更旧。降级后应用可能无法读取较新的数据。"),
    "Bản đang chạy và dữ liệu chỉ bị thay sau khi bản mới giải nén và ký xong. Lỗi hoặc huỷ giữa chừng sẽ giữ nguyên bản cũ.": (
        "The installed copy and its data are replaced only once the new one is unpacked and signed. An error or a cancel midway keeps the old copy.",
        "只有在新版本解压并签名完成后才会替换已安装的版本和数据。中途出错或取消会保留旧版本。"),
    "Bắt đầu mới": ("Start Fresh", "全新开始"),
    "Bỏ khoá \\(name)": ("Bỏ khoá %@", "Unlock %@", "解锁 %@"),
    "Bộ chạy IPA": ("IPA Runtime", "IPA 运行环境"),
    "Bộ chạy IPA dùng mã nguồn zContainer (bản LiveContainer chỉnh cho Zeus), nhánh zcontainer, commit d166a95.": (
        "The IPA runtime uses zContainer's source code (LiveContainer adapted for Zeus), branch zcontainer, commit d166a95.",
        "IPA 运行环境使用 zContainer 的源代码（为 Zeus 修改的 LiveContainer），zcontainer 分支，提交 d166a95。"),
    "Chi tiết": ("Details", "详情"),
    "Chưa có": ("None", "无"),
    "Chưa có bộ chạy IPA": ("No IPA Runtime", "没有 IPA 运行环境"),
    "Chưa có chứng chỉ để ký.": ("There is no certificate to sign with.", "没有可用于签名的证书。"),
    "Chưa có ứng dụng IPA": ("No IPA Apps Yet", "还没有 IPA 应用"),
    "Chưa kiểm tra được": ("Not checked yet", "尚未能检查"),
    "Chưa mở": ("Never", "从未打开"),
    "Chưa xác nhận được gia hạn: hạn của Extension chưa đổi. Hãy mở Zeus → Library → Refresh All rồi quay lại đây.": (
        "The renewal is not confirmed: Extension's expiry date has not changed. Open Zeus → Library → Refresh All, then come back here.",
        "无法确认续期：Extension 的到期时间未改变。请打开 Zeus → Library → Refresh All，然后回到这里。"),
    "Chưa xác định": ("Unknown", "未确定"),
    "Chưa xác định (không đọc được embedded.mobileprovision).": (
        "Unknown (embedded.mobileprovision cannot be read).", "未确定（无法读取 embedded.mobileprovision）。"),
    "Chưa được phép gửi thông báo. Hãy bật thông báo cho Extension trong Cài đặt của iPhone.": (
        "Notifications are not allowed. Turn on notifications for Extension in the iPhone's Settings.",
        "未允许发送通知。请在 iPhone 的“设置”中为 Extension 开启通知。"),
    "Chạy phím tắt “\\(renewal.shortcutName)”": ("Chạy phím tắt “%@”", "Run Shortcut “%@”", "运行快捷指令“%@”"),
    "Chạy thử": ("Test Run", "试运行"),
    "Chế độ mở": ("Open Mode", "打开方式"),
    "Chỉ app cần xử lý": ("Only Apps Needing Attention", "仅需要处理的应用"),
    "Chỉ cài IPA mà bạn tin cậy. Ứng dụng chạy trong cùng môi trường có thể truy cập dữ liệu dùng chung. Một số tính năng như thông báo đẩy hoặc tiện ích mở rộng có thể không hoạt động.": (
        "Only install IPAs you trust. Apps run in the same environment and can reach shared data. Some features, such as push notifications or app extensions, may not work.",
        "只安装你信任的 IPA。应用在同一环境中运行，可以访问共享数据。推送通知或应用扩展等部分功能可能无法使用。"),
    "Chỉ nhập chứng chỉ chính đã ký Extension (cùng team), khi Zeus không gửi kèm. Mật khẩu chỉ dùng trên máy này; Extension không hỏi mật khẩu Apple ID và không tạo hay thu hồi chứng chỉ.": (
        "Only import the very certificate that signed Extension (same team), when Zeus did not include it. The password stays on this device; Extension never asks for your Apple ID password and never creates or revokes certificates.",
        "仅在 Zeus 未附带证书时，导入签署 Extension 的同一证书（同一团队）。密码只在本机使用；Extension 不会询问 Apple ID 密码，也不会创建或吊销证书。"),
    "Chỉ đổi tên trong thư viện này, không đổi ứng dụng.": (
        "Only changes the name in this library, not the app.", "只更改此资料库中的名称，不更改应用本身。"),
    "Chọn tệp khác": ("Choose Another File", "选择其他文件"),
    "Chứng chỉ": ("Certificate", "证书"),
    "Chứng chỉ không khớp: team \\(team), còn Extension do team \\(own) ký.": (
        "Chứng chỉ không khớp: team %@, còn Extension do team %@ ký.",
        "Certificate mismatch: it belongs to team %@, but team %@ signed Extension.",
        "证书不匹配：证书属于团队 %@，而 Extension 由团队 %@ 签名。"),
    "Chứng chỉ ký": ("Signing Certificate", "签名证书"),
    "Chứng chỉ ký ứng dụng": ("App Signing Certificate", "应用签名证书"),
    "Chứng chỉ đã bị thu hồi.": ("The certificate has been revoked.", "证书已被吊销。"),
    "Chữ ký": ("Signature", "签名"),
    "Chữ ký của Extension": ("Extension's Signature", "Extension 的签名"),
    "Cài": ("Install", "安装"),
    "Cài lúc": ("Installed", "安装时间"),
    "Cài thành ứng dụng riêng": ("Install as a Separate App", "作为独立应用安装"),
    "Cài tệp IPA": ("Install an IPA File", "安装 IPA 文件"),
    "Cài từ màn xem trước của Extension (không hỏi lại), chuỗi chữ của zContainer nằm trong bảng riêng, nhóm keychain theo Bundle ID của Extension.": (
        "Installs from Extension's own preview (no second question), keeps zContainer's texts in a table of their own, and names the keychain groups after Extension's bundle ID.",
        "从 Extension 自己的预览界面安装（不再重复询问），zContainer 的文字存放在单独的表中，钥匙串组按 Extension 的 Bundle ID 命名。"),
    "Cài đặt IPA": ("IPA Settings", "IPA 设置"),
    "Cài ứng dụng": ("Install App", "安装应用"),
    "Cài ứng dụng bạn tự build hoặc được phép dùng, từ tệp .ipa trong Tệp hoặc iCloud Drive.": (
        "Install apps you built yourself or are allowed to use, from .ipa files in Files or iCloud Drive.",
        "从“文件”或 iCloud 云盘中的 .ipa 文件安装你自己构建或获准使用的应用。"),
    "Cài ứng dụng từ tệp IPA": ("Install an App from an IPA File", "从 IPA 文件安装应用"),
    "Cài, mở và quản lý ứng dụng từ tệp IPA.": ("Install, open and manage apps from IPA files.", "通过 IPA 文件安装、打开和管理应用。"),
    "Cách tạo phím tắt": ("How to Make the Shortcut", "如何创建快捷指令"),
    "Còn 24 giờ. Mở Extension → Tiện ích → Ứng dụng IPA → Gia hạn toàn bộ.": (
        "24 hours left. Open Extension → Tools → IPA Apps → Renew All.", "还剩 24 小时。打开 Extension → 工具 → IPA 应用 → 全部续期。"),
    "Còn dưới 48 giờ. Hãy gia hạn sớm để Extension không bị khoá.": (
        "Less than 48 hours left. Renew soon so Extension keeps opening.", "剩余不到 48 小时。请尽快续期，以免 Extension 无法打开。"),
    "Còn hiệu lực tới \\($0.formatted(date: .abbreviated, time: .omitted)).": (
        "Còn hiệu lực tới %@.", "Valid until %@.", "有效期至 %@。"),
    "Còn hiệu lực.": ("Valid.", "有效。"),
    "Còn hợp lệ": ("Still Valid", "仍然有效"),
    "Có": ("Yes", "是"),
    "Có phần mở rộng LiveProcess.": ("The LiveProcess extension is there.", "有 LiveProcess 扩展。"),
    "Có trong bản Extension này.": ("Included in this Extension build.", "包含在此 Extension 版本中。"),
    "Công sức chính thuộc về các tác giả LiveContainer và zContainer. zContainer không do LiveContainer phát hành hay hỗ trợ.": (
        "The credit goes to the authors of LiveContainer and zContainer. zContainer is not made or supported by the LiveContainer project.",
        "主要功劳归于 LiveContainer 和 zContainer 的作者。zContainer 并非由 LiveContainer 项目发布或支持。"),
    "Cùng phiên bản với bản đang cài: ứng dụng sẽ được cài lại.": (
        "Same version as the installed one: the app will be reinstalled.", "与已安装的版本相同：应用将被重新安装。"),
    "Cần ký lại": ("Needs Signing", "需要重新签名"),
    "Cập nhật": ("Update", "更新"),
    "Cập nhật từ tệp": ("Update from File", "从文件更新"),
    "Cập nhật và giữ dữ liệu: \\(app.name) \\(app.versionText)": (
        "Cập nhật và giữ dữ liệu: %@ %@", "Update and keep data: %@ %@", "更新并保留数据：%@ %@"),
    "Của Zeus": ("From Zeus", "来自 Zeus"),
    "Của Zeus.": ("From Zeus.", "来自 Zeus。"),
    "Danh sách": ("List", "列表"),
    "Dung lượng": ("Size", "大小"),
    "Dung lượng tệp": ("File Size", "文件大小"),
    "Duyệt mọi ứng dụng đã cài, kể cả ứng dụng đang bị lọc; chỉ ký những ứng dụng iOS không còn chấp nhận chữ ký.": (
        "Goes through every installed app, filtered ones included, and only signs the apps whose signature iOS no longer accepts.",
        "检查所有已安装的应用（包括被筛选掉的），只为 iOS 不再接受签名的应用重新签名。"),
    "Dùng chứng chỉ Zeus gửi kèm": ("Use the Certificate Zeus Included", "使用 Zeus 附带的证书"),
    "Dùng lại dữ liệu cũ (\\(data.name))": ("Dùng lại dữ liệu cũ (%@)", "Use Earlier Data (%@)", "使用之前的数据（%@）"),
    "Dữ liệu": ("Data", "数据"),
    "Dữ liệu từ lần cài trước": ("Data from an Earlier Install", "之前安装留下的数据"),
    "Extension hết hạn": ("Extension Expires", "Extension 到期"),
    "Extension sắp hết hạn": ("Extension Expires Soon", "Extension 即将到期"),
    "Gia hạn Extension": ("Renew Extension", "续期 Extension"),
    "Gia hạn Zeus": ("Renew Zeus", "Zeus 续期"),
    "Gia hạn qua Zeus": ("Renewing with Zeus", "通过 Zeus 续期"),
    "Gia hạn toàn bộ": ("Renew All", "全部续期"),
    "Giao diện của Extension chạy thay giao diện zContainer; khởi động, ký và chạy ứng dụng giữ nguyên.": (
        "Extension's own interface runs instead of zContainer's; starting, signing and running apps are unchanged.",
        "运行的是 Extension 自己的界面，而不是 zContainer 的界面；启动、签名和运行应用的方式保持不变。"),
    "Giấy phép": ("License", "许可证"),
    "Giới thiệu": ("About", "关于"),
    "Giới thiệu bộ chạy IPA": ("About the IPA Runtime", "关于 IPA 运行环境"),
    "Giữ dữ liệu: khi cài lại ứng dụng này, bạn có thể dùng lại dữ liệu cũ.": (
        "Keeping the data: when you install this app again, you can use its earlier data.", "保留数据：再次安装此应用时，可以继续使用之前的数据。"),
    "Gói bị đặt mật khẩu (ZIP mã hoá), không giải nén được.": (
        "The package is password-protected (encrypted ZIP) and cannot be unpacked.", "安装包设有密码（加密 ZIP），无法解压。"),
    "Gói có liên kết tượng trưng (\\(path)), nên không được cài.": (
        "Gói có liên kết tượng trưng (%@), nên không được cài.",
        "The package holds a symbolic link (%@), so it is not installed.", "安装包含有符号链接（%@），因此不予安装。"),
    "Gói có nhiều ứng dụng trong Payload, không biết cài ứng dụng nào.": (
        "The package holds several apps in Payload, so it is unclear which to install.", "安装包的 Payload 中有多个应用，无法确定安装哪一个。"),
    "Gói có đường dẫn không an toàn (\\(path)), nên không được cài.": (
        "Gói có đường dẫn không an toàn (%@), nên không được cài.",
        "The package holds an unsafe path (%@), so it is not installed.", "安装包含有不安全的路径（%@），因此不予安装。"),
    "Gói dùng kiểu nén không hỗ trợ.": ("The package uses an unsupported compression.", "安装包使用了不受支持的压缩方式。"),
    "Gói thiếu tệp chạy \\(name).": ("Gói thiếu tệp chạy %@.", "The package lacks the executable %@.", "安装包缺少可执行文件 %@。"),
    "Gỡ \\(name)?": ("Gỡ %@?", "Remove %@?", "移除 %@？"),
    "Gỡ và giữ dữ liệu": ("Remove and Keep Data", "移除并保留数据"),
    "Gỡ ứng dụng": ("Remove App", "移除应用"),
    "Hạn: Chưa xác định": ("Expiry: Unknown", "到期时间：未确定"),
    "Hết hạn": ("Expires", "到期"),
    "Hết hạn \\(expires.formatted(date: .abbreviated, time: .shortened))": (
        "Hết hạn %@", "Expires %@", "到期 %@"),
    "Hồ sơ cấp phép": ("Provisioning Profile", "描述文件"),
    "Hồ sơ cấp phép (Extension)": ("Provisioning Profile (Extension)", "描述文件（Extension）"),
    "Hợp lệ": ("Valid", "有效"),
    "Info.plist của ứng dụng không hợp lệ (thiếu \\(key)).": (
        "Info.plist của ứng dụng không hợp lệ (thiếu %@).",
        "The app's Info.plist is invalid (%@ is missing).", "应用的 Info.plist 无效（缺少 %@）。"),
    "Khi hồ sơ hết hạn, iOS không mở Extension nữa cho tới khi Zeus gia hạn.": (
        "When the profile expires, iOS stops opening Extension until Zeus renews it.", "描述文件到期后，iOS 将无法打开 Extension，直到 Zeus 为其续期。"),
    "Khi đã có ứng dụng này": ("When This App Is Installed", "已安装此应用时"),
    "Khoá bằng Face ID": ("Lock with Face ID", "使用面容 ID 锁定"),
    "Khoá chỉ hỏi Face ID trước khi mở; ứng dụng không được cách ly như một ứng dụng cài riêng.": (
        "The lock only asks for Face ID before opening; the app is not isolated like a separately installed app.",
        "锁定只会在打开前要求面容 ID；应用不会像单独安装的应用那样被隔离。"),
    "Không": ("No", "否"),
    "Không chạy được": ("Cannot Run", "无法运行"),
    "Không cài được": ("Could Not Install", "无法安装"),
    "Không cài được ứng dụng.": ("The app could not be installed.", "无法安装应用。"),
    "Không có kết quả": ("No Results", "无结果"),
    "Không có phần mở rộng LiveProcess: chỉ mở toàn màn hình.": (
        "No LiveProcess extension: apps open full screen only.", "没有 LiveProcess 扩展：只能全屏打开。"),
    "Không có ứng dụng nào cần ký lại.": ("No app needs signing.", "没有需要重新签名的应用。"),
    "Không có ứng dụng nào khớp tìm kiếm hoặc bộ lọc.": ("No app matches the search or the filter.", "没有符合搜索或筛选条件的应用。"),
    "Không có: ứng dụng vẫn chạy, nhưng không mở được trong cửa sổ.": (
        "None: apps still run, but cannot open in a window.", "无：应用仍可运行，但不能在窗口中打开。"),
    "Không cần phím tắt để cài hay mở ứng dụng; nếu không dùng, mở Zeus → Library → Refresh All.": (
        "The shortcut is not needed to install or open apps; without it, open Zeus → Library → Refresh All.",
        "安装或打开应用不需要快捷指令；不使用时，请打开 Zeus → Library → Refresh All。"),
    "Không dùng lại được dữ liệu cũ: \\(error)": (
        "Không dùng lại được dữ liệu cũ: %@", "The earlier data could not be used: %@", "无法使用之前的数据：%@"),
    "Không dùng được chứng chỉ Zeus gửi kèm.": ("The certificate Zeus included cannot be used.", "无法使用 Zeus 附带的证书。"),
    "Không hỏi được Apple (cần mạng).": ("Apple could not be asked (needs a connection).", "无法询问 Apple（需要网络）。"),
    "Không ký (cần JIT)": ("Not Signed (needs JIT)", "不签名（需要 JIT）"),
    "Không mở được Phím tắt.": ("Shortcuts could not be opened.", "无法打开快捷指令。"),
    "Không thấy ứng dụng trong gói (thiếu Payload/*.app).": (
        "No app found in the package (Payload/*.app is missing).", "安装包中没有应用（缺少 Payload/*.app）。"),
    "Không đọc được chữ ký.": ("The signature cannot be read.", "无法读取签名。"),
    "Không đọc được hồ sơ cấp phép của Extension (embedded.mobileprovision). Hãy xem hạn trong Zeus.": (
        "Extension's provisioning profile (embedded.mobileprovision) cannot be read. See the expiry date in Zeus.",
        "无法读取 Extension 的描述文件（embedded.mobileprovision）。请在 Zeus 中查看到期时间。"),
    "Không đọc được tệp chứng chỉ.": ("The certificate file cannot be read.", "无法读取证书文件。"),
    "Không đọc được tệp. Có thể tệp chưa tải xong từ iCloud hoặc đã bị xoá.": (
        "The file cannot be read. It may not be downloaded from iCloud yet, or it was deleted.", "无法读取文件。文件可能尚未从 iCloud 下载完成，或已被删除。"),
    "Không đủ dung lượng trống: cần khoảng \\(ByteCountFormatter.string(fromByteCount: need, countStyle: .file)).": (
        "Không đủ dung lượng trống: cần khoảng %@.", "Not enough free space: about %@ is needed.", "可用空间不足：大约需要 %@。"),
    "Kiến trúc": ("Architecture", "架构"),
    "Kiểm tra chữ ký": ("Check Signatures", "检查签名"),
    "Kiểm tra lại": ("Check Again", "重新检查"),
    "Kiểm tra thiết lập": ("Check Setup", "检查设置"),
    "Kiểm tra và ký lại app cần thiết": ("Check and Sign Apps That Need It", "检查并重新签名需要的应用"),
    "Kích thước sau khi giải nén bất thường, gói có thể bị hỏng hoặc độc hại.": (
        "The unpacked size is abnormal: the package may be broken or harmful.", "解压后的大小异常，安装包可能已损坏或有害。"),
    "Ký không cần JIT": ("Signing without JIT", "无需 JIT 的签名"),
    "Ký lại": ("Sign Again", "重新签名"),
    "Ký thử thành công, iOS chấp nhận chữ ký.": ("The test signing worked and iOS accepts the signature.", "测试签名成功，iOS 接受该签名。"),
    "Lưới": ("Grid", "网格"),
    "Lần mở trước không thành công": ("The Last Open Failed", "上次打开失败"),
    "Mật khẩu chứng chỉ": ("Certificate Password", "证书密码"),
    "Mật khẩu của tệp .p12, không phải mật khẩu Apple ID.": (
        "The password of the .p12 file, not your Apple ID password.", ".p12 文件的密码，而不是 Apple ID 密码。"),
    "Mặc định": ("Default", "默认"),
    "Một thông báo trên iPhone này, 24 giờ trước khi Extension hết hạn. Lịch nhắc tự đổi khi hạn đổi.": (
        "One notification on this iPhone, 24 hours before Extension expires. It moves by itself when the date changes.",
        "在 Extension 到期前 24 小时，在此 iPhone 上发送一条通知。到期时间改变时，提醒会自动调整。"),
    "Mở": ("Open", "打开"),
    "Mở Zeus": ("Open Zeus", "打开 Zeus"),
    "Mở \\(library.name(of: app))": ("Mở %@", "Open %@", "打开 %@"),
    "Mở \\(name(of: app))": ("Mở %@", "Open %@", "打开 %@"),
    "Mở gần nhất": ("Last Opened", "最近打开"),
    "Mở gần đây": ("Recently Opened", "最近打开"),
    "Mở toàn màn hình": ("Open Full Screen", "全屏打开"),
    "Mở trong cửa sổ": ("Open in a Window", "在窗口中打开"),
    "Mở ứng dụng": ("Opening Apps", "打开应用"),
    "Nguồn": ("Source", "来源"),
    "Nhập": ("Import", "导入"),
    "Nhập chứng chỉ (.p12)": ("Import Certificate (.p12)", "导入证书（.p12）"),
    "Nhắc trước hạn 24 giờ": ("Remind 24 Hours Before", "到期前 24 小时提醒"),
    "Phím tắt báo lỗi.": ("The shortcut reported an error.", "快捷指令报告了错误。"),
    "Phím tắt báo lỗi: \\($0)": ("Phím tắt báo lỗi: %@", "The shortcut reported an error: %@", "快捷指令报告了错误：%@"),
    "Phím tắt cần tác vụ “Refresh All Apps” của Zeus (thiết lập trong Cài đặt IPA). Nếu chưa có, mở Zeus → Library → Refresh All. Mở được Phím tắt chưa có nghĩa là đã gia hạn: Extension sẽ đọc lại hạn khi bạn quay lại.": (
        "The shortcut needs Zeus's “Refresh All Apps” action (set up in IPA Settings). Without it, open Zeus → Library → Refresh All. Opening Shortcuts does not mean it renewed: Extension reads the date again when you come back.",
        "快捷指令需要 Zeus 的“Refresh All Apps”操作（在 IPA 设置中设置）。如果还没有，请打开 Zeus → Library → Refresh All。打开快捷指令并不代表已续期：回来时 Extension 会重新读取到期时间。"),
    "Phím tắt đã bị huỷ, chưa gia hạn gì.": ("The shortcut was cancelled; nothing was renewed.", "快捷指令已取消，未进行任何续期。"),
    "Quyền": ("Entitlements", "权限"),
    "Quản lý": ("Manage", "管理"),
    "Sau khi Zeus gia hạn, hãy kiểm tra lại trước khi ký. Ứng dụng còn hợp lệ được bỏ qua; ký lại ứng dụng không đổi hạn của Extension.": (
        "After Zeus renews, check again before signing. Valid apps are skipped; signing apps does not change Extension's expiry.",
        "Zeus 续期后，请在签名前重新检查。仍有效的应用会被跳过；为应用重新签名不会改变 Extension 的到期时间。"),
    "Sau khi giải nén": ("Unpacked", "解压后"),
    "Sắp xếp": ("Sort", "排序"),
    "Thay đổi trong Extension": ("Changes in Extension", "Extension 中的更改"),
    "Theo mặc định": ("Default", "默认"),
    "Thiếu chứng chỉ": ("No Certificate", "缺少证书"),
    "Thiếu chứng chỉ để ký": ("No certificate to sign with", "缺少签名证书"),
    "Thiếu chứng chỉ. Zeus chưa gửi kèm chứng chỉ cho bản Extension này: hãy nhập chứng chỉ trong Cài đặt IPA.": (
        "No certificate. Zeus did not include one with this Extension build: import the certificate in IPA Settings.",
        "缺少证书。Zeus 没有为此 Extension 版本附带证书：请在 IPA 设置中导入证书。"),
    "Thiếu chứng chỉ: nhập chứng chỉ đã ký Extension trong Cài đặt IPA. Chứng chỉ không khớp team: ứng dụng ký bằng nó sẽ không mở được.": (
        "No certificate: import the certificate that signed Extension in IPA Settings. A certificate of another team: apps signed with it will not open.",
        "缺少证书：请在 IPA 设置中导入签署 Extension 的证书。证书团队不匹配：用它签名的应用将无法打开。"),
    "Thử lại các ứng dụng chưa xong": ("Retry the Unfinished Apps", "重试未完成的应用"),
    "Toàn màn hình": ("Full Screen", "全屏"),
    "Toàn màn hình: ứng dụng chiếm cả màn hình như một ứng dụng thường; dùng nút nổi Trang chủ để quay về thư viện. Mỗi ứng dụng có thể chọn riêng trong phần chi tiết.": (
        "Full screen: the app fills the screen like any app; use its floating Home button to come back to the library. Each app can have its own choice in its details.",
        "全屏：应用像普通应用一样占满屏幕；使用浮动的主页按钮返回资料库。每个应用都可以在详情中单独选择。"),
    "Trong cửa sổ": ("In a Window", "在窗口中"),
    "Tên": ("Name", "名称"),
    "Tên hoặc Bundle ID": ("Name or Bundle ID", "名称或 Bundle ID"),
    "Tên hồ sơ": ("Profile Name", "描述文件名称"),
    "Tên phím tắt": ("Shortcut Name", "快捷指令名称"),
    "Tạo lúc": ("Created", "创建时间"),
    "Tệp chạy của ứng dụng không phải chương trình iOS.": ("The app's executable is not an iOS program.", "应用的可执行文件不是 iOS 程序。"),
    "Tệp này không phải gói IPA hợp lệ (không phải tệp ZIP).": (
        "This file is not a valid IPA package (not a ZIP file).", "此文件不是有效的 IPA 安装包（不是 ZIP 文件）。"),
    "Tệp này là \\(package.name) (\\(package.bundleID)), không phải bản của \\(expecting.name) (\\(expecting.bundleID)).": (
        "Tệp này là %@ (%@), không phải bản của %@ (%@).",
        "This file is %@ (%@), not a version of %@ (%@).", "此文件是 %@（%@），而不是 %@（%@）的版本。"),
    "Tệp quá lớn để cài.": ("The file is too large to install.", "文件太大，无法安装。"),
    "Xem chi tiết chữ ký": ("Shows the signature details", "查看签名详情"),
    "Xoá bộ lọc": ("Clear Filters", "清除筛选"),
    "Xoá cả ứng dụng và dữ liệu": ("Delete App and Data", "删除应用和数据"),
    "Zeus có thể làm mới tất cả ứng dụng do Zeus quản lý, kể cả các ứng dụng khác ngoài Extension.": (
        "Zeus may refresh every app it manages, including apps other than Extension.", "Zeus 可能会刷新它管理的所有应用，包括 Extension 以外的其他应用。"),
    "iOS tối thiểu": ("Minimum iOS", "最低 iOS 版本"),
    "zContainer và LiveContainer phát hành theo GNU Affero General Public License v3.0. Bản Extension có bộ chạy này cũng theo giấy phép đó; mã nguồn đầy đủ được giữ cùng bản build. Phần mềm không kèm bảo hành.": (
        "zContainer and LiveContainer are released under the GNU Affero General Public License v3.0. An Extension build with this runtime is under that license too; its complete source code is kept with the build. The software comes with no warranty.",
        "zContainer 和 LiveContainer 依据 GNU Affero 通用公共许可证 v3.0 发布。包含此运行环境的 Extension 版本同样遵循该许可证；完整源代码与构建一同保存。本软件不提供任何担保。"),
    "Đang bận, để sau": ("Busy, Left for Later", "正忙，稍后处理"),
    "Đang có thao tác khác (cài, ký hoặc mở ứng dụng). Hãy thử lại sau.": (
        "Something else is running (installing, signing or opening an app). Try again later.", "正在进行其他操作（安装、签名或打开应用）。请稍后再试。"),
    "Đang giải nén…": ("Unpacking…", "正在解压…"),
    "Đang hoàn tất…": ("Finishing…", "正在完成…"),
    "Đang kiểm tra \\(run.done + 1)/\\(max(run.total, 1))…": (
        "Đang kiểm tra %lld/%lld…", "Checking %lld/%lld…", "正在检查 %lld/%lld…"),
    "Đang kiểm tra gói…": ("Checking the package…", "正在检查安装包…"),
    "Đang kiểm tra…": ("Checking…", "正在检查…"),
    "Đang ký…": ("Signing…", "正在签名…"),
    "Đang đọc tệp…": ("Reading the file…", "正在读取文件…"),
    "Đã cài (\\(library.apps.count))": ("Đã cài (%lld)", "Installed (%lld)", "已安装（%lld）"),
    "Đã cài \\(app.name)": ("Đã cài %@", "%@ Installed", "已安装 %@"),
    "Đã cài ứng dụng này": ("This App Is Installed", "已安装此应用"),
    "Đã dùng lại chứng chỉ Zeus gửi kèm Extension.": (
        "The certificate Zeus included with Extension is in use again.", "已重新使用 Zeus 随 Extension 附带的证书。"),
    "Đã ghim": ("Pinned", "已置顶"),
    "Đã gia hạn tới \\(date.formatted(date: .abbreviated, time: .shortened)).": (
        "Đã gia hạn tới %@.", "Renewed until %@.", "已续期至 %@。"),
    "Đã gia hạn.": ("Renewed.", "已续期。"),
    "Đã hết hạn.": ("Expired.", "已到期。"),
    "Đã khoá": ("Locked", "已锁定"),
    "Đã ký": ("Signed", "已签名"),
    "Đã ký lại và iOS chấp nhận chữ ký.": ("Signed again, and iOS accepts the signature.", "已重新签名，iOS 接受该签名。"),
    "Đã ký nhưng iOS chưa chấp nhận chữ ký.": ("Signed, but iOS does not accept the signature yet.", "已签名，但 iOS 尚未接受该签名。"),
    "Đã lưu chứng chỉ. Hãy chạy Kiểm tra thiết lập.": ("Certificate saved. Run Check Setup.", "证书已保存。请运行“检查设置”。"),
    "Đã nhập": ("Imported", "已导入"),
    "Đã nhập.": ("Imported.", "已导入。"),
    "Đổi tên hiển thị": ("Rename", "重命名"),
    "Đừng thoát Extension cho tới khi xong.": ("Don't leave Extension until it is done.", "完成前请不要退出 Extension。"),
    "Ứng dụng": ("App", "应用"),
    "Ứng dụng IPA": ("IPA Apps", "IPA 应用"),
    "Ứng dụng cần iOS \\(v) trở lên.": ("Ứng dụng cần iOS %@ trở lên.", "The app needs iOS %@ or later.", "该应用需要 iOS %@ 或更高版本。"),
    "Ứng dụng không có bản arm64 nên không chạy được trên iPhone này.": (
        "The app has no arm64 build, so it cannot run on this iPhone.", "该应用没有 arm64 版本，无法在此 iPhone 上运行。"),
    "Ứng dụng không dùng chữ ký (32-bit hoặc đặt không ký).": (
        "The app uses no signature (32-bit, or set not to be signed).", "该应用不使用签名（32 位，或设置为不签名）。"),
    "Ứng dụng trong Extension": ("Apps in Extension", "Extension 中的应用"),
    "Ứng dụng trong gói thiếu Info.plist.": ("The app in the package has no Info.plist.", "安装包中的应用缺少 Info.plist。"),
    "Ứng dụng đã bị mã hoá (bản tải từ App Store), không chạy được. Hãy dùng bản IPA bạn tự build.": (
        "The app is encrypted (an App Store copy) and cannot run. Use an IPA you built yourself.", "该应用已加密（来自 App Store 的版本），无法运行。请使用你自己构建的 IPA。"),
    "Ứng dụng đã được gỡ": ("The App Was Removed", "应用已被移除"),
    "Ứng dụng được ký bằng chứng chỉ đã lưu trong Extension. Ký lại không đổi hạn của Extension: hạn đó do Zeus gia hạn.": (
        "Apps are signed with the certificate stored in Extension. Signing again does not change Extension's expiry: Zeus renews that.",
        "应用使用 Extension 中保存的证书签名。重新签名不会改变 Extension 的到期时间：该时间由 Zeus 续期。"),
}
