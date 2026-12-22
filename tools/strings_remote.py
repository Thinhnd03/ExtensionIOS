"""English and Chinese for the texts of Điều khiển máy tính (Extension/Features/Remote), merged into TEXTS by
strings.py. Same shape as TEXTS: code text -> (en, zh), or code text -> (catalog key, en, zh) when it has \\(...)."""

REMOTE_TEXTS = {
    "Khoá màn hình máy tính": ("Lock the computer's screen", "锁定电脑屏幕"),
    "Mở khoá màn hình máy tính": ("Unlock the computer's screen", "解锁电脑屏幕"),
    "Máy tính đã lưu": ("Saved computers", "已保存的电脑"),
    "Bàn phím": ("Keyboard", "键盘"),
    "Chuột phải": ("Right click", "右键"),
    "Chuột trái": ("Left click", "左键"),
    "Cuộn": ("Scroll", "滚动"),
    "Kết nối lại": ("Reconnect", "重新连接"),
    "Máy tính sẽ được ngắt kết nối.": ("The computer will be disconnected.", "将断开与电脑的连接。"),
    "Máy tính đã ngắt kết nối.": ("The computer ended the connection.", "电脑已断开连接。"),
    "Phải": ("Right", "右"),
    "Quét mã QR": ("Scan QR Code", "扫描二维码"),
    "Thoát điều khiển máy tính?": ("Stop controlling the computer?", "退出电脑控制？"),
    "Trái": ("Left", "左"),
    "Điều khiển máy tính": ("Remote Computer", "远程控制电脑"),
    "Điện thoại làm màn hình, chuột và bàn phím cho máy tính Windows.": (
        "Your phone as the screen, mouse and keyboard of a Windows computer.", "用手机作为 Windows 电脑的屏幕、鼠标和键盘。"),
    "Đang kết nối tới \\(session.name)…": ("Đang kết nối tới %@…", "Connecting to %@…", "正在连接 %@…"),
    "Extension chưa được phép dùng mạng cục bộ nên không thấy máy tính.": (
        "Extension isn't allowed on the local network, so it can't see computers.", "Extension 未获准使用本地网络，因此看不到电脑。"),
    "Mở Cài đặt": ("Open Settings", "打开设置"),
    "Cùng mạng với máy tính là tự kết nối, không cần quét lại mã QR.": (
        "On the same network as the computer, it connects by itself: no need to scan the QR code again.",
        "与电脑在同一网络时会自动连接，无需再次扫描二维码。"),
    "Tự kết nối máy tính dùng gần nhất": ("Connect to the last computer automatically", "自动连接最近使用的电脑"),
    "Quét mã QR để thêm máy tính": ("Scan a QR code to add a computer", "扫描二维码添加电脑"),
    "Mở Extension Remote trên máy tính Windows rồi quét mã QR trên cửa sổ của nó. Chỉ cần quét một lần.": (
        "Open Extension Remote on the Windows computer and scan the QR code in its window. You only scan it once.",
        "在 Windows 电脑上打开 Extension Remote，然后扫描其窗口中的二维码。只需扫描一次。"),
    "Đổi tên máy tính": ("Rename Computer", "重命名电脑"),
    "Mã QR này không phải của Extension Remote.": ("This QR code isn't from Extension Remote.", "此二维码不是 Extension Remote 的。"),
    "Quên": ("Forget", "忘记"),
    "Quên máy tính": ("Forget Computer", "忘记电脑"),
    "Trực tuyến": ("Online", "在线"),
    "Ngoại tuyến": ("Offline", "离线"),
    "Đang kết nối…": ("Connecting…", "正在连接…"),
    "Đang tìm máy tính…": ("Looking for the computer…", "正在查找电脑…"),
    "Đang điều khiển": ("In control", "正在控制"),
    "Đang kết nối lại…": ("Reconnecting…", "正在重新连接…"),
    "Cần quét lại mã QR": ("Scan the QR code again", "需要重新扫描二维码"),
    "Chưa được phép dùng mạng cục bộ": ("Local network not allowed", "未获准使用本地网络"),
    "Đã ngắt kết nối": ("Disconnected", "已断开连接"),
    "Đổi máy tính": ("Switch Computer", "切换电脑"),
    "Quét lại mã QR": ("Scan the QR Code Again", "重新扫描二维码"),
    "Đang tìm \\(session.name)…": ("Đang tìm %@…", "Looking for %@…", "正在查找 %@…"),
    "Đã ngắt kết nối.": ("Disconnected.", "已断开连接。"),
    "Một kết nối khác vừa điều khiển máy tính này.": (
        "Another connection just took control of this computer.", "另一个连接刚刚接管了这台电脑。"),
    "Máy tính đã quên iPhone này. Quét lại mã QR trên máy tính để ghép đôi.": (
        "The computer forgot this iPhone. Scan the QR code on the computer again to pair.",
        "电脑已忘记这部 iPhone。请重新扫描电脑上的二维码以配对。"),
    "Mã QR đã đổi. Quét mã QR đang hiện trên máy tính.": (
        "The QR code has changed. Scan the one shown on the computer now.", "二维码已更改。请扫描电脑上当前显示的二维码。"),
    "Phiên bản trên máy tính và iPhone không khớp. Hãy cập nhật cả hai ứng dụng.": (
        "The versions on the computer and the iPhone do not match. Update both apps.", "电脑和 iPhone 上的版本不一致。请更新两个应用。"),
    "Extension chưa được phép dùng mạng cục bộ: Cài đặt → Extension → bật Mạng cục bộ.": (
        "Extension isn't allowed on the local network: Settings → Extension → turn on Local Network.",
        "Extension 未获准使用本地网络：设置 → Extension → 打开“本地网络”。"),
    # Điều khiển khi khác mạng
    "Điều khiển khi khác mạng": ("Control from Another Network", "在其他网络下控制"),
    "Khi iPhone dùng 4G/5G hoặc Wi-Fi khác với máy tính.": (
        "When the iPhone is on 4G/5G, or on another Wi-Fi than the computer.", "当 iPhone 使用 4G/5G，或与电脑不在同一 Wi-Fi 时。"),
    "Cài Tailscale trên máy tính và trên iPhone này.": (
        "Install Tailscale on the computer and on this iPhone.", "在电脑和这部 iPhone 上安装 Tailscale。"),
    "Đăng nhập cùng một tài khoản Tailscale trên cả hai.": (
        "Sign in to the same Tailscale account on both.", "两台设备登录同一个 Tailscale 账号。"),
    "Kết nối một lần khi iPhone và máy tính cùng Wi-Fi.": (
        "Connect once while the iPhone and the computer are on the same Wi-Fi.", "在 iPhone 和电脑处于同一 Wi-Fi 时连接一次。"),
    "Từ đó điều khiển được ở bất cứ đâu, cả khi dùng 4G/5G. Máy tính phải đang bật và không ở chế độ ngủ.": (
        "After that it works from anywhere, on 4G/5G too. The computer must be on and not asleep.",
        "之后在任何地方都能控制，使用 4G/5G 也可以。电脑必须开机，且不能处于睡眠状态。"),
    "iPhone này": ("This iPhone", "这部 iPhone"),
    "Đang bật": ("On", "已开启"),
    "Đang tắt": ("Off", "已关闭"),
    "Mở Tailscale trên App Store": ("Open Tailscale in the App Store", "在 App Store 中打开 Tailscale"),
    "Sẵn sàng": ("Ready", "已就绪"),
    "Chưa sẵn sàng": ("Not ready", "未就绪"),
    "Kết nối qua Tailscale": ("Connects through Tailscale", "通过 Tailscale 连接"),
    "Nếu đang khác mạng, hãy bật Tailscale trên iPhone.": (
        "On another network? Turn on Tailscale on the iPhone.", "如果不在同一网络，请在 iPhone 上开启 Tailscale。"),
}
