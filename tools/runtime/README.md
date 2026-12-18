# Bộ chạy IPA (zContainer trong Extension)

Tiện ích → **Ứng dụng IPA** cài ứng dụng từ tệp `.ipa` vào ngay trong Extension. App con chạy thật,
toàn màn hình, bằng bộ chạy của **zContainer**. zContainer là bản LiveContainer đã chỉnh cho Zeus.
Không cần cài zContainer riêng.

## Nguồn và giấy phép

- Mã nguồn: <https://github.com/getzeusapp/LiveContainer>, nhánh `zcontainer`, ghim ở commit
  `d166a95d4f2fe1af9f6aa8b8055ffdc4bfd9bfb0`. Mã nằm ở submodule `Vendor/zContainer`, gồm cả submodule con fishhook,
  litehook và OpenSSL.
- Giấy phép GNU AGPL-3.0, giống LiveContainer. Bản Extension có bộ chạy này cũng theo AGPL. Nếu chỉ tự dùng thì
  không phải làm gì thêm. Nếu đưa IPA cho người khác thì phải đưa kèm toàn bộ mã nguồn.
- Văn bản giấy phép (zContainer, OpenSSL, ElleKit, litehook…) được chép vào `Extension.app/Licenses`. Xem trong
  Cài đặt IPA → Giới thiệu.

## Cách ghép

| Thành phần | Ở đâu | Việc |
| --- | --- | --- |
| `Extension/App/RuntimeEntry.c` | Extension | Điểm vào (`-e _ExtensionMainC`). Gọi `LiveContainerMain` của zContainer. Không có bộ chạy thì vào thẳng giao diện. |
| `LiveContainerShared.framework` | zContainer | Bộ khởi động. Nếu có app được chọn mở thì biến tiến trình thành app đó. Nếu không thì gọi lại `ExtensionHostMain`, tức `main` của Swift, nên giao diện Extension chạy như cũ. |
| `LiveContainerSwiftUI.framework` | zContainer + `Vendor/zContainerBridge` | Cài, ký, mở, gỡ ứng dụng. Extension gọi qua `EXIPABridge`, không dùng giao diện của zContainer. |
| `ZSign.dylib`, `TweakLoader.dylib`, `CydiaSubstrate`, `OpenSSL` | zContainer | Ký app con và nạp vào app con. Nút nổi "Trang chủ" để quay về cũng nằm ở đây. |
| `PlugIns/LiveProcess.appex` | zContainer | Mở app trong cửa sổ. |
| `Extension/Features/IPA/` | Extension | Giao diện: thư viện, cài đặt, chi tiết, gia hạn, Cài đặt IPA. |

Những chỗ đã sửa trong zContainer nằm trong `tools/runtime/zContainer.patch` (9 tệp):

1. `LCBootstrap.m`: thêm `LCSetHostUIMain`, để chạy giao diện của app chủ thay cho giao diện zContainer.
2. `AppInstallPolicy` và `AppLaunchCoordinator.installIpaFile`: thêm `.preset`, cài theo lựa chọn đã chọn ở màn
   xem trước của Extension, không hỏi lại.
3. `Shared.swift` (`String.loc`): chữ của zContainer đọc từ bảng riêng `zContainer.strings`.
4. `Tweaks/SecItem.m`: nhóm keychain của app con đặt theo bundle ID của Extension, không dùng danh tính zContainer.
5. `utils.h`: SDK iOS 27 đã tự khai báo `os_unfair_recursive_lock_*`, nên zContainer gọi chúng qua tên riêng (cùng ký hiệu).
6. `ZSign/common/mach-o.h`: `#undef` mọi hằng và macro (cả dạng hàm như `CPU_SUBTYPE_INTEL(f, m)`) trước khi ZSign
   định nghĩa lại (SDK cũng định nghĩa nhiều cái như `CPU_TYPE_*`, `CPU_SUBTYPE_*`), nên hết cảnh báo macro redefined.
