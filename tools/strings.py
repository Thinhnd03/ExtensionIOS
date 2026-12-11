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
    "Tự động": ("Automatic", "自动"),
    "Tự động: đổi sáng / tối cùng iPhone.": (
        "Automatic: switches between light and dark with the iPhone.", "自动：随 iPhone 切换浅色或深色。"),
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
    "Nhập mật khẩu để xác nhận. Mọi dữ liệu Chat và Chi tiêu của tài khoản sẽ bị xoá.": (
        "Enter your password to confirm. All Chat and Spending data of the account will be deleted.",
        "输入密码以确认。账户的所有聊天和支出数据都将被删除。"),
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
    "Nhóm": ("Group", "群组"),
    "Không mở được ảnh hoặc video này.": ("This photo or video couldn't be opened.", "无法打开此照片或视频。"),
    "Đang tải": ("Loading", "正在加载"),
    "Gửi ảnh hoặc video": ("Send Photos or Videos", "发送照片或视频"),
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
    "Xuống tin nhắn mới nhất": ("Jump to the Newest Message", "跳到最新消息"),
    "Xoá tài khoản": ("Delete Account", "删除账户"),
    "Xoá tài khoản sẽ ngắt mọi kênh, xoá toàn bộ hội thoại, tin nhắn, tag và dữ liệu chi tiêu. Không thể hoàn tác.": (
        "Deleting the account disconnects every channel and deletes all conversations, messages, tags and spending data. This cannot be undone.",
        "删除账户将断开所有渠道并删除全部会话、消息、标签和支出数据，且无法撤销。"),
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
    "Ẩn": ("Hide", "隐藏"),
    "Ẩn khỏi hộp thư": ("Hide from Inbox", "从收件箱隐藏"),
    "Ứng dụng Facebook đang chờ Meta duyệt: trước khi kết nối Page, hãy nhắn cho admin để được thêm vào danh sách thử nghiệm.": (
        "The Facebook app is waiting for Meta's review: before connecting a Page, message the admin to be added as a tester.",
        "Facebook 应用正在等待 Meta 审核：连接主页前，请先联系管理员将你加入测试人员名单。"),
    # ---- Chi tiêu cá nhân ----
    "Bắt buộc: tiền này từ đâu (lương, hoàn tiền đơn hàng…).": (
        "Required: where this money came from (salary, an order refund…).", "必填：这笔钱的来源（工资、订单退款…）。"),
    "Chi mỗi ngày": ("Spending per Day", "每日支出"),
    "Chi tiêu": ("Spending", "支出"),
    "Chi tiêu cá nhân": ("Personal Spending", "个人支出"),
    "Chu kỳ mới": ("New Period", "新周期"),
    "Chu kỳ này kết thúc hôm nay và không ghi thêm được nữa.": (
        "This period ends today and nothing more can be added to it.", "此周期今天结束，之后不能再添加记录。"),
    "Chưa có chu kỳ nào": ("No Periods Yet", "还没有周期"),
    "Chưa có danh mục nào": ("No Categories Yet", "还没有类别"),
    "Chưa có danh mục nào. Tạo danh mục trong Cài đặt → Danh mục chi tiêu.": (
        "No categories yet. Create them in Settings → Spending Categories.", "还没有类别。请在“设置 → 支出类别”中创建。"),
    "Danh mục chi tiêu": ("Spending Categories", "支出类别"),
    "Chưa có giao dịch nào.": ("No transactions yet.", "还没有交易。"),
    "Chưa có khoản chi nào.": ("No spending yet.", "还没有支出。"),
    "Còn lại \\(Int((cycle.remaining * 100).rounded())) phần trăm": (
        "Còn lại %lld phần trăm", "%lld percent left", "剩余百分之 %lld"),
    "Danh mục": ("Categories", "类别"),
    "Danh mục giúp xem tiền chi vào đâu: ăn uống, đi lại, mua sắm…": (
        "Categories show where your money goes: food, transport, shopping…", "类别能显示钱花在哪里：餐饮、交通、购物…"),
    "Danh mục mới": ("New Category", "新类别"),
    "Danh mục đang có khoản chi thì không xoá được; có thể đổi tên hoặc màu.": (
        "A category with spending in it can't be deleted; you can rename it or change its color.",
        "有支出的类别无法删除；可以重命名或更改颜色。"),
    "Dừng chu kỳ": ("End Period", "结束周期"),
    "Dừng chu kỳ “\\(cycle.name)”?": ("Dừng chu kỳ “%@”?", "End “%@”?", "结束“%@”？"),
    "Dừng và mở chu kỳ mới": ("End and Start a New Period", "结束并开始新周期"),
    "Ghi chú": ("Note", "备注"),
    "Ghi khoản chi": ("Add Spending", "记一笔支出"),
    "Ghi tiền vào, tiền chi theo chu kỳ; xem chi mỗi ngày và theo danh mục.": (
        "Track money in and out by period; see spending per day and by category.", "按周期记录收入与支出；查看每日及各类别的支出。"),
    "Giải trí": ("Entertainment", "娱乐"),
    "Gợi ý": ("Suggestions", "建议"),
    "Hiện số dư": ("Show Balance", "显示余额"),
    "Hoá đơn": ("Bills", "账单"),
    "Học tập": ("Education", "学习"),
    "Khoản chi mới": ("New Spending", "新支出"),
    "Khác": ("Other", "其他"),
    "Không bắt buộc": ("Optional", "可选"),
    "Không tải được chu kỳ": ("Couldn't Load the Period", "无法加载周期"),
    "Lưu": ("Save", "保存"),
    "Lịch sử": ("History", "历史记录"),
    "Mua sắm": ("Shopping", "购物"),
    "Nguồn tiền": ("Source", "资金来源"),
    "Ngày": ("Date", "日期"),
    "Nhà ở": ("Housing", "住房"),
    "Số dư cuối kỳ": ("Closing Balance", "期末余额"),
    "Số dư hiện tại": ("Current Balance", "当前余额"),
    "Số tiền bạn đang có lúc bắt đầu chu kỳ.": ("The money you have at the start of the period.", "周期开始时你手上的钱。"),
    "Số tiền thực tế đang có": ("Money You Actually Have", "实际持有金额"),
    "Số tiền đầu kỳ": ("Starting Amount", "期初金额"),
    "Sức khoẻ": ("Health", "健康"),
    "Sửa danh mục": ("Edit Category", "编辑类别"),
    "Sửa khoản chi": ("Edit Spending", "编辑支出"),
    "Sửa tiền cộng thêm": ("Edit Money Added", "编辑追加金额"),
    "Theo sổ còn \\(Money.text(cycle.balance, locale)). Số bạn nhập là tiền đầu kỳ của chu kỳ mới.": (
        "Theo sổ còn %@. Số bạn nhập là tiền đầu kỳ của chu kỳ mới.",
        "The records say %@ is left. The amount you enter starts the new period.",
        "账面余额为 %@。你输入的金额将作为新周期的期初金额。"),
    "Thêm tiền": ("Add Money", "追加金额"),
    "Tiền cộng thêm": ("Money Added", "追加金额"),
    "Tiền đầu kỳ": ("Starting Amount", "期初金额"),
    "Tên chu kỳ": ("Period Name", "周期名称"),
    "Tên chu kỳ mới": ("New Period's Name", "新周期名称"),
    "Tên danh mục": ("Category Name", "类别名称"),
    "Tạo chu kỳ": ("Create a Period", "创建周期"),
    "Tạo chu kỳ đầu tiên với số tiền đang có, rồi ghi các khoản chi vào đó.": (
        "Create your first period with the money you have now, then record your spending in it.",
        "用你现在手上的钱创建第一个周期，然后在其中记录支出。"),
    "Tổng tiền trong kỳ": ("Total for the Period", "本期总金额"),
    "Từ \\(cycle.startedAt.formatted(date: .abbreviated, time: .omitted))": ("Từ %@", "Since %@", "自 %@ 起"),
    "Tỷ trọng danh mục": ("Share by Category", "各类别占比"),
    "Ví dụ: Lương tháng 12": ("For example: December salary", "例如：12 月工资"),
    "Ví dụ: Tháng 12": ("For example: December", "例如：12 月"),
    "còn lại": ("left", "剩余"),
    "Ăn uống": ("Food & Drink", "餐饮"),
    "Đang dùng": ("Current", "进行中"),
    "Đi lại": ("Transport", "交通"),
    "Đã chi": ("Spent", "已支出"),
    "Đã dừng": ("Ended", "已结束"),
    "Đã dừng với số tiền thực tế \\(Money.text(end, locale)), là tiền đầu kỳ của chu kỳ sau.": (
        "Đã dừng với số tiền thực tế %@, là tiền đầu kỳ của chu kỳ sau.",
        "Ended with %@ actually on hand, which started the next period.",
        "结束时实际持有 %@，作为下一周期的期初金额。"),
    "Đổi tên": ("Rename", "重命名"),
    "Đổi tên chu kỳ": ("Rename Period", "重命名周期"),
    "Ẩn số dư": ("Hide Balance", "隐藏余额"),
    "Báo cáo": ("Report", "报表"),
    "\\(chat.unreadTotal) chưa đọc": ("%lld chưa đọc", "%lld unread", "%lld 条未读"),
    "Thoát Chat?": ("Leave Chat?", "退出聊天？"),
    "Thoát Chi tiêu?": ("Leave Spending?", "退出支出？"),
    "Nhấn giữ Trang chủ để thoát ngay, không cần hỏi.": (
        "Touch and hold Home to leave at once, without this question.", "长按“首页”可直接退出，无需确认。"),
    "Ở lại": ("Stay", "留下"),
    "Đăng nhập để gộp tin nhắn Facebook Page, Telegram và Zalo vào một hộp thư.": (
        "Sign in to bring your Facebook Page, Telegram and Zalo messages into one inbox.",
        "登录后即可将 Facebook 主页、Telegram 和 Zalo 的消息汇集到一个收件箱。"),
    "Đăng nhập để ghi chi tiêu theo chu kỳ, lưu theo tài khoản.": (
        "Sign in to record your spending by period, saved to your account.", "登录后即可按周期记录支出，并保存到你的账户。"),
    "Tin nhắn Facebook Page, Telegram và Zalo trong một hộp thư.": (
        "Facebook Page, Telegram and Zalo messages in one inbox.", "在一个收件箱中查看 Facebook 主页、Telegram 和 Zalo 消息。"),
    "Để dùng Chat và Chi tiêu cá nhân.": ("To use Chat and Personal Spending.", "以使用聊天和个人支出。"),
    "Khi bật: tin nhắn mới không báo ra ngoài app và biểu tượng app không hiện số tin chưa đọc.": (
        "When on: new messages send no alerts outside the app, and the app icon shows no unread count.",
        "开启后：新消息不会在应用外发出通知，应用图标也不显示未读数。"),
    "Trang mặc định": ("Start Page", "默认页面"),
    "Thêm \\(n) số 0": ("Thêm %lld số 0", "Add %lld zeros", "添加 %lld 个 0"),
    "Ẩn bàn phím": ("Hide Keyboard", "隐藏键盘"),
    "Ghi chi": ("Add Spending", "记支出"),
    "Chu kỳ": ("Periods", "周期"),
    "Chưa có chu kỳ đang chạy": ("No Current Period", "没有进行中的周期"),
    "Khoản chi": ("Transactions", "收支记录"),
    "Lưu khoản chi": ("Save Spending", "保存支出"),
    "Mở Chi tiêu cá nhân": ("Open Personal Spending", "打开个人支出"),
    "Mở Chat": ("Open Chat", "打开聊天"),
    "Rubik": ("Rubik's Cube", "魔方"),
    "**G** là góc trắng–xanh lá–cam. **C** là cạnh xanh lá–cam. Các ô xám có thể là màu bất kỳ. Đổi sang cặp màu khác bằng cách đưa khe tương ứng về trước–phải và so màu theo hai tâm mới.": ("**C** is the white–green–orange corner. **E** is the green–orange edge. Grey stickers can be any colour. For another pair of colours, turn its slot to the front–right and compare with the two new centres.", "**角** 是白–绿–橙角块。**棱** 是绿–橙棱块。灰色格子可以是任意颜色。换成别的颜色对时，把对应槽位转到前右，再按新的两个中心块对照。"),
    "**U** là mặt trên, **R** là mặt phải, **F** là mặt trước. Nhìn thẳng vào mặt đang xoay. Chữ đứng một mình là 90° thuận chiều kim đồng hồ, dấu **'** là ngược chiều, số **2** là 180°. Khoảng trống giữa các cụm chỉ để dễ đọc.": ("**U** is the top face, **R** the right face, **F** the front face. Look straight at the face being turned. A letter alone is 90° clockwise, **'** is counter-clockwise, **2** is 180°. The gaps between groups are only to read them easily.", "**U** 是上面，**R** 是右面，**F** 是前面。正对着要转的那一面看。单独一个字母表示顺时针转 90°，**'** 表示逆时针，**2** 表示 180°。各组之间的空格只是为了便于阅读。"),
    "Nếu một viên mắc ở khe khác, đưa khe đó về trước–phải, thử **R U R'** để lấy viên ra tầng trên. Sau đó đưa khe đích về trước–phải rồi đối chiếu lại hình. Với viên cạnh ở tầng giữa của khe đó, ba nước này cũng đưa cạnh ra ngoài.": ("If a piece is stuck in another slot, turn that slot to the front–right and do **R U R'** to bring the piece to the top layer. Then turn the target slot back to the front–right and compare with the pictures again. For an edge in that slot's middle layer, the same three moves take it out too.", "如果某块卡在别的槽位，把那个槽位转到前右，做 **R U R'** 把它带到顶层。然后把目标槽位转回前右，再对照图。若棱块在那个槽位的中层，这三步也能把它取出。"),
    "Làm dấu cộng trắng ở đáy, khớp bốn cạnh với bốn tâm bên. Trong hình, tâm vàng ở trên, xanh lá ở trước, cam bên phải. Khe đích ở trước–phải.": ("Make the white cross on the bottom, its four edges matching the four side centres. In the pictures the yellow centre is on top, green in front, orange on the right. The target slot is front–right.", "先在底面做好白色十字，四个棱块与四个侧面中心块对齐。图中黄色中心在上，绿色在前，橙色在右。目标槽位在前右。"),
    "41 thế F2L": ("The 41 F2L cases", "F2L 的 41 种情况"),
    "Bảng hình": ("Pictures", "图表"),
    "Bốn thế cơ bản": ("The four basic cases", "四种基本情况"),
    "Ô trắng hướng sang bên": ("White sticker facing the side", "白色朝侧面"),
    "Ô trắng hướng lên": ("White sticker facing up", "白色朝上"),
    "Góc ở tầng đáy": ("Corner in the bottom layer", "角块在底层"),
    "Cạnh ở trong khe": ("Edge in the slot", "棱块在槽内"),
    "Cả hai viên ở trong khe": ("Both pieces in the slot", "两块都在槽内"),
    "Chọn loại khối để học giải.": ("Pick a cube to learn to solve.", "选择要学习还原的魔方。"),
    "Chọn một nước trong công thức để xem ngay kết quả sau nước đó.": ("Pick a move in the algorithm to see the cube right after it.", "点击公式中的任意一步，立即查看该步之后的魔方。"),
    "Chọn trường hợp": ("Pick a case", "选择情况"),
    "CÔNG THỨC": ("ALGORITHM", "公式"),
    "Cách cầm khối và đọc hình": ("How to hold the cube and read the pictures", "如何拿魔方和看图"),
    "Góc": ("Corner", "角块"),
    "Cạnh": ("Edge", "棱块"),
    "Cặp đã vào khe. Hai màu bên khớp tâm xanh lá và tâm cam.": ("The pair is in its slot. Its two side colours match the green and orange centres.", "这一对已进入槽位，两侧颜色与绿色和橙色中心块对齐。"),
    "Ghép góc trắng với cạnh tầng giữa rồi đưa cả cặp vào khe.": ("Pair a white corner with its middle-layer edge and insert the pair into its slot.", "把白色角块与中层棱块配对，再一起放入槽位。"),
    "Ghép một góc trắng với cạnh tầng giữa cùng màu. Đưa cả cặp vào khe giữa hai tâm tương ứng, rồi lặp lại cho ba khe còn lại.": ("Pair a white corner with the middle-layer edge of the same colours. Put the pair into the slot between its two centres, then do the same for the other three slots.", "把一个白色角块与同色的中层棱块配对，把这一对放进两个对应中心块之间的槽位，再对其余三个槽位重复同样的步骤。"),
    "Học giải khối 3×3 theo từng phương pháp, có công thức và hình minh hoạ cho từng nước.": ("Learn to solve the 3×3 method by method, with algorithms and a picture for every move.", "按方法学习还原三阶魔方，每一步都有公式和图示。"),
    "HÌNH BẮT ĐẦU": ("START", "开始"),
    "Hình khối Rubik": ("The cube", "魔方图"),
    "Học giải Rubik: tập từng phần, xem khối thay đổi sau mỗi nước.": ("Learn to solve the Rubik's Cube: practise each part, watch the cube after every move.", "学习还原魔方：逐个部分练习，每一步都能看到魔方的变化。"),
    "Lùi": ("Back", "后退"),
    "Lọc nhóm": ("Group", "分组"),
    "Rubik 3×3": ("Rubik's Cube 3×3", "三阶魔方"),
    "Thoát Rubik?": ("Leave Rubik?", "退出魔方？"),
    "Trở lại hình khối": ("Back to the cube", "返回立体图"),
    "Tìm thế trên khối của bạn": ("Find the case on your cube", "在你的魔方上找到情况"),
    "Tạo thế này từ khối đã giải": ("Make this case from a solved cube", "从已还原的魔方做出这个情况"),
    "Tất cả 41 thế": ("All 41 cases", "全部 41 种情况"),
    "Về đầu": ("Start over", "回到开头"),
    "Xem cả 6 mặt": ("See all 6 faces", "查看全部 6 面"),
    "ĐÃ GIẢI XONG": ("SOLVED", "已完成"),
    "Đánh số theo SpeedCubeDB. Mỗi trường hợp có một cách giải dùng các mặt U, R, F. Nếu bảng khác dùng số khác, đối chiếu vị trí và hướng của hai viên.": ("Numbered as on SpeedCubeDB. Each case has one solution using the U, R and F faces. If another chart numbers them differently, compare where the two pieces are and how they face.", "编号与 SpeedCubeDB 相同。每种情况给出一个只用 U、R、F 面的解法。如果其他表格编号不同，请对照两块的位置和朝向。"),
    "Đặt khe cần giải ở trước–phải. So vị trí góc, hướng ô trắng và màu ô mặt trên của cạnh. Chọn hình trùng để tập.": ("Put the slot to solve at the front–right. Compare where the corner is, where its white sticker faces and the colour on top of the edge. Pick the matching picture to practise it.", "把要还原的槽位放在前右。对比角块的位置、白色贴纸的朝向以及棱块顶面的颜色，选择相同的图来练习。"),
    "SAU NƯỚC \\(step) / \\(last)": ("SAU NƯỚC %lld / %lld", "AFTER MOVE %lld / %lld", "第 %lld / %lld 步之后"),
    "Sau nước \\(move.number): \\(move.name)": ("Sau nước %lld: %@", "After move %lld: %@", "第 %lld 步之后：%@"),
    "Cạnh nằm trong khe, bị lật (hai màu ngược tâm).": ("Edge in the slot, flipped (its two colours opposite their centres).", "棱块在槽内但翻转（两种颜色与中心块相反）。"),
    "Cạnh nằm trong khe, khớp cả hai tâm.": ("Edge in the slot, matching both centres.", "棱块在槽内，与两个中心块都对齐。"),
    "Cạnh trên–phải, ô cam hướng lên.": ("Edge top–right, orange sticker up.", "棱块在上右，橙色朝上。"),
    "Cạnh trên–phải, ô xanh lá hướng lên.": ("Edge top–right, green sticker up.", "棱块在上右，绿色朝上。"),
    "Cạnh trên–sau, ô cam hướng lên.": ("Edge top–back, orange sticker up.", "棱块在上后，橙色朝上。"),
    "Cạnh trên–sau, ô xanh lá hướng lên.": ("Edge top–back, green sticker up.", "棱块在上后，绿色朝上。"),
    "Cạnh trên–trái, ô cam hướng lên.": ("Edge top–left, orange sticker up.", "棱块在上左，橙色朝上。"),
    "Cạnh trên–trái, ô xanh lá hướng lên.": ("Edge top–left, green sticker up.", "棱块在上左，绿色朝上。"),
    "Cạnh trên–trước, ô cam hướng lên.": ("Edge top–front, orange sticker up.", "棱块在上前，橙色朝上。"),
    "Cạnh trên–trước, ô xanh lá hướng lên.": ("Edge top–front, green sticker up.", "棱块在上前，绿色朝上。"),
    "Góc dưới–trước–phải, ô trắng hướng ra trước.": ("Corner bottom–front–right, white sticker facing front.", "角块在下前右，白色朝前。"),
    "Góc dưới–trước–phải, ô trắng hướng sang phải.": ("Corner bottom–front–right, white sticker facing right.", "角块在下前右，白色朝右。"),
    "Góc dưới–trước–phải, ô trắng hướng xuống đáy.": ("Corner bottom–front–right, white sticker facing down.", "角块在下前右，白色朝下。"),
    "Góc trên–trước–phải, ô trắng hướng lên trên.": ("Corner top–front–right, white sticker facing up.", "角块在上前右，白色朝上。"),
    "Góc trên–trước–phải, ô trắng hướng ra trước.": ("Corner top–front–right, white sticker facing front.", "角块在上前右，白色朝前。"),
    "Góc trên–trước–phải, ô trắng hướng sang phải.": ("Corner top–front–right, white sticker facing right.", "角块在上前右，白色朝右。"),
    "Khoá màn hình máy tính": ("Lock the computer's screen", "锁定电脑屏幕"),
    "Mở khoá màn hình máy tính": ("Unlock the computer's screen", "解锁电脑屏幕"),
    "Máy tính không trả lời.": ("The computer doesn't answer.", "电脑没有响应。"),
    "Mở Extension Remote trên laptop Windows: máy tính hiện mã QR và mã 6 số. Cùng Wi-Fi thì quét là vào; ở xa (4G, 5G, Wi-Fi khác) thì bật Tailscale trên cả laptop và điện thoại, cùng một tài khoản. Kết nối một lần là máy được lưu, lần sau chạm tên máy là vào.": (
        "Open Extension Remote on the Windows laptop: it shows a QR code and a 6-digit code. On the same Wi-Fi, scan and you're in; from elsewhere (4G, 5G, another Wi-Fi), turn on Tailscale on both the laptop and the phone, with the same account. Once connected, the computer is saved: next time, tap its name.",
        "在 Windows 笔记本上打开 Extension Remote：电脑会显示二维码和 6 位代码。同一 Wi-Fi 下扫码即可连接；在别处（4G、5G 或其他 Wi-Fi）时，请在笔记本和手机上用同一账户开启 Tailscale。连接一次后电脑会被保存，下次点按名称即可连接。"),
    "Máy tính đã lưu": ("Saved computers", "已保存的电脑"),
    "Chạm để kết nối, không cần mã. Ở xa (4G, 5G, Wi-Fi khác) thì cần bật Tailscale trên cả hai máy.": (
        "Tap to connect, no code needed. From elsewhere (4G, 5G, another Wi-Fi), Tailscale must be on on both devices.",
        "点按即可连接，无需代码。在别处（4G、5G 或其他 Wi-Fi）时，需要在两台设备上都开启 Tailscale。"),
    "Máy tính đã quên điện thoại này. Quét mã QR hoặc nhập mã 6 số để lưu lại.": (
        "The computer forgot this phone. Scan the QR code or enter the 6-digit code to save it again.",
        "电脑已忘记这部手机。请扫描二维码或输入 6 位代码以重新保存。"),
    "Nhập địa chỉ máy tính": ("Enter the computer's address", "输入电脑地址"),
    "Địa chỉ (VD 100.101.102.103)": ("Address (e.g. 100.101.102.103)", "地址（例如 100.101.102.103）"),
    "Địa chỉ Wi-Fi hoặc Tailscale hiện trên cửa sổ Extension Remote.": ("The Wi-Fi or Tailscale address shown in the Extension Remote window.", "Extension Remote 窗口中显示的 Wi-Fi 或 Tailscale 地址。"),
    "Địa chỉ không đúng: nhập dạng 100.101.102.103 hoặc 192.168.1.5.": ("Invalid address: type it like 100.101.102.103 or 192.168.1.5.", "地址无效：请按 100.101.102.103 或 192.168.1.5 的格式输入。"),
    "Bàn phím": ("Keyboard", "键盘"),
    "Chuột phải": ("Right click", "右键"),
    "Chuột trái": ("Left click", "左键"),
    "Cuộn": ("Scroll", "滚动"),
    "Kết nối lại": ("Reconnect", "重新连接"),
    "Máy này không quét được mã QR: hãy chọn máy tính ở dưới và nhập mã.": ("This phone can't scan QR codes: pick the computer below and type its code.", "此设备无法扫描二维码：请在下方选择电脑并输入代码。"),
    "Máy tính sẽ được ngắt kết nối.": ("The computer will be disconnected.", "将断开与电脑的连接。"),
    "Máy tính trong mạng": ("Computers on this network", "此网络中的电脑"),
    "Máy tính đang được một điện thoại khác điều khiển.": ("The computer is being controlled from another phone.", "电脑正被另一部手机控制。"),
    "Máy tính đã ngắt kết nối.": ("The computer ended the connection.", "电脑已断开连接。"),
    "Mã 6 số": ("6-digit code", "6 位代码"),
    "Mã QR này không phải của Extension Remote.": ("This QR code isn't from Extension Remote.", "此二维码不是 Extension Remote 的。"),
    "Mã gồm 6 số, hiện trên màn hình máy tính.": ("The code has 6 digits, shown on the computer's screen.", "代码为 6 位数字，显示在电脑屏幕上。"),
    "Mã không đúng. Xem lại mã 6 số trên màn hình máy tính.": ("Wrong code. Check the 6-digit code on the computer's screen.", "代码错误。请核对电脑屏幕上的 6 位代码。"),
    "Mất kết nối với máy tính.": ("Lost the connection to the computer.", "与电脑的连接已断开。"),
    "Nhập mã trên máy tính": ("Enter the code shown on the computer", "输入电脑上显示的代码"),
    "Phải": ("Right", "右"),
    "Quét mã QR": ("Scan QR Code", "扫描二维码"),
    "Quét mã QR trên máy tính": ("Scan the QR code on the computer", "扫描电脑上的二维码"),
    "Thoát điều khiển máy tính?": ("Stop controlling the computer?", "退出电脑控制？"),
    "Trái": ("Left", "左"),
    "Đang tìm máy tính trong mạng…": ("Looking for computers on the network…", "正在查找网络中的电脑…"),
    "Điều khiển máy tính": ("Remote Computer", "远程控制电脑"),
    "Điện thoại làm chuột và bàn phím cho laptop Windows cùng Wi-Fi.": ("Your phone as the mouse and keyboard of a Windows laptop on the same Wi-Fi.", "用手机作为同一 Wi-Fi 下 Windows 笔记本的鼠标和键盘。"),
    "Mất kết nối với máy tính: \\(reason)": ("Mất kết nối với máy tính: %@", "Lost the connection to the computer: %@", "与电脑的连接已断开：%@"),
    "Đang kết nối tới \\(session.name)…": ("Đang kết nối tới %@…", "Connecting to %@…", "正在连接 %@…"),
    "Khoá chức năng": ("Feature lock", "功能锁"),
    "Đổi khoá chức năng": ("Change the feature lock", "更改功能锁"),
    "Khi bật, mở chức năng phải qua Face ID hoặc mật mã máy; khoá lại khi app vào nền hoặc về Trang chủ. Bật, tắt cũng cần xác thực.": (
        "When on, the feature opens only with Face ID or the passcode, and locks again when the app goes to the background or back Home. Turning it on or off needs them too.",
        "开启后，需要面容 ID 或设备密码才能打开该功能；应用进入后台或返回首页时重新锁定。开启或关闭也需要验证。"),
    "Mở khoá": ("Unlock", "解锁"),
    "Trang chủ": ("Home", "首页"),
    "Tạo chu kỳ với số tiền đang có để bắt đầu ghi chi tiêu.": (
        "Create a period with the money you have now to start recording your spending.", "用你现在手上的钱创建一个周期，开始记录支出。"),
    "Về trang chủ": ("Back to Home", "返回首页"),
    "Xác thực bằng Face ID hoặc mật mã để mở.": ("Use Face ID or your passcode to open it.", "使用面容 ID 或密码打开。"),
    "Bấm giờ giải": ("Solve timer", "还原计时"),
    "Bỏ 1 lượt nhanh nhất và 1 lượt chậm nhất": ("Leave out the fastest and the slowest solve", "去掉 1 次最快和 1 次最慢"),
    "Chưa có lượt nào.": ("No solves yet.", "还没有成绩。"),
    "Chạm để dừng": ("Tap to stop", "轻触以停止"),
    "CÁC LƯỢT": ("SOLVES", "成绩"),
    "Cần ít nhất 3 lượt": ("Needs at least 3 solves", "至少需要 3 次"),
    "Giữ 0,5 giây rồi thả để bắt đầu, chạm để dừng. Lưu các lượt và tính trung bình.": (
        "Hold for half a second and let go to start, tap to stop. Keeps your solves and their average.",
        "按住 0.5 秒后松开即开始，轻触即停止。记录每次成绩并计算平均。"),
    "Giữ đủ 0,5 giây…": ("Keep holding for half a second…", "请按住满 0.5 秒…"),
    "Giữ tay trên ô này ít nhất 0,5 giây, thả ra để bắt đầu": (
        "Hold this box for at least half a second, let go to start", "按住此区域至少 0.5 秒，松开即开始"),
    "Reset các lượt": ("Reset solves", "清空成绩"),
    "Thả ra để bắt đầu": ("Let go to start", "松开即开始"),
    "Trung bình:": ("Average:", "平均："),
    "Xoá lượt": ("Delete solve", "删除成绩"),
    # CFOP (Rubik → 3×3 → CFOP → Cross, F2L, OLL, PLL)
    "Chọn cách giải để tập.": ("Pick a method to practise.", "选择一种还原方法开始练习。"),
    "Giải theo 4 bước: Cross, F2L, OLL, PLL.": ("Solved in 4 steps: Cross, F2L, OLL, PLL.", "分 4 步还原：十字、F2L、OLL、PLL。"),
    "Giải Rubik 3×3 theo 4 bước, làm lần lượt từ trên xuống. Chọn một bước để tập.": ("Solve the 3×3 in 4 steps, one after the other from the top. Pick a step to practise.", "分 4 步还原三阶魔方，从上到下依次进行。选择一步开始练习。"),
    "Bước 1 · Cross": ("Step 1 · Cross", "第 1 步 · 十字"),
    "Bước 2 · F2L · 41 thế": ("Step 2 · F2L · 41 cases", "第 2 步 · F2L · 41 种情况"),
    "Bước 3 · OLL · 57 thế": ("Step 3 · OLL · 57 cases", "第 3 步 · OLL · 57 种情况"),
    "Bước 4 · PLL · 21 thế": ("Step 4 · PLL · 21 cases", "第 4 步 · PLL · 21 种情况"),
    "Làm dấu cộng trắng ở đáy.": ("Make the white cross on the bottom.", "在底面做出白色十字。"),
    "Xoay để cả mặt trên có màu vàng.": ("Turn the cube so the whole top face is yellow.", "转动使整个顶面变成黄色。"),
    "Hoán đổi các viên tầng trên để hoàn thành khối.": ("Swap the top layer's pieces into place to finish the cube.", "交换顶层各块的位置以完成魔方。"),
    "Giữ tâm vàng trên, xanh lá trước và cam bên phải. **U, D, R, L, F, B** là trên, dưới, phải, trái, trước, sau. Nhìn thẳng vào mặt được gọi tên. Chữ đơn xoay thuận chiều kim đồng hồ, dấu nháy xoay ngược, số 2 xoay nửa vòng.": (
        "Hold the cube with the yellow centre on top, green in front and orange on the right. **U, D, R, L, F, B** are the top, bottom, right, left, front and back faces. Look straight at the face named. A letter alone turns it clockwise, a prime (') counter-clockwise, a 2 half a turn.",
        "黄色中心朝上、绿色朝前、橙色在右手握住魔方。**U、D、R、L、F、B** 分别是上、下、右、左、前、后面。正对着所指的那一面看。单个字母表示顺时针转，带撇号表示逆时针，2 表示转半圈。"),
    "**r** và **l** xoay hai lớp cùng phía. **M** xoay lớp giữa theo chiều mặt trái. **x** và **y** xoay cả khối theo chiều R và U. Ô xám không cần đối chiếu. Chọn từng nước để xem hình sau khi xoay.": (
        "**r** and **l** turn two layers on that side. **M** turns the middle layer the way L does. **x** and **y** turn the whole cube the way R and U do. Grey stickers need not be matched. Pick each move to see the cube after it.",
        "**r** 和 **l** 表示同侧两层一起转。**M** 表示中间层按 L 的方向转。**x** 和 **y** 表示整个魔方按 R 和 U 的方向转。灰色格子无需对照。点击每一步可查看转动后的魔方。"),
    "Xoay mặt trên": ("Turn the top face", "将上面"),
    "Xoay mặt dưới": ("Turn the bottom face", "将下面"),
    "Xoay mặt trước": ("Turn the front face", "将前面"),
    "Xoay mặt sau": ("Turn the back face", "将后面"),
    "Xoay mặt phải": ("Turn the right face", "将右面"),
    "Xoay mặt trái": ("Turn the left face", "将左面"),
    "Xoay hai lớp phải theo R": ("Turn the two right layers (as R)", "将右侧两层（同 R）"),
    "Xoay hai lớp trái theo L": ("Turn the two left layers (as L)", "将左侧两层（同 L）"),
    "Xoay lớp giữa theo L": ("Turn the middle layer (as L)", "将中间层（同 L）"),
    "Xoay cả khối theo R": ("Turn the whole cube (as R)", "将整个魔方（同 R）"),
    "Xoay cả khối theo U": ("Turn the whole cube (as U)", "将整个魔方（同 U）"),
    "90° thuận chiều kim đồng hồ.": ("90° clockwise.", "顺时针转 90°。"),
    "90° ngược chiều kim đồng hồ.": ("90° counter-clockwise.", "逆时针转 90°。"),
    "180° (nửa vòng).": ("180° (half a turn).", "转 180°（半圈）。"),
    "\\(turn) \\(angle)": ("%@ %@", "%@ %@", "%1$@%2$@"),
    "Nước tiếp theo là \\(move). \\(CFOPText.say(move))": ("Nước tiếp theo là %@. %@", "The next move is %@. %@", "下一步是 %@。%@"),
    "Luyện \\(stepContent.label(item))": ("Luyện %@", "Practise %@", "练习%@"),
    "Thế \\(item.number)": ("Thế %@", "Case %@", "情况 %@"),
    "Trường hợp \\(item.number)": ("Trường hợp %@", "Case %@", "情况 %@"),
    "Cross · Dấu cộng trắng": ("Cross · The white cross", "十字 · 白色十字"),
    "Bước 1 của CFOP. Sáu ví dụ giúp tập đưa cạnh trắng về đáy. Khi giải thực tế, hãy chọn thứ tự các cạnh theo trạng thái khối.": ("Step 1 of CFOP. Six examples to practise bringing the white edges to the bottom. On a real solve, choose the order of the edges from how the cube looks.", "CFOP 第 1 步。六个例子帮助练习把白色棱块放到底面。实际还原时，请根据魔方状态决定棱块的顺序。"),
    "Một cạnh": ("One edge", "单个棱块"),
    "Phối hợp nhiều nước": ("Several moves together", "多步组合"),
    "Bốn cạnh trắng ở đáy và cả bốn màu bên khớp tâm.": ("The four white edges are on the bottom and all four side colours match their centres.", "四个白色棱块都在底面，四种侧面颜色都与中心块对齐。"),
    "Giữ tâm trắng ở đáy. Chọn “Xem cả 6 mặt” để theo dõi cạnh trắng và màu tâm bên.": ("Keep the white centre on the bottom. Pick “See all 6 faces” to follow the white edges and the side centres' colours.", "保持白色中心在底面。选择“查看全部 6 面”来跟踪白色棱块和侧面中心块的颜色。"),
    "Tất cả 6 thế": ("All 6 cases", "全部 6 种情况"),
    "CFOP 3×3 · Cross · Các ví dụ luyện dấu cộng": ("CFOP 3×3 · Cross · Examples to practise the cross", "CFOP 三阶 · 十字 · 十字练习示例"),
    "Cạnh ở mặt trước": ("Edge on the front face", "棱块在前面"),
    "Xoay tầng trên để khớp tâm": ("Turn the top layer to match the centre", "转动顶层对齐中心块"),
    "Đưa hai cạnh về đáy": ("Bring two edges down", "把两个棱块放到底面"),
    "Đưa cạnh tầng giữa vào khe": ("Bring a middle-layer edge down", "把中层棱块放到底面"),
    "Hoàn thành bốn cạnh": ("Finish all four edges", "完成四个棱块"),
    "57 thế OLL": ("The 57 OLL cases", "OLL 的 57 种情况"),
    "Bước 3 của CFOP. Sau F2L, xoay để cả mặt trên có màu vàng.": ("Step 3 of CFOP. After F2L, turn the cube so the whole top face is yellow.", "CFOP 第 3 步。完成 F2L 后，转动使整个顶面变成黄色。"),
    "Theo số cạnh vàng hướng lên · 0": ("Yellow edges facing up · 0", "朝上的黄色棱块 · 0"),
    "Theo số cạnh vàng hướng lên · 2": ("Yellow edges facing up · 2", "朝上的黄色棱块 · 2"),
    "Theo số cạnh vàng hướng lên · 4": ("Yellow edges facing up · 4", "朝上的黄色棱块 · 4"),
    "Toàn bộ mặt trên đã vàng. Tiếp theo là PLL.": ("The whole top face is yellow. Next is PLL.", "整个顶面已是黄色。接下来是 PLL。"),
    "Đối chiếu các ô vàng trên mặt U và bốn dải bên. Dải dưới hình là phía trước (F).": ("Compare the yellow stickers on the U face and the four side strips. The strip at the bottom of the picture is the front (F).", "对照 U 面上的黄色格子和四周的侧边条。图下方的边条是前面（F）。"),
    "Tất cả 57 thế": ("All 57 cases", "全部 57 种情况"),
    "CFOP 3×3 · OLL · Tham khảo danh mục công thức: aqchess.com/rubik/algorithms": ("CFOP 3×3 · OLL · Algorithm list for reference: aqchess.com/rubik/algorithms", "CFOP 三阶 · OLL · 参考公式列表：aqchess.com/rubik/algorithms"),
    "21 thế PLL": ("The 21 PLL cases", "PLL 的 21 种情况"),
    "Bước 4 của CFOP. Sau OLL, hoán đổi vị trí các viên tầng trên để hoàn thành khối.": ("Step 4 of CFOP. After OLL, swap the top layer's pieces into place to finish the cube.", "CFOP 第 4 步。完成 OLL 后，交换顶层各块的位置以完成魔方。"),
    "Chỉ đổi góc": ("Corners only", "只换角块"),
    "Đổi góc và cạnh": ("Corners and edges", "角块和棱块都换"),
    "Chỉ đổi cạnh": ("Edges only", "只换棱块"),
    "Các viên tầng cuối đã đúng vị trí.": ("The last layer's pieces are all in place.", "最后一层的各块都已到位。"),
    "So các dải màu quanh mặt trên. Dải dưới hình là phía trước (F). Nếu cả tầng trên đã cùng mẫu nhưng lệch tâm, chỉnh U sau khi giải.": ("Compare the colour strips around the top face. The strip at the bottom of the picture is the front (F). If the whole top layer matches but is off from the centres, adjust U after solving.", "对照顶面四周的颜色条。图下方的边条是前面（F）。如果整个顶层图案一致但与中心块错开，还原后再调整 U。"),
    "Tất cả 21 thế": ("All 21 cases", "全部 21 种情况"),
    "CFOP 3×3 · PLL · Tham khảo danh mục công thức: aqchess.com/rubik/algorithms": ("CFOP 3×3 · PLL · Algorithm list for reference: aqchess.com/rubik/algorithms", "CFOP 三阶 · PLL · 参考公式列表：aqchess.com/rubik/algorithms"),
}

