# Extension cho iOS

App iOS gốc của **Extension** (thinhnd.id.vn/extension). Mở app không cần đăng nhập: menu mặc định là Tiện ích và
Cài đặt. Trong Tiện ích: Chat (hộp thư chung cho Facebook Page, Telegram và Zalo cá nhân) và Chi tiêu cá nhân, mỗi
cái mở một menu riêng và cần tài khoản; tải video TikTok / Facebook thì ai cũng dùng được. Trang mở đầu chọn trong
Cài đặt → Trang mặc định; nút Trang chủ của Chat (chạm rồi xác nhận, hoặc nhấn giữ: rung rồi thoát) và của Chi tiêu (chạm rồi xác nhận) về
Tiện ích.
App dùng chung tài khoản và API với web
(`D:\Tool\ExtensionApi`, gọi qua `https://thinhnd.id.vn/api`). App không lên App Store: GitHub Actions build ra
file `ExtensionIOS.ipa` (ký ad hoc), rồi cài bằng Zeus (hoặc app sideload khác), app đó ký lại bằng chứng chỉ của
người cài. Tiện ích → Ứng dụng IPA chạy được app từ tệp `.ipa` ngay trong Extension (bộ chạy zContainer, AGPL-3.0:
`tools/runtime/README.md`).

**Chat đang ẩn** (từ 23/12/2026): không còn trên Tiện ích, menu, Cài đặt (kênh, tag, gói Chat, thông báo, hình nền, khoá
chức năng, trang mặc định); app cũng không kết nối và không báo tin nhắn. Code vẫn nằm trong `Features/Chat`. Muốn hiện lại:
tìm `CHAT-HIDDEN` trong `Extension/` và `tools/strings.py`, bỏ comment ở từng chỗ, rồi chạy `python tools/strings.py`.

- Swift 6, SwiftUI, iOS 26 trở lên, build bằng Xcode 27 (giao diện Liquid Glass của iOS 27). Không WebView, không
  thư viện ngoài.
- Dự án Xcode sinh từ `project.yml` bằng XcodeGen trên máy Mac của GitHub, nên không commit `.xcodeproj`.
- Chi tiết kỹ thuật (kiến trúc, đăng nhập, realtime, giới hạn khi cài bằng SideStore): `D:\Tool\docs\APP-IOS.md`.

## Cấu trúc