7. `ZSign/openssl.cpp`: bỏ biến `code` không dùng.
8. `Models/LCAppInfo.h`: một hàm đánh dấu `nullable`, các con trỏ khác để trống như bản gốc: tắt cảnh báo
   nullability-completeness cho riêng tệp này (không đổi kiểu khi Swift dùng).

Ngoài ra `assemble.sh` còn làm các việc sau:

- thêm vào Info.plist những quyền app con cần (`merge_info.py`): chữ xin quyền, ATS, Bonjour, chế độ nền;
- thêm dấu `ZeusCompanion` để Zeus có thể gửi kèm chứng chỉ;
- ký ad hoc kèm entitlements (`Extension.entitlements`, `LiveProcess.entitlements`), gồm app group
  `group.vn.id.thinhnd.extension` và keychain `vn.id.thinhnd.extension`, `.shared`, `.shared.1` tới `.127`. Zeus ký lại
  khi cài.

## Build

GitHub Actions (`.github/workflows/build.yml`) chạy trên máy Mac Xcode 27 khi push tag `v*`, khi push nhánh
`ipa-runtime`, hoặc khi chạy tay. Thứ tự các bước:

1. Test trên simulator. Simulator không có bộ chạy, nên app vào thẳng giao diện.
2. `bash tools/runtime/prepare.sh`: áp patch và chép bridge.
3. Build target `LiveContainer` của `Vendor/zContainer/LiveContainer.xcodeproj` với
   `LIVECONTAINER_BUNDLE_IDENTIFIER=vn.id.thinhnd.extension` và `APP_GROUP=group.vn.id.thinhnd.extension`.
4. Build Extension.
5. `bash tools/runtime/assemble.sh <Extension.app> <LiveContainer.app>`, rồi nén thành `ExtensionIOS.ipa`.
6. Build app thử `tools/fixture` thành `Counter-1.0.ipa` và `Counter-2.0.ipa`. Hai bản cùng bundle ID; dùng để thử
   cập nhật mà vẫn giữ dữ liệu.

Kết quả: artifact `ExtensionIOS-<phiên bản>` và `Counter-test-apps-<phiên bản>`.

**Cập nhật zContainer lên commit mới:**

```bash
cd Vendor/zContainer && git fetch && git checkout <sha> && git submodule update --init --recursive
cd ../.. && bash tools/runtime/prepare.sh   # nếu patch không áp được: sửa tay, rồi tạo lại patch
cd Vendor/zContainer && git diff -- . ':!LiveContainerSwiftUI/ExtensionBridge' > ../../tools/runtime/zContainer.patch
git checkout -- . && rm -rf LiveContainerSwiftUI/ExtensionBridge   # giữ submodule sạch
```

Sau đó đối chiếu lại các hàm mà bridge gọi: `installIpaFile`, `open`, `uninstall`, `forceResign`,
`checkCodeSignature`, `validateCertificate`. Đổi commit và SHA trong README này và trong Cài đặt IPA → Giới thiệu.

## Cài qua Zeus và dùng lần đầu

1. Cài `ExtensionIOS.ipa` bằng Zeus như bản cũ (cùng bundle ID nên giữ dữ liệu). Giữ lại các extension nếu Zeus
   hỏi, vì LiveProcess cần cho chế độ cửa sổ.
2. Tiện ích → Ứng dụng IPA → ⋯ → Cài đặt IPA → **Kiểm tra thiết lập**. Có hai trường hợp:
   - Zeus đã gửi kèm chứng chỉ (dấu `ZeusCompanion`): mọi dòng đều xanh.
   - Báo "Thiếu chứng chỉ": nhập tệp `.p12` của chính chứng chỉ đã ký Extension (cùng team) cùng mật khẩu của tệp.
     Mật khẩu chỉ dùng trên máy. Extension không hỏi mật khẩu Apple ID.
