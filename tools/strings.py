"""Makes Extension/Localizable.xcstrings and Extension/InfoPlist.xcstrings (Xcode String Catalogs) for Vietnamese
(the source language: the keys are the Vietnamese texts of the code), English and Simplified Chinese.

    python tools/strings.py

- Every text of the Swift code (tools/extract.py) must be in TEXTS below, else this stops and lists the missing
  ones. A text with \\(...) in the code is listed with its catalog key (%@ for a String, %lld for an Int).
- The error texts ("error.<CODE>") come from the website's own texts (ext.i18n.ts and chat/chat.i18n.ts of
  D:\\Tool\\VideoToolkitWebsite), so the app and the web say the same thing; APP_ERRORS changes a few for the app.
"""
import io
import json
import os
import re
import sys

from extract import literals

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, "..", "Extension")
WEB = os.path.join(HERE, "..", "..", "VideoToolkitWebsite", "src", "app", "extensions")

# code text -> (en, zh)  or  code text -> (catalog key, en, zh) when it has \(...)
TEXTS = {
    "Admin": ("Admin", "管理员"),
    "Bạn": ("You", "你"),
    "bạn": ("you", "你"),
    "Bạn đã từ chối đăng nhập trên điện thoại.": ("You declined the sign-in on the phone.", "你已在手机上拒绝登录。"),
    "Bạn: \\(c.lastText)": ("Bạn: %@", "You: %@", "你：%@"),
    "Bấm Tải video rồi Lưu vào Ảnh.": ("Tap Download video, then Save to Photos.", "点击“下载视频”，然后“存储到照片”。"),
    "Bật thông báo": ("Turn On Alerts", "开启通知"),
    "Bỏ ghim": ("Unpin", "取消置顶"),
    "Bỏ lọc": ("Clear Filter", "清除筛选"),
    "Bỏ tin này": ("Discard", "放弃此消息"),
    "Bỏ trả lời": ("Cancel Reply", "取消回复"),
    "Chat": ("Chat", "聊天"),
    "Chia sẻ": ("Share", "分享"),
    "Cho phép": ("Allow", "允许"),
    "Cho phép trả lời": ("Allow Replies", "允许回复"),
    "Chuyển khoản": ("Bank Transfer", "银行转账"),
    "Chính máy này: lưu mã vào Ảnh, mở Zalo, chọn quét mã QR rồi chọn ảnh vừa lưu.": (
        "This phone: save the code to Photos, open Zalo, choose Scan QR code, then pick the saved picture.",
        "本机：将二维码存到照片，打开 Zalo，选择扫描二维码，再选择刚存的图片。"),
    "Chính sách bảo mật": ("Privacy Policy", "隐私政策"),
    "Chưa có gói Chat đang dùng.": ("No active Chat plan.", "没有正在使用的聊天套餐。"),
    "Chưa có tag nào.": ("No tags yet.", "还没有标签。"),
    "Chưa có tag nào. Tag giúp phân loại khách: đã chốt đơn, cần gọi lại…": (
        "No tags yet. Tags sort customers: ordered, call back…", "还没有标签。标签可用于给客户分类：已下单、需回电…"),
    "Chưa có tin nhắn": ("No Messages Yet", "还没有消息"),
    "Chưa gắn tag": ("No tags", "未加标签"),
    "Chưa kết nối kênh nào": ("No Channels Connected", "尚未连接任何渠道"),
    "Chưa đăng ký": ("Not subscribed", "未订阅"),
    "Chưa đăng ký gói Chat": ("No Chat Plan", "未订阅聊天套餐"),
    "Chưa đọc": ("Unread", "未读"),
    "Chặn trả lời giúp tránh gửi nhầm. Hội thoại bị ẩn sẽ hiện lại khi khách nhắn, trừ khi đã tắt thông báo.": (
        "Blocking replies avoids sending by mistake. A hidden conversation comes back when the customer writes, unless its alerts are off.",
        "暂停回复可避免误发。隐藏的会话在客户发消息时会重新出现，除非已关闭通知。"),
    "Chế độ": ("Mode", "模式"),
    "Chỉ dùng để trả lời khách, không gửi tin hàng loạt hoặc nhắn cho người lạ.": (
        "Use it only to answer customers: no bulk messages, no messages to strangers.",
        "仅用于回复客户，不要群发消息或给陌生人发消息。"),
    "Chọn gói": ("Choose a Plan", "选择套餐"),
    "Chờ trả lời": ("Waiting for Reply", "待回复"),
    "Chủ tài khoản": ("Account Holder", "账户持有人"),
    "Cài đặt": ("Settings", "设置"),
    "Các thiết bị khác sẽ bị đăng xuất.": ("Your other devices will be signed out.", "其他设备将被退出登录。"),
    "Các tiện ích mới sẽ được thêm vào đây.": ("New tools will be added here.", "新工具将添加在这里。"),
    "Dán link video TikTok": ("Paste a TikTok video link", "粘贴 TikTok 视频链接"),
    "Dùng chung tài khoản với Extension trên thinhnd.id.vn.": (
        "The same account as Extension on thinhnd.id.vn.", "与 thinhnd.id.vn 上的 Extension 使用同一账户。"),
    "Email": ("Email", "邮箱"),
    "Extension trên web": ("Extension on the Web", "网页版 Extension"),
    "Ghim": ("Pin", "置顶"),
    "Giao diện": ("Appearance", "外观"),
    "Menu": ("Menu", "菜单"),
    "Tải video Facebook": ("Facebook Video Download", "下载 Facebook 视频"),
    "Dán link video Facebook": ("Paste a Facebook video link", "粘贴 Facebook 视频链接"),
    "Video, reel công khai từ link chia sẻ, lưu vào Ảnh hoặc Tệp.": (
        "Public videos and reels from a shared link, saved to Photos or Files.", "通过分享链接下载公开视频和短视频，存到照片或文件。"),
    "Trong Facebook, bấm Chia sẻ → Sao chép liên kết của video hoặc reel (video công khai).": (
        "In Facebook, tap Share → Copy link on a video or reel (public videos).", "在 Facebook 中，点击视频或短视频的 分享 → 复制链接（公开视频）。"),
    "Đây không phải link Facebook. Hãy dán link video Facebook (Chia sẻ → Sao chép liên kết).": (
        "This is not a Facebook link. Paste a Facebook video link (Share → Copy link).", "这不是 Facebook 链接。请粘贴 Facebook 视频链接（分享 → 复制链接）。"),
    "Không tìm thấy video. Video phải để chế độ công khai (không cần đăng nhập Facebook mới xem được).": (
        "No video found. The video must be public (viewable without signing in to Facebook).", "未找到视频。视频必须是公开的（无需登录 Facebook 即可观看）。"),
    "Link không hợp lệ.": ("The link is not valid.", "链接无效。"),
    "Chỉ trưởng nhóm và phó nhóm được gửi tin nhắn trong nhóm này.": (
        "Only the group's owner and deputies can send messages in this group.", "此群组仅群主和副群主可以发送消息。"),
    "Đoạn chat đã ẩn": ("Hidden Chats", "已隐藏的聊天"),
    "Mở các đoạn chat đã ẩn": ("Open your hidden chats", "打开已隐藏的聊天"),
    "Cần Face ID hoặc mật khẩu máy để mở": ("Needs Face ID or the passcode to open", "需要面容 ID 或设备密码才能打开"),
    "Không còn đoạn chat nào bị ẩn": ("No Hidden Chats", "没有已隐藏的聊天"),
    "Bỏ khỏi menu": ("Remove from Menu", "从菜单移除"),
    "Thêm vào menu": ("Add to Menu", "添加到菜单"),
    "Có thể thêm": ("More Items", "可添加"),
    "Trên menu": ("On the Menu", "菜单中"),
    "Luôn hiện": ("Always Shown", "始终显示"),
    "Khôi phục mặc định": ("Reset to Default", "恢复默认"),
    "Xem trước menu": ("Menu preview", "菜单预览"),
    "Kéo để đổi thứ tự. Tối đa \\(MenuLayout.limit) mục; Cài đặt luôn hiện và nằm cuối.": (
        "Kéo để đổi thứ tự. Tối đa %lld mục; Cài đặt luôn hiện và nằm cuối.",
        "Drag to reorder. Up to %lld items; Settings is always shown, last.",
        "拖动以调整顺序。最多 %lld 项；“设置”始终显示在最后。"),
    "Menu đã đủ \\(MenuLayout.limit) mục: bỏ bớt một mục để thêm.": (
        "Menu đã đủ %lld mục: bỏ bớt một mục để thêm.",
        "The menu has %lld items: remove one to add another.",
        "菜单已满 %lld 项：请先移除一项再添加。"),
    "Ngôn ngữ": ("Language", "语言"),
    "Quyền gửi thông báo và lưu vào Ảnh nằm trong Cài đặt của iPhone.": (
        "Permissions for notifications and saving to Photos are in the iPhone's Settings.", "通知和存储到照片的权限在 iPhone 的设置中。"),
    "Sáng": ("Light", "浅色"),
    "Tối": ("Dark", "深色"),
    "Theo hệ thống": ("Automatic", "跟随系统"),
    "Theo hệ thống: tự đổi sáng / tối cùng iPhone.": (
        "Automatic: switches between light and dark with the iPhone.", "跟随系统：随 iPhone 自动切换浅色或深色。"),
    "Theo ngôn ngữ của iPhone": ("iPhone Language", "跟随 iPhone 语言"),
    "Thông báo, ảnh": ("Notifications, Photos", "通知、照片"),
    # a language's own name (never translated)
    "Tiếng Việt": ("Tiếng Việt", "Tiếng Việt"),
    "Ghim lên đầu": ("Pin to Top", "置顶"),
    "Gói Chat": ("Chat Plan", "聊天套餐"),
    "Gói Chat gộp tin nhắn Facebook Page, Telegram và Zalo vào một hộp thư. Chuyển khoản, admin duyệt là dùng được.": (
        "Chat brings Facebook Page, Telegram and Zalo messages into one inbox. Pay by bank transfer; it works once an admin approves.",
        "聊天套餐将 Facebook 主页、Telegram 和 Zalo 的消息汇集到一个收件箱。银行转账，管理员审核后即可使用。"),
    "Gắn tag": ("Tags", "加标签"),
    "Gửi": ("Send", "发送"),
    "Gửi lại": ("Send Again", "重新发送"),
    "Hiển thị": ("Show", "显示"),
    "Hiện lại": ("Unhide", "取消隐藏"),
    "Hiện lại trong hộp thư": ("Show in Inbox", "在收件箱中显示"),
    "Hiện trong hộp thư": ("Show in Inbox", "在收件箱中显示"),
    "Huỷ": ("Cancel", "取消"),
    "Hôm nay": ("Today", "今天"),
    "Hôm qua": ("Yesterday", "昨天"),
    "Hội thoại đang tạm chặn trả lời.": ("Replies are blocked in this conversation.", "此会话已暂停回复。"),
    "Hộp thư Facebook Page, Telegram, Zalo và các tiện ích nhỏ.": (
        "One inbox for Facebook Page, Telegram and Zalo, plus handy tools.", "Facebook 主页、Telegram、Zalo 收件箱和实用小工具。"),
    "Hộp thư cần hiện ít nhất một kênh.": ("The inbox needs at least one channel.", "收件箱至少需要显示一个渠道。"),
    'Khi mở chat.zalo.me trên trình duyệt, kết nối ở đây tạm dừng; bấm \\"Mở lại\\" để nhận tin tiếp. Ứng dụng Zalo trên điện thoại vẫn dùng bình thường.': (
        'Opening chat.zalo.me in a browser pauses the connection here; tap "Reconnect" to receive messages again. The Zalo app on your phone keeps working.',
        "在浏览器中打开 chat.zalo.me 会暂停这里的连接；点击“重新连接”继续接收消息。手机上的 Zalo 应用不受影响。"),
    "Khách": ("Customer", "客户"),
    "Không có hội thoại phù hợp": ("No Matching Conversations", "没有符合条件的会话"),
    "Không lưu được vào Ảnh. Hãy cho phép ứng dụng thêm ảnh trong Cài đặt.": (
        "Could not save to Photos. Allow the app to add photos in Settings.", "无法存储到照片。请在设置中允许本应用添加照片。"),
    "Không lấy được video: \\(error.localizedDescription)": (
        "Không lấy được video: %@", "Could not get the video: %@", "无法获取视频：%@"),
    "Không thực hiện được": ("Something Went Wrong", "操作未完成"),
    "Không tìm thấy video.": ("No video found.", "未找到视频。"),
    "Không tìm được": ("Search Failed", "搜索失败"),
    "Không tải được": ("Couldn't Load", "无法加载"),
    "Kênh": ("Channels", "渠道"),
    "Kênh bị ẩn vẫn nhận tin, chỉ không hiện trong hộp thư và khi tìm kiếm.": (
        "A hidden channel still receives messages; they are just not listed in the inbox or search.",
        "隐藏的渠道仍会接收消息，只是不显示在收件箱和搜索中。"),
    "Kênh đã được ngắt kết nối": ("Channel Disconnected", "渠道已断开"),
    "Kết nối": ("Connect", "连接"),
    "Kết nối Facebook Page, Telegram hoặc Zalo để nhận tin nhắn ở đây.": (
        "Connect a Facebook Page, Telegram or Zalo to get messages here.", "连接 Facebook 主页、Telegram 或 Zalo 即可在此接收消息。"),
    "Kết nối Telegram": ("Connect Telegram", "连接 Telegram"),
    "Kết nối Zalo": ("Connect Zalo", "连接 Zalo"),
    "Kết nối kênh": ("Channels", "连接渠道"),
    "Kết nối lúc": ("Connected", "连接时间"),
    "Liên hệ Page VideoToolkit để nhận thông tin chuyển khoản.": (
        "Message the VideoToolkit Page for the transfer details.", "请联系 VideoToolkit 主页获取转账信息。"),
    "Lưu tên": ("Save Name", "保存名称"),
    "Lưu vào Ảnh": ("Save to Photos", "存储到照片"),
    "Lấy tin cũ từ điện thoại": ("Get Older Messages from the Phone", "从手机获取旧消息"),
    "Lọc": ("Filter", "筛选"),
    "Màu": ("Color", "颜色"),
    "Máy khác: mở Zalo, chọn quét mã QR rồi quét mã trên màn hình này.": (
        "Another phone: open Zalo, choose Scan QR code and scan the code on this screen.",
        "其他手机：打开 Zalo，选择扫描二维码，扫描此屏幕上的二维码。"),
    "Mã QR Zalo": ("Zalo QR Code", "Zalo 二维码"),
    "Mã QR đã hết hạn.": ("The QR code has expired.", "二维码已过期。"),
    "Mã đăng nhập": ("Login Code", "登录码"),
    "Mật khẩu": ("Password", "密码"),
    "Mật khẩu (ít nhất 8 ký tự)": ("Password (at least 8 characters)", "密码（至少 8 个字符）"),
    "Mật khẩu 2 lớp": ("Two-Step Password", "两步验证密码"),
    "Mật khẩu hiện tại": ("Current Password", "当前密码"),
    "Mật khẩu mới (ít nhất 8 ký tự)": ("New Password (at least 8 characters)", "新密码（至少 8 个字符）"),
    "Mọi hội thoại và tin nhắn của kênh này trong Extension sẽ bị xoá.": (
        "Every conversation and message of this channel in Extension will be deleted.", "Extension 中此渠道的所有会话和消息都将被删除。"),
    "Mọi tag": ("All Tags", "所有标签"),
    "Mỗi gói kết nối tối đa \\(plan.maxPages) kênh (Page, tài khoản Telegram và Zalo tính chung).": (
        "Mỗi gói kết nối tối đa %lld kênh (Page, tài khoản Telegram và Zalo tính chung).",
        "Each plan connects up to %lld channels (Pages, Telegram and Zalo accounts together).",
        "每个套餐最多连接 %lld 个渠道（主页、Telegram 和 Zalo 账户合计）。"),
    "Mở Telegram trên máy đang đăng nhập tài khoản này để xem mã (tin từ Telegram).": (
        "Open Telegram on a device signed in to this account to see the code (a message from Telegram).",
        "在已登录此账户的设备上打开 Telegram 查看验证码（来自 Telegram 的消息）。"),
    "Mở Zalo trên điện thoại và bấm đồng ý.": ("Open Zalo on the phone and accept.", "在手机上打开 Zalo 并点击同意。"),
    "Mở lại kết nối": ("Reconnect", "重新连接"),
    "Mở ứng dụng ngân hàng, quét mã QR (hoặc nhập đúng số tài khoản, số tiền và nội dung). Giữ nguyên nội dung để admin biết là tài khoản của bạn.": (
        "Open your bank app and scan the QR code (or type the account number, amount and note). Keep the note as it is so the admin knows it is your account.",
        "打开银行应用扫描二维码（或准确输入账号、金额和备注）。请保持备注不变，以便管理员识别你的账户。"),
    "Ngân hàng": ("Bank", "银行"),
    "Ngôn ngữ của app (Tiếng Việt, English, 中文) và quyền thông báo nằm trong Cài đặt của iPhone.": (
        "The app's language (Tiếng Việt, English, 中文) and its notification permission are in the iPhone's Settings.",
        "应用语言（Tiếng Việt、English、中文）和通知权限在 iPhone 的设置中。"),
    "Ngôn ngữ, thông báo, ảnh": ("Language, Notifications, Photos", "语言、通知、照片"),
    "Ngắt kết nối": ("Disconnect", "断开连接"),
    "Ngắt kết nối \\(ch.name)?": ("Ngắt kết nối %@?", "Disconnect %@?", "断开 %@ 的连接？"),
    "Nhãn dán": ("Sticker", "贴纸"),
    "Nhập lại mật khẩu": ("Confirm Password", "再次输入密码"),
    "Nhập mật khẩu để xác nhận. Mọi dữ liệu Chat của tài khoản sẽ bị xoá.": (
        "Enter your password to confirm. All Chat data of the account will be deleted.", "输入密码以确认。账户的所有聊天数据都将被删除。"),
    "Nhập tên khách hoặc nội dung tin nhắn, không cần gõ dấu.": (
        "Type a customer's name or words of a message (Vietnamese accents optional).", "输入客户名称或消息内容（越南语可不输入声调）。"),
    "Nhắn Page VideoToolkit": ("Message the VideoToolkit Page", "联系 VideoToolkit 主页"),
    "Nội dung": ("Note", "备注"),
    "OK": ("OK", "好"),
    "Phiên bản": ("Version", "版本"),
    "Quay lại đây, bấm nút Dán.": ("Come back here and tap Paste.", "回到这里，点击“粘贴”。"),
    "Quản lý tag": ("Manage Tags", "管理标签"),
    "Sao chép": ("Copy", "拷贝"),
    "Sao chép nội dung": ("Copy Note", "拷贝备注"),
    "Số tiền": ("Amount", "金额"),
    "Số tài khoản": ("Account Number", "账号"),
    "Số điện thoại": ("Phone Number", "电话号码"),
    "Sửa tag": ("Edit Tag", "编辑标签"),
    "Tag": ("Tag", "标签"),
    "Tag mới": ("New Tag", "新标签"),
    "Thêm": ("More", "更多"),
    "Thêm kênh": ("Add a Channel", "添加渠道"),
    "Thêm tag": ("Add Tag", "添加标签"),
    "Thông tin": ("Info", "信息"),
    "Thời hạn": ("Duration", "期限"),
    "Thử lại": ("Try Again", "重试"),
    "Tin nhắn": ("Message", "消息"),
    "Tin nhắn Messenger của Page bạn quản lý.": ("Messenger messages of a Page you manage.", "你管理的主页的 Messenger 消息。"),
    "Tin nhắn mới của khách sẽ hiện ở đây.": ("New messages from customers will appear here.", "客户的新消息将显示在这里。"),
    "Tin nhắn nhóm được giữ 10 ngày.": ("Group messages are kept for 10 days.", "群组消息保留 10 天。"),
    "Tin nhắn này chưa xem được trong app": ("This message can't be shown in the app yet", "此消息暂时无法在应用中显示"),
    "Tin nhắn thoại": ("Voice Message", "语音消息"),
    "Tiếp": ("Next", "下一步"),
    "Tiếp tục, hiện mã QR": ("Continue, Show the QR Code", "继续，显示二维码"),
    "Tiện ích": ("Tools", "工具"),
    "Trong TikTok, bấm Chia sẻ → Sao chép liên kết.": ("In TikTok, tap Share → Copy link.", "在 TikTok 中点击 分享 → 复制链接。"),
    "Trả lời": ("Reply", "回复"),
    "Trả lời \\(replyName(m))": ("Trả lời %@", "Replying to %@", "回复 %@"),
    "Tuỳ chọn": ("Options", "选项"),
    "Tài khoản": ("Account", "账户"),
    "Tài khoản Telegram cá nhân, đăng nhập bằng số điện thoại.": (
        "A personal Telegram account, signed in with its phone number.", "个人 Telegram 账户，用手机号登录。"),
    "Tài khoản Zalo cá nhân, đăng nhập bằng mã QR.": ("A personal Zalo account, signed in with a QR code.", "个人 Zalo 账户，用二维码登录。"),
    "Tài khoản admin: dùng Chat không giới hạn.": ("Admin account: Chat without limits.", "管理员账户：无限制使用聊天。"),
    "Tài khoản có bật xác minh 2 bước: nhập mật khẩu đó.": (
        "The account has two-step verification: enter that password.", "该账户已开启两步验证：请输入该密码。"),
    "Tên hiển thị": ("Display Name", "显示名称"),
    "Tên khách, nội dung tin nhắn": ("Customer name, message text", "客户名称、消息内容"),
    "Tên tag": ("Tag Name", "标签名称"),
    "Tìm hội thoại": ("Search Conversations", "搜索会话"),
    "Tìm kiếm": ("Search", "搜索"),
    "Tìm video": ("Find Video", "查找视频"),
    "Tôi đã chuyển khoản": ("I Have Transferred", "我已转账"),
    "Tôi đã hiểu và tự chịu trách nhiệm với tài khoản Zalo của mình": (
        "I understand and take responsibility for my Zalo account", "我已了解并对自己的 Zalo 账户负责"),
    "Tạm chặn trả lời": ("Block Replies", "暂停回复"),
    "Tạo mã mới": ("New Code", "生成新二维码"),
    "Tạo tài khoản": ("Create Account", "创建账户"),
    "Tải không thành công: \\(error.localizedDescription)": ("Tải không thành công: %@", "Download failed: %@", "下载失败：%@"),
    "Tải lại tệp": ("Reload Files", "重新加载文件"),
    "Tải video": ("Download Video", "下载视频"),
    "Tải video TikTok": ("TikTok Video Download", "下载 TikTok 视频"),
    "Tất cả": ("All", "全部"),
    "Tắt thông báo": ("Turn Off Alerts", "关闭通知"),
    "Tệp": ("File", "文件"),
    "Tệp đính kèm": ("Attachment", "附件"),
    "Video": ("Video", "视频"),
    "Video gốc không logo, lưu vào Ảnh hoặc Tệp.": (
        "The original video without the logo, saved to Photos or Files.", "无水印原视频，可存到照片或文件。"),
    "Ví dụ 0912 345 678 hoặc +84 912 345 678. Telegram sẽ gửi mã vào ứng dụng Telegram của tài khoản này.": (
        "For example 0912 345 678 or +84 912 345 678. Telegram sends a code to this account's Telegram apps.",
        "例如 0912 345 678 或 +84 912 345 678。Telegram 会把验证码发送到此账户的 Telegram 应用。"),
    "Xem gói Chat": ("See the Chat Plan", "查看聊天套餐"),
    "Xem thông tin hội thoại": ("Shows the conversation's details", "查看会话信息"),
    "Xem trước": ("Preview", "预览"),
    "Xoá": ("Delete", "删除"),
    "Xoá link": ("Clear Link", "清除链接"),
    "Messenger": ("Messenger", "Messenger"),
    "Chưa mở được Messenger": ("Messenger Couldn't Open", "无法打开 Messenger"),
    "Kiểm tra kết nối mạng rồi thử lại.": ("Check your connection and try again.", "请检查网络连接后重试。"),
    "Quay lại": ("Back", "返回"),
    "Tải lại": ("Reload", "重新加载"),
    "Về danh sách chat": ("Back to Chats", "返回聊天列表"),
    "Đăng xuất Messenger": ("Sign Out of Messenger", "退出 Messenger"),
    "Đăng xuất Messenger khỏi iPhone này?": ("Sign out of Messenger on this iPhone?", "要在这台 iPhone 上退出 Messenger 吗？"),
    "Tài khoản Extension vẫn đăng nhập; chỉ Facebook / Messenger bị đăng xuất.": (
        "Your Extension account stays signed in; only Facebook / Messenger is signed out.",
        "Extension 账户保持登录，只会退出 Facebook / Messenger。"),
    "Ảnh của bạn": ("Your Photo", "你的照片"),
    "Chọn ảnh khác": ("Choose Another Photo", "选择其他照片"),
    "Không dùng được ảnh này. Hãy chọn ảnh khác.": (
        "This photo can't be used. Please choose another one.", "无法使用这张照片，请选择其他照片。"),
    "Biển": ("Ocean", "海洋"),
    "Biểu tượng": ("Icons", "图标"),
    "Chọn từ 1 đến \\(ChatWallpaper.maxSymbols) biểu tượng. Vị trí, cỡ, góc xoay và hướng do app tự xếp ngẫu nhiên.": (
        "Chọn từ 1 đến %lld biểu tượng. Vị trí, cỡ, góc xoay và hướng do app tự xếp ngẫu nhiên.",
        "Pick 1 to %lld icons. The app places, sizes, turns and flips them at random.",
        "选择 1 到 %lld 个图标。位置、大小、旋转角度和方向由应用随机排列。"),
    "Công nghệ": ("Tech", "科技"),
    "Hoàng hôn": ("Sunset", "日落"),
    "Hình nền hiện sau tin nhắn trong mọi hội thoại, tự đổi màu theo chế độ sáng / tối. Chỉ lưu trên iPhone này.": (
        "The wallpaper shows behind the messages of every conversation and follows light / dark mode. Kept on this iPhone only.",
        "壁纸显示在所有会话的消息后面，并随浅色 / 深色模式变化。仅保存在这台 iPhone 上。"),
    "Hình nền khung chat": ("Chat Wallpaper", "聊天壁纸"),
    "Không có": ("None", "无"),
    "Màu \\(i + 1)": ("Màu %lld", "Color %lld", "颜色 %lld"),
    "Màu nền": ("Color", "颜色"),
    "Tự chọn": ("Custom", "自定义"),
    "Xếp lại ngẫu nhiên": ("Shuffle", "随机重排"),
    "Đêm sao": ("Starry Night", "星夜"),
    "Đồng cỏ": ("Meadow", "草地"),
    "Ẩm thực": ("Food", "美食"),
    "Dán link": ("Paste Link", "粘贴链接"),
    "Bộ nhớ tạm trống: hãy sao chép link video trước.": (
        "The clipboard is empty: copy the video link first.", "剪贴板为空：请先复制视频链接。"),
    "\\(n) thành viên": ("%lld thành viên", "%lld members", "%lld 位成员"),
    "Xuống tin nhắn mới nhất": ("Jump to the Newest Message", "跳到最新消息"),
    "Xoá tài khoản": ("Delete Account", "删除账户"),
    "Xoá tài khoản sẽ ngắt mọi kênh và xoá toàn bộ hội thoại, tin nhắn, tag. Không thể hoàn tác.": (
        "Deleting the account disconnects every channel and deletes all conversations, messages and tags. This cannot be undone.",
        "删除账户将断开所有渠道并删除全部会话、消息和标签，且无法撤销。"),
    "Xoá tài khoản?": ("Delete Account?", "删除账户？"),
    "Xoá vĩnh viễn": ("Delete Permanently", "永久删除"),
    "Zalo chưa có cách kết nối chính thức cho tài khoản cá nhân. Extension kết nối giống như khi bạn mở Zalo trên trình duyệt (Zalo Web).": (
        "Zalo has no official way to connect personal accounts. Extension connects the way Zalo does in a browser (Zalo Web).",
        "Zalo 没有为个人账户提供官方连接方式。Extension 的连接方式与在浏览器中打开 Zalo（Zalo Web）相同。"),
    "Zalo có thể hạn chế hoặc khoá tài khoản dùng công cụ không chính thức. Nên dùng tài khoản bán hàng riêng.": (
        "Zalo may limit or lock accounts that use unofficial tools. Use a separate sales account.",
        "Zalo 可能会限制或封禁使用非官方工具的账户。建议使用单独的销售账户。"),
    "\\(p.months) tháng · \\(money(p.amount))": ("%lld tháng · %@", "%lld months · %@", "%lld 个月 · %@"),
    "\\(r.over) Page vượt quá giới hạn \\(r.max) kênh của gói.": (
        "%lld Page vượt quá giới hạn %lld kênh của gói.",
        "%lld Page(s) over the plan's limit of %lld channels.",
        "%1$lld 个主页超出套餐 %2$lld 个渠道的上限。"),
    "\\(r.taken) Page đang được kết nối với tài khoản Extension khác.": (
        "%lld Page đang được kết nối với tài khoản Extension khác.",
        "%lld Page(s) are connected to another Extension account.",
        "%lld 个主页已连接到其他 Extension 账户。"),
    "\\(scannedBy) đã quét mã. Bấm Đăng nhập trên điện thoại để hoàn tất.": (
        "%@ đã quét mã. Bấm Đăng nhập trên điện thoại để hoàn tất.",
        "%@ scanned the code. Tap Log in on the phone to finish.",
        "%@ 已扫码。请在手机上点击登录完成。"),
    "\\(failure) Chạm để gửi lại.": ("%@ Chạm để gửi lại.", "%@ Tap to send again.", "%@ 点击重新发送。"),
    "Đang chờ kết nối mạng…": ("Waiting for the network…", "正在等待网络…"),
    "Đang chờ quét mã…": ("Waiting for the scan…", "等待扫码…"),
    "Đang dùng đến \\(until.formatted(date: .long, time: .omitted))": ("Đang dùng đến %@", "Active until %@", "有效期至 %@"),
    "Đang gửi yêu cầu tới điện thoại…": ("Sending the request to the phone…", "正在向手机发送请求…"),
    "Đang gửi…": ("Sending…", "正在发送…"),
    "Đang nhận tin": ("Receiving messages", "正在接收消息"),
    "Đang nhận tin nhắn từ điện thoại…": ("Receiving messages from the phone…", "正在从手机接收消息…"),
    "Đang nhận tin · ẩn khỏi hộp thư": ("Receiving · hidden from the inbox", "正在接收 · 已从收件箱隐藏"),
    "Đang tìm video…": ("Finding the video…", "正在查找视频…"),
    "Đánh dấu đã đọc tất cả": ("Mark All as Read", "全部标为已读"),
    "Đây không phải link TikTok. Hãy dán link video TikTok (Chia sẻ → Sao chép liên kết).": (
        "This is not a TikTok link. Paste a TikTok video link (Share → Copy link).", "这不是 TikTok 链接。请粘贴 TikTok 视频链接（分享 → 复制链接）。"),
    "Đây là bài đăng ảnh, không phải video.": ("This is a photo post, not a video.", "这是图片帖子，不是视频。"),
    "Đã báo chuyển khoản gói \\(r.months) tháng lúc \\(r.at.formatted(date: .abbreviated, time: .shortened)). Đang chờ admin duyệt.": (
        "Đã báo chuyển khoản gói %lld tháng lúc %@. Đang chờ admin duyệt.",
        "Transfer for %lld month(s) reported on %@. Waiting for an admin to approve.",
        "已于 %2$@ 报告 %1$lld 个月套餐的转账，等待管理员审核。"),
    "Đã hết thời gian Facebook cho phép trả lời khách này. Khách nhắn lại thì trả lời được tiếp.": (
        "The time Facebook allows to answer this customer is over. You can answer again once they write.",
        "Facebook 允许回复此客户的时间已过。客户再次发消息后即可回复。"),
    "Đã kết nối": ("Connected", "已连接"),
    "Đã kết nối \\(r.connected) Page.": ("Đã kết nối %lld Page.", "%lld Page(s) connected.", "已连接 %lld 个主页。"),
    "Đã lưu": ("Saved", "已存储"),
    "Đã lưu vào Ảnh": ("Saved to Photos", "已存储到照片"),
    "Đã nhận \\(h.messages ?? 0) tin nhắn của \\(h.conversations ?? 0) hội thoại.": (
        "Đã nhận %lld tin nhắn của %lld hội thoại.",
        "Received %lld messages in %lld conversations.",
        "已收到 %2$lld 个会话的 %1$lld 条消息。"),
    "Đã xem": ("Seen", "已读"),
    "Đã đọc": ("Read", "已读"),
    "Đã đọc \\(r.messages) tin nhắn của \\(r.conversations) hội thoại.": (
        "Đã đọc %lld tin nhắn của %lld hội thoại.",
        "Read %lld messages in %lld conversations.",
        "已读取 %2$lld 个会话的 %1$lld 条消息。"),
    "Đã ẩn": ("Hidden", "已隐藏"),
    "Đính kèm": ("Attach", "附件"),
    "Đăng nhập": ("Sign In", "登录"),
    "Đăng xuất": ("Sign Out", "退出登录"),
    "Đăng xuất khỏi thiết bị này?": ("Sign out of this device?", "在此设备上退出登录？"),
    "Đăng xuất mọi thiết bị": ("Sign Out Everywhere", "退出所有设备"),
    "Đăng xuất mọi thiết bị?": ("Sign out of every device?", "退出所有设备？"),
    "Đến \\(until.formatted(date: .numeric, time: .omitted))": ("Đến %@", "Until %@", "至 %@"),
    "Đọc kỹ trước khi kết nối": ("Read Before Connecting", "连接前请仔细阅读"),
    "Đồng bộ": ("Sync", "同步"),
    "Đồng bộ lần cuối": ("Last Synced", "上次同步"),
    "Đồng bộ tin mới nhất": ("Sync Latest Messages", "同步最新消息"),
    "Đồng bộ đọc lại tin của các nhóm và hội thoại đã có. Lấy tin cũ từ điện thoại xin điện thoại gửi tin nhắn 14 ngày gần nhất: hãy mở Zalo trên điện thoại và bấm đồng ý.": (
        "Sync reads the messages of existing groups and conversations again. Get Older Messages asks the phone for the last 14 days of messages: open Zalo on the phone and accept.",
        "同步会重新读取已有群组和会话的消息。“从手机获取旧消息”会请求手机发送最近 14 天的消息：请在手机上打开 Zalo 并点击同意。"),
    "Đổi mật khẩu": ("Change Password", "修改密码"),
    "Ảnh": ("Photo", "照片"),
    "Ảnh hoặc video": ("Photo or Video", "照片或视频"),
    "Ẩn": ("Hide", "隐藏"),
    "Ẩn khỏi hộp thư": ("Hide from Inbox", "从收件箱隐藏"),
    "Ứng dụng Facebook đang chờ Meta duyệt: trước khi kết nối Page, hãy nhắn cho admin để được thêm vào danh sách thử nghiệm.": (
        "The Facebook app is waiting for Meta's review: before connecting a Page, message the admin to be added as a tester.",
        "Facebook 应用正在等待 Meta 审核：连接主页前，请先联系管理员将你加入测试人员名单。"),
}