```
project.yml                  XcodeGen: target, iOS 26, Swift 6 (mặc định MainActor), không ký
.github/workflows/build.yml  Mac của GitHub (Xcode 27): test trên simulator rồi build IPA arm64 chưa ký
Extension/
  App/                       khung app: điểm vào (RootView), AppDelegate (xoay màn hình), AppModel (dùng chung),
                             AppRouter (menu chung / Chat / Chi tiêu, trang mặc định, khoá chức năng), MainTabs
                             (menu chung), Menu (mục trên menu)
  Core/                      dùng chung, không thuộc tính năng nào
    Auth/                    AuthStore (đăng nhập, tài khoản), User, DeviceLock (Face ID / mật mã), FeatureLock
                             (chức năng nào cần Face ID, màn khoá; thêm chức năng mới = thêm một case)
    Networking/              APIClient (token, tự làm mới), APIError, JSON (ngày giờ), EventStream (SSE)
    Storage/                 Keychain (refresh token), Cache (SwiftData: mở app là thấy ngay)
    Design/                  Metrics (khoảng cách, kích thước, bề rộng tối đa, bo góc), Components (avatar, ô biểu tượng,
                             nút con mắt, số đếm, bảng màu, màn trống, lề thẻ), HomeButton (Trang chủ của menu riêng), FlowLayout (xuống dòng như chữ), Palette (màu cho tag / danh mục),
                             Haptics (rung), Appearance (giao diện, ngôn ngữ), AmountField (ô nhập số tiền), ảnh mạng, video,
                             lưu Ảnh
    Support/                 Bundle (chữ theo ngôn ngữ app, số phiên bản), Money (số tiền theo ngôn ngữ app)
  Features/                  mỗi tính năng một thư mục
    Auth/                    màn đăng nhập / tạo tài khoản (sheet khi cần), lời mời đăng nhập
    Chat/                    ChatScreen (Chat tách riêng, nút Trang chủ tròn góc dưới phải), ChatStore, ChatModels,
                             ChatRoute, ChatComponents (nhãn nền tảng, tag, ngày giờ)
      Inbox/  Thread/        hộp thư (dòng hội thoại, bộ lọc, đoạn chat ẩn, tìm kiếm), hội thoại
      Connections/ Tags/ Plan/  kết nối kênh, tag, gói Chat
      Alerts/                thông báo tin nhắn (tắt được trong Cài đặt → Chat), làm mới nền
      Wallpaper/             hình nền hội thoại
    Expenses/                Chi tiêu cá nhân: ExpenseTabs (menu riêng, Trang chủ góc trên trái),
                             ExpenseStore, ExpenseModels (lưu trên server: API /expenses của ExtensionApi)
      Entry/                 Ghi chi (màn mặc định), form sửa khoản chi / thêm tiền
      History/  Report/      Khoản chi; Báo cáo và biểu đồ
      Cycles/                danh sách chu kỳ, một chu kỳ, tạo / dừng chu kỳ
      Categories/            danh mục (mở từ Cài đặt)
      Components/            ống heo, nhãn danh mục, thẻ số dư, lịch sử, Money+Expenses (tiền vào / ra, tên tháng)
      Salary/                tab Mở rộng → Quản lý lương: danh sách năm, một năm (tổng, biểu đồ 12 tháng, các
                             tháng), nhập / sửa / xoá một tháng (lương, gửi về nhà, tiền thuê nhà); số tiền ẩn *** tới
                             khi bấm con mắt và quét Face ID, ẩn lại khi app vào nền hay rời tab. SalaryStore,
                             SalaryModels (API /expenses/salary); thống kê riêng, không cộng vào chu kỳ chi tiêu
    Rubik/                   Rubik (một trang trong Tiện ích như trang tải video, không cần tài khoản): RubikScreen
                             (các loại khối và bấm giờ), mỗi khối một thư mục: Cube3/ (Cube3Screen: các cách giải,
                             CFOP đầu tiên; MethodScreen: các bước của một cách; Cube3Methods: đọc dữ liệu;
                             Cube3Geometry + Cube3.json, CubeDiagram: vẽ khối 3×3) → Cube3/Trainer/
                             (CaseTrainerScreen: tập từng thế, chạm hình là mở thế đó trong sheet; EdgeLookupCard:
                             tra EO của ZZ) → Cube3/Methods/ (Methods.json + <Cách>/<Cách>-<Bước>.json: dữ liệu và chữ
                             3 thứ tiếng, xuất từ web bằng `python tools/rubik/export.py`; chạy lại khi web đổi dữ liệu
                             Rubik). Sau này Cube4/, Cube5/ theo cùng cách.
                             Timer/: bấm giờ giải (SolveClock: giữ 0,5 giây rồi thả để bắt đầu, chạm hoặc Space để dừng; các
                             lượt, xoá từng lượt, trung bình, bỏ lượt nhanh/chậm nhất), như web. RubikCard: thẻ dùng chung.
    BankQR/                  Mã QR chuyển khoản (không cần tài khoản Extension): BankQRScreen (số tiền, nội dung, Tạo QR),
                             BankQRCard (thẻ mã, chia sẻ và lưu ảnh, sao chép số tài khoản), ReceivingAccount (tài khoản
                             nhận tiền, chỉ lưu trong UserDefaults của máy) và ReceivingAccountSheet, BankPicker (chọn
                             ngân hàng), Bank (50 ngân hàng), TransferCode (nội dung mã theo chuẩn NAPAS, tự tạo, không
                             gọi dịch vụ nào), BankQRPicture (vẽ mã và ảnh PNG). Web có bản riêng cùng cách tạo, cùng tên
                             từng phần (extensions/bank-qr): đổi một bên thì đổi cả bên kia
    Remote/                  Điều khiển máy tính (giao thức v2, mã hoá; mô tả: D:\Tool\ExtensionRemote\PROTOCOL.md):
                             danh sách máy đã lưu, trực tuyến / ngoại tuyến, đổi tên, quên, quét QR một lần để ghép đôi,
                             tự kết nối máy dùng gần nhất (RemoteConnectScreen, RemoteFinder: Bonjour theo id máy,
                             RemoteQRScanner), máy đã lưu + id của điện thoại trong Keychain (RemoteStore), bắt tay và mã
                             hoá (RemoteProtocol, RemoteCrypto), kết nối: thử mọi địa chỉ cùng lúc, ping mỗi giây
                             (RemoteLink), tự kết nối lại khi rớt mạng / khoá máy / về nền (RemoteSession),
                             từ mạng khác (4G/5G) thì qua điểm trung chuyển trên Internet, không cần cài gì thêm
                             (RemoteRelay; máy chủ: D:\Tool\ExtensionRemote\relay); máy tính có bật Tailscale thì cũng
                             thử địa chỉ đó (RemoteTailscale),
                             giải mã H.264 (RemoteVideo), màn ngang có chuột / zoom / nút trái phải / cuộn / bàn phím / khoá màn hình
                             máy tính (RemoteScreen, RemoteSurface). App phía Windows (Rust): D:\Tool\ExtensionRemote
    IPA/                     Ứng dụng IPA: cài, mở, cập nhật, ký lại, gỡ ứng dụng từ tệp .ipa, chạy bằng bộ chạy
                             zContainer có trong app (IPARuntime: gọi EXIPABridge; IPAPackage: đọc và kiểm tra gói;
                             IPALibrary: thư viện (chạm dòng để mở app, ⓘ để xem chi tiết), thứ tự tự sắp (Cài đặt IPA),
                             tên riêng, khoá Face ID; IPARenewal: hạn của Extension, Gia hạn toàn bộ qua Phím tắt, ký lại
                             app con). Chi tiết: tools/runtime/README.md
    Tools/                   Tiện ích (trang đầu), tải video TikTok / Facebook (Download/)
    Settings/                cài đặt, tài khoản, giao diện, menu, khoá chức năng, hình nền
  Localizable.xcstrings      chữ 3 thứ tiếng (sinh bằng tools/strings.py, đừng sửa tay)
  InfoPlist.xcstrings        chữ xin quyền (3 thứ tiếng)
ExtensionTests/              test (Swift Testing): đọc dữ liệu API, bộ lọc, TikTok, mã QR Zalo, chi tiêu,
                             mã QR chuyển khoản
tools/
  strings.py                 sinh 2 file .xcstrings; dừng lại nếu có chữ trong code chưa có bản dịch
  extract.py                 liệt kê chữ trong code (strings.py dùng)
  make_icon.py               vẽ biểu tượng app 1024 px từ logo Extension
  runtime/                   bộ chạy IPA: patch zContainer, ghép vào app, entitlements, hướng dẫn (README.md)
Vendor/
  zContainer/                submodule zContainer (ghim commit d166a95, AGPL-3.0)
  zContainerBridge/          EXIPABridge: cửa duy nhất từ giao diện Extension vào bộ chạy
```