3. Chạm **＋ Cài** → chọn tệp `.ipa` → xem trước → **Cài đặt** → **Mở**.
4. Muốn quay về thư viện thì chạm nút nổi Trang chủ của app con. Extension mở lại đúng thư viện, đúng ô tìm kiếm và
   vị trí trong danh sách.

## Gia hạn

- Hạn của Extension là ngày hết hạn của hồ sơ cấp phép (`embedded.mobileprovision`), đọc trực tiếp từ app. Khi không
  đọc được thì ghi "Chưa xác định". Hạn chứng chỉ ký là một mục riêng. Chữ ký của từng app con cũng riêng: iOS chấp
  nhận hay không.
- **Gia hạn toàn bộ** chạy Phím tắt của bạn qua `shortcuts://x-callback-url/run-shortcut`. Cách tạo Phím tắt: mở
  Phím tắt → tạo mới → thêm tác vụ **Refresh All Apps** của Zeus → đặt tên "Gia hạn Zeus" (tên lưu trong Cài đặt IPA).
  Chỉ khi đọc được hạn mới, muộn hơn hạn cũ, thì mới báo "Đã gia hạn". Nếu không đọc được hạn mới thì báo "Chưa xác
  nhận được gia hạn".
- Không dùng Phím tắt thì làm tay: Zeus → Library → Refresh All.
- Nếu Extension đã hết hạn tới mức không mở được, mở Zeus và làm mới Extension ở đó (Library → Refresh All, hoặc cài
  lại `ExtensionIOS.ipa`). Dữ liệu vẫn giữ vì cùng bundle ID.
- **Kiểm tra và ký lại app cần thiết** (trong menu ⋯ và trong sheet gia hạn): ký lại những app iOS không còn chấp nhận,
  bỏ qua app còn hợp lệ, để sau app đang chạy.

## Thử trên iPhone (chưa làm, cần máy thật)

1. Cài `Counter-1.0.ipa`, tăng bộ đếm vài lần, về thư viện, mở lại: số vẫn còn.
2. Cập nhật từ `Counter-2.0.ipa` (chọn "Cập nhật và giữ dữ liệu"): màn hình hiện "Phiên bản 2.0" và số vẫn còn.
3. Cập nhật bằng một tệp hỏng, ví dụ đổi tên một tệp `.zip` thành `.ipa`: bị từ chối, bản 2.0 vẫn mở được.
4. Mở trong cửa sổ (nếu có LiveProcess), khoá Face ID, gỡ và giữ dữ liệu, cài lại và dùng lại dữ liệu cũ, rồi xoá
   cả ứng dụng và dữ liệu.
5. Gia hạn qua Phím tắt: lần lượt bấm huỷ, làm thành công, và trường hợp hạn không đổi. Thử thêm lúc một app con
   đang mở trong cửa sổ.

## Giới hạn

- App con chạy trong **cùng tiến trình và quyền** với Extension. Về kỹ thuật, nó có thể đọc tệp, Keychain và
  UserDefaults của Extension: token đăng nhập, dữ liệu Chi tiêu, khoá máy tính đã lưu. Khoá Face ID chỉ chặn việc mở
  app, không cách ly app. Chỉ cài IPA bạn tin cậy.
- Chứng chỉ ký được lưu theo cách của upstream: tệp `.p12` và mật khẩu nằm trong UserDefaults của app group, ở dạng
  thường. Chưa chuyển vào Keychain.
- Thông báo đẩy, tiện ích mở rộng của app con, App Clip, iCloud của app con: thường không chạy.
- Không phải IPA nào cũng chạy được. Bị từ chối từ đầu: IPA bị mã hoá (bản App Store), không có bản arm64, hoặc cần
  iOS mới hơn máy.
- Chưa thử trên iOS 27.x thật. Chưa chắc Zeus gửi kèm chứng chỉ cho bundle ID không phải zContainer.
