"""English and Chinese for the texts of Mã QR chuyển khoản (Extension/Features/BankQR), merged into TEXTS by strings.py.
Same shape as TEXTS: code text -> (en, zh), or code text -> (catalog key, en, zh) when it has \\(...)."""

BANKQR_TEXTS = {
    "Mã QR": ("QR Code", "二维码"),
    "Mã QR chuyển khoản": ("Bank Transfer QR", "银行转账二维码"),
    "Mã QR nhận tiền vào tài khoản ngân hàng, điền sẵn được số tiền và nội dung.": (
        "A QR code to receive money in your Vietnamese bank account, with the amount and note filled in.",
        "为您的越南银行账户生成收款二维码，可预先填好金额和附言。"),
    "Chưa có tài khoản nhận tiền": ("No Receiving Account Yet", "还没有收款账户"),
    "Nhập tài khoản một lần, mã QR luôn có sẵn mỗi khi bạn mở màn này.": (
        "Enter the account once, and its QR code is ready each time you open this screen.",
        "账户只需输入一次，之后每次打开都有现成的二维码。"),
    "Thiết lập tài khoản": ("Set Up the Account", "设置账户"),
    "Cài đặt tài khoản": ("Account Settings", "账户设置"),
    "Bấm Tạo QR để lấy mã mới": ("Tap Create QR to get the new code", "点击“生成二维码”获取新码"),
    "Người chuyển tự nhập số tiền": ("The sender types the amount", "由付款人输入金额"),
    "Sao chép số tài khoản": ("Copy the account number", "拷贝账号"),
    "Chia sẻ ảnh": ("Share Picture", "分享图片"),
    "Lưu ảnh": ("Save Picture", "存储图片"),
    "Mỗi lần chuyển nhanh phải dưới 500 triệu đồng.": (
        "One fast transfer must be under 500 million VND.", "每笔快速转账须低于 5 亿越南盾。"),
    "Để trống thì người chuyển tự nhập.": ("Left empty, the sender types it.", "留空则由付款人输入。"),
    "Ví dụ: Tien an trua": ("For example: Lunch money", "例如：Tien an trua"),
    "Trong mã: \\(wanted.note)": ("Trong mã: %@", "In the code: %@", "二维码中：%@"),
    "Không bắt buộc. Tối đa \\(TransferCode.noteMax) ký tự, tự bỏ dấu.": (
        "Không bắt buộc. Tối đa %lld ký tự, tự bỏ dấu.", "Optional. Up to %lld characters; accents are removed.",
        "选填。最多 %lld 个字符，声调符号会自动去除。"),
    "Nội dung chỉ dùng được chữ cái không dấu và số.": (
        "The note can only use letters without accents and digits.", "附言只能使用不带声调的字母和数字。"),
    "Tạo QR": ("Create QR", "生成二维码"),
    "Về mã mặc định": ("Back to the Default Code", "恢复默认码"),
    "Tài khoản nhận tiền": ("Receiving Account", "收款账户"),
    "Nhập số tài khoản": ("Enter the number", "输入账号"),
    "Chọn ngân hàng": ("Choose a bank", "选择银行"),
    "Tìm ngân hàng": ("Search banks", "搜索银行"),
    "Không tìm thấy ngân hàng": ("No Bank Found", "未找到银行"),
    "Phổ biến": ("Most Used", "常用"),
    "Ngân hàng khác": ("Other Banks", "其他银行"),
    "Số tài khoản có từ 6 đến 19 chữ số hoặc chữ cái không dấu.": (
        "An account number has 6 to 19 digits or letters without accents.", "账号为 6 到 19 位数字或不带声调的字母。"),
    "Tên chủ tài khoản": ("Account Holder's Name", "户名"),
    "Chỉ hiện dưới mã QR. Khi quét, ứng dụng ngân hàng tự hiện tên thật.": (
        "Only shown under the QR code. When scanned, the banking app shows the real name itself.",
        "仅显示在二维码下方。扫码时银行 App 会自动显示真实户名。"),
    "Chỉ lưu trên điện thoại này, không gửi đi đâu. Lưu xong, bạn nên tự quét thử một lần.": (
        "Kept on this phone only and sent nowhere. Once saved, scan it once to check.",
        "仅保存在此手机上，不会发送到任何地方。保存后请先扫一次确认。"),
    "Xoá tài khoản này": ("Remove This Account", "删除此账户"),
    # a bank's name, the same everywhere
    "BVBank (Bản Việt)": ("BVBank (Bản Việt)", "BVBank (Bản Việt)"),
}