# the app's own wording of a few errors (the web's mention its own pages)
APP_ERRORS = {
    "GROUP_READ_ONLY": (
        "Chỉ trưởng nhóm và phó nhóm được gửi tin nhắn trong nhóm này.",
        "Only the group's owner and deputies can send messages in this group.",
        "此群组仅群主和副群主可以发送消息。"),
    "REPLY_LOCKED": (
        "Hội thoại đang tạm chặn trả lời. Bấm Cho phép ở dưới để trả lời tiếp.",
        "Replies are blocked in this conversation. Tap Allow below to answer again.",
        "此会话已暂停回复。点击下方的“允许”即可继续回复。"),
    "TOKEN_EXPIRED": (
        "Kết nối đã hết hạn (Page hết quyền, hoặc tài khoản Telegram / Zalo đã đăng xuất thiết bị này). Hãy kết nối lại trong Kết nối kênh.",
        "The connection has expired (the Page lost access, or the Telegram / Zalo account signed this device out). Connect it again in Channels.",
        "连接已过期（主页失去权限，或 Telegram / Zalo 账户已退出此设备）。请在“连接渠道”中重新连接。"),
}

INFO_PLIST = {
    "NSCameraUsageDescription": (
        "Gọi video và gửi ảnh chụp trong Messenger.", "Video calls and photos you take in Messenger.",
        "在 Messenger 中进行视频通话和发送拍摄的照片。"),
    "NSMicrophoneUsageDescription": (
        "Gọi điện và gửi tin nhắn thoại trong Messenger.", "Calls and voice messages in Messenger.",
        "在 Messenger 中通话和发送语音消息。"),
    "NSFaceIDUsageDescription": ("Mở các đoạn chat đã ẩn.", "Opens your hidden chats.", "打开已隐藏的聊天。"),
    "NSPhotoLibraryAddUsageDescription": (
        "Lưu video đã tải và ảnh trong tin nhắn vào Ảnh.",
        "Saves downloaded videos and pictures from messages to Photos.",
        "将下载的视频和消息中的图片存储到照片。"),
}