# the app's own wording of a few errors (the web's mention its own pages)
APP_ERRORS = {
    "CYCLE_ACTIVE": (
        "Đã có một chu kỳ đang chạy. Hãy dừng nó để mở chu kỳ mới.",
        "A period is already running. End it to start a new one.",
        "已有一个进行中的周期。请先结束它再开始新周期。"),
    "CYCLE_ENDED": (
        "Chu kỳ này đã dừng, không ghi thêm hay sửa được nữa.",
        "This period has ended: nothing can be added or changed.",
        "此周期已结束，不能再添加或修改。"),
    "NOTE_REQUIRED": ("Hãy ghi nguồn tiền.", "Enter where the money came from.", "请填写资金来源。"),
    "CATEGORY_REQUIRED": ("Hãy chọn danh mục.", "Choose a category.", "请选择类别。"),
    "CATEGORY_TAKEN": ("Đã có danh mục tên này.", "There's already a category with this name.", "已有同名类别。"),
    "CATEGORY_IN_USE": (
        "Danh mục đang có khoản chi nên không xoá được. Có thể đổi tên hoặc màu.",
        "This category has spending in it, so it can't be deleted. You can rename it or change its color.",
        "此类别中有支出，无法删除。可以重命名或更改颜色。"),
    "TOO_MANY_CATEGORIES": ("Đã đủ 50 danh mục.", "You already have 50 categories.", "类别已达 50 个上限。"),
    "TOO_MANY_ENTRIES": (
        "Chu kỳ đã đủ 5.000 giao dịch. Hãy mở chu kỳ mới.",
        "This period has reached 5,000 transactions. Start a new period.",
        "此周期已达 5000 笔交易。请开始新周期。"),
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
        "Quét mã QR trên máy tính để điều khiển nó.", "Scans the QR code on a computer to control it.",
        "扫描电脑上的二维码以控制它。"),
    "NSLocalNetworkUsageDescription": (
        "Tìm và điều khiển máy tính chạy Extension Remote trong cùng mạng Wi-Fi.",
        "Finds and controls computers running Extension Remote on the same Wi-Fi.",
        "查找并控制同一 Wi-Fi 中运行 Extension Remote 的电脑。"),
    "NSFaceIDUsageDescription": (
        "Mở các đoạn chat đã ẩn và các chức năng đã khoá.", "Opens your hidden chats and the features you locked.",
        "打开已隐藏的聊天和已锁定的功能。"),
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