## Thêm hoặc sửa chữ

Chữ trong code viết bằng tiếng Việt, ví dụ `Text("Đã lưu")`. Sau khi thêm hoặc sửa chữ:

```powershell
python tools/strings.py
```

Nếu còn chữ chưa có bản dịch, script liệt kê ra. Thêm câu tiếng Anh và tiếng Trung vào `TEXTS` trong `tools/strings.py`
(phần IPA, điều khiển máy tính, lương, mã QR chuyển khoản: `strings_ipa.py`, `strings_remote.py`, `strings_salary.py`,
`strings_bankqr.py`) rồi chạy lại. Chữ lấy
bằng `String(localized:)` luôn kèm `bundle: .app` để theo ngôn ngữ chọn trong app. Chữ có `\(...)` cần ghi kèm khoá: `%@` cho chữ, `%lld` cho số. Thông báo lỗi `error.<MÃ>` lấy từ chữ
của web (`ext.i18n.ts`, `chat/chat.i18n.ts`), nên web thêm mã lỗi mới thì chỉ cần chạy lại script.

## Build IPA

Repo phải là **private**, vì mã nguồn không được công khai.

1. Push mã lên GitHub.
2. Chọn một trong hai cách:
   - Vào Actions → **Build IPA** → Run workflow.
   - Push một tag, ví dụ `git tag v1.0.0`, rồi `git push origin v1.0.0`. Số phiên bản lấy từ tag.
3. Khoảng 15–25 phút sau, tải `ExtensionIOS-<phiên bản>` ở phần Artifacts của lần chạy đó. File được giữ 30 ngày.
   Trong đó là `ExtensionIOS.ipa`, có sẵn bộ chạy IPA và đã ký ad hoc như zContainer. Zeus sẽ ký lại khi cài.

Lấy mã về phải kèm submodule (`git clone --recursive`, hoặc chạy `git submodule update --init --recursive`).

Workflow không tự chạy mỗi lần push, vì repo private tính phút macOS gấp 10 lần.

## Cài lên iPhone

1. Cài `ExtensionIOS.ipa` bằng Zeus.
2. Gia hạn trong Zeus (Library → Refresh All), hoặc trong app: Tiện ích → Ứng dụng IPA → ⋯ → Cài đặt IPA → Gia hạn
   toàn bộ (chạy Phím tắt của bạn).
3. Cài bản mới đè lên bản cũ vẫn giữ đăng nhập và dữ liệu, vì cùng bundle id `vn.id.thinhnd.extension`.

## Kiểm tra trước khi phát hành

- Test trong workflow phải qua (bước Tests).
- Cài lên máy thật và kiểm tra:
  - Đăng nhập và tạo tài khoản.
  - Hộp thư: nhận tin mới ngay khi đang mở app.
  - Gửi chữ, ảnh và tệp.
  - Kết nối Telegram, Zalo (QR) và Facebook Page (người dùng phải có trong danh sách thử nghiệm của app Meta).
  - Tải TikTok rồi lưu vào Ảnh.
  - Ứng dụng IPA: Kiểm tra thiết lập; cài một IPA, mở, quay lại thư viện; cập nhật bản mới vẫn giữ dữ liệu.
  - Giao diện sáng và tối, chữ to (Dynamic Type), iPad.