def web_errors():
    """CODE -> (vi, en, zh) from the website's texts."""
    out = {}
    for name in ("ext.i18n.ts", os.path.join("chat", "chat.i18n.ts")):
        text = io.open(os.path.join(WEB, name), encoding="utf-8").read()
        blocks = re.split(r"^const (VI|EN|ZH)\b", text, flags=re.M)
        langs = dict(zip(blocks[1::2], blocks[2::2]))
        for lang, i in (("VI", 0), ("EN", 1), ("ZH", 2)):
            for code, value in re.findall(r"^    ([A-Z][A-Z0-9_]+): '((?:[^'\\]|\\.)*)',", langs[lang], flags=re.M):
                out.setdefault(code, ["", "", ""])[i] = value.replace("\\'", "'")
    return {k: tuple(v) for k, v in out.items() if all(v)}


def unit(value, state="translated"):
    return {"stringUnit": {"state": state, "value": value}}


def catalog(entries):
    return {"sourceLanguage": "vi", "strings": entries, "version": "1.0"}


def write(path, data):
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2, sort_keys=True)
        f.write("\n")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    found = literals()
    missing = [t for t in found if t not in TEXTS]
    if missing:
        print("Missing texts (add them to TEXTS):")
        for t in sorted(missing):
            print(f"  {found[t]}\t{t}")
        sys.exit(1)

    strings = {}
    for code_text, value in TEXTS.items():
        if code_text not in found:
            continue  # no longer in the code
        if len(value) == 3:
            key, en, zh = value
        else:
            key, (en, zh) = code_text.replace('\\"', '"'), value
        strings[key] = {
            "extractionState": "manual",
            "localizations": {"en": unit(en), "zh-Hans": unit(zh), "vi": unit(key)},
        }
    errors = web_errors()
    errors.update(APP_ERRORS)
    for code, (vi, en, zh) in errors.items():
        strings[f"error.{code}"] = {
            "extractionState": "manual",
            "localizations": {"vi": unit(vi), "en": unit(en), "zh-Hans": unit(zh)},
        }
    write(os.path.join(APP, "Localizable.xcstrings"), catalog(strings))

    info = {
        k: {"extractionState": "manual", "localizations": {"vi": unit(vi), "en": unit(en), "zh-Hans": unit(zh)}}
        for k, (vi, en, zh) in INFO_PLIST.items()
    }
    write(os.path.join(APP, "InfoPlist.xcstrings"), catalog(info))
    print(f"{len(strings)} texts ({len(errors)} errors) in Localizable.xcstrings")


if __name__ == "__main__":
    main()
