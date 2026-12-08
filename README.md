# Extension cho iOS

App iOS gốc của **Extension** (thinhnd.id.vn/extension): Chat (hộp thư chung cho Facebook Page, Telegram và Zalo cá
nhân) và các tiện ích nhỏ (Chi tiêu cá nhân, tải video TikTok / Facebook). App dùng chung tài khoản và API với web
(`D:\Tool\ExtensionApi`, gọi qua `https://thinhnd.id.vn/api`). App không lên App Store: GitHub Actions build ra
file IPA **chưa ký**, rồi cài bằng SideStore (hoặc app sideload khác), app đó ký bằng Apple ID miễn phí của người cài.

- Swift 6, SwiftUI, iOS 26 trở lên, build bằng Xcode 27 (giao diện Liquid Glass của iOS 27). Không WebView, không
  thư viện ngoài.
- Dự án Xcode sinh từ `project.yml` bằng XcodeGen trên máy Mac của GitHub, nên không commit `.xcodeproj`.
- Chi tiết kỹ thuật (kiến trúc, đăng nhập, realtime, giới hạn khi cài bằng SideStore): `D:\Tool\docs\APP-IOS.md`.

## Cấu trúc

```
project.yml                  XcodeGen: target, iOS 26, Swift 6 (mặc định MainActor), không ký
.github/workflows/build.yml  Mac của GitHub (Xcode 27): test trên simulator rồi build IPA arm64 chưa ký
Extension/
  App/                       điểm vào, AppModel (dùng chung), tab, thông báo, làm mới nền
  Core/Networking/           APIClient (token, tự làm mới), Models (dữ liệu API), EventStream (SSE), APIError
  Core/Auth/AuthStore.swift  đăng nhập, đăng ký, tài khoản
  Core/Storage/              Keychain (refresh token), Cache (SwiftData: dữ liệu đệm để mở app là thấy ngay)
  Core/Design/               ảnh mạng (giải mã nền, đúng kích thước), avatar, nhãn nền tảng, lưu vào Ảnh
  Features/Auth/             màn đăng nhập / tạo tài khoản
  Features/Chat/             hộp thư, tìm kiếm, hội thoại, kết nối kênh, tag, gói Chat
  Features/Tools/            danh sách tiện ích, tải video TikTok / Facebook
  Features/Tools/Expenses/   Chi tiêu cá nhân: menu riêng (Ghi chi, Khoản chi, Báo cáo, Chu kỳ, Trang chủ), mở bằng
                             Face ID / mật mã; chu kỳ, thêm tiền, ghi chi, danh mục, biểu đồ (lưu trên server theo
                             tài khoản: API /expenses của ExtensionApi)
  Features/Settings/         cài đặt, tài khoản
  Localizable.xcstrings      chữ 3 thứ tiếng (sinh bằng tools/strings.py, đừng sửa tay)
  InfoPlist.xcstrings        chữ xin quyền (3 thứ tiếng)
ExtensionTests/              test (Swift Testing): đọc dữ liệu API, bộ lọc, TikTok, mã QR Zalo, chi tiêu
tools/
  strings.py                 sinh 2 file .xcstrings; dừng lại nếu có chữ trong code chưa có bản dịch
  extract.py                 liệt kê chữ trong code (strings.py dùng)
  make_icon.py               vẽ biểu tượng app 1024 px từ logo Extension
```

## Thêm hoặc sửa chữ

Chữ trong code viết bằng tiếng Việt, ví dụ `Text("Đã lưu")`. Sau khi thêm hoặc sửa chữ:

```powershell
python tools/strings.py
```

Nếu còn chữ chưa có bản dịch, script liệt kê ra. Thêm câu tiếng Anh và tiếng Trung vào `TEXTS` trong `tools/strings.py`
rồi chạy lại. Chữ có `\(...)` cần ghi kèm khoá: `%@` cho chữ, `%lld` cho số. Thông báo lỗi `error.<MÃ>` lấy từ chữ
của web (`ext.i18n.ts`, `chat/chat.i18n.ts`), nên web thêm mã lỗi mới thì chỉ cần chạy lại script.

## Build IPA

Repo phải là **private**, vì mã nguồn không được công khai.

1. Push mã lên GitHub.
2. Chọn một trong hai cách:
   - Vào Actions → **Build IPA** → Run workflow.
   - Push một tag, ví dụ `git tag v1.0.0`, rồi `git push origin v1.0.0`. Số phiên bản lấy từ tag.
3. Khoảng 10–15 phút sau, tải `Extension-<phiên bản>-unsigned-ipa` ở phần Artifacts của lần chạy đó. File được giữ 30
   ngày.

Workflow không tự chạy mỗi lần push, vì repo private tính phút macOS gấp 10 lần.

## Cài lên iPhone

1. Cài SideStore theo hướng dẫn của SideStore (cần máy tính một lần để ghép đôi).
2. Mở file `.ipa` bằng SideStore (Chia sẻ → SideStore, hoặc My Apps → +).
3. Apple ID miễn phí: app phải được làm mới 7 ngày một lần (SideStore tự làm khi bật Background Refresh) và mỗi Apple
   ID chạy tối đa 3 app sideload.
4. Cài bản mới đè lên bản cũ vẫn giữ đăng nhập (cùng bundle id `vn.id.thinhnd.extension`).

## Kiểm tra trước khi phát hành

- Test trong workflow phải qua (bước Tests).
- Cài lên máy thật và kiểm tra:
  - Đăng nhập và tạo tài khoản.
  - Hộp thư: nhận tin mới ngay khi đang mở app.
  - Gửi chữ, ảnh và tệp.
  - Kết nối Telegram, Zalo (QR) và Facebook Page (người dùng phải có trong danh sách thử nghiệm của app Meta).
  - Tải TikTok rồi lưu vào Ảnh.
  - Giao diện sáng và tối, chữ to (Dynamic Type), iPad.
