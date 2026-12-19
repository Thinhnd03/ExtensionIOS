"""English and Chinese for the texts of Quản lý lương (Extension/Features/Expenses/Salary), merged into TEXTS by
strings.py. Same shape as TEXTS: code text -> (en, zh), or code text -> (catalog key, en, zh) when it has \\(...)."""

SALARY_TEXTS = {
    "Mở rộng": ("More", "更多"),
    "Quản lý mở rộng": ("More Tools", "更多工具"),
    "Hiện số tiền lương": ("Show salary amounts", "显示工资金额"),
    "Quản lý lương": ("Salary", "工资管理"),
    "Lương, tiền gửi về nhà và tiền thuê nhà theo từng tháng, từng năm.": (
        "Salary, money sent home and rent, month by month, year by year.", "按月、按年记录工资、寄回家的钱和房租。"),
    "Chưa có năm nào": ("No Years Yet", "还没有年份"),
    "Thêm một năm rồi nhập lương từng tháng để theo dõi thu nhập và tiền gửi về nhà.": (
        "Add a year, then enter each month's salary to follow your income and the money sent home.",
        "添加一个年份，然后输入每月工资，跟踪收入和寄回家的钱。"),
    "Thêm năm": ("Add Year", "添加年份"),
    "Năm": ("Year", "年份"),
    "Đã có năm \\(String(year)).": ("Đã có năm %@.", "%@ is already there.", "已有 %@ 年。"),
    "Xoá năm \\(String(deleting?.year ?? 0))?": ("Xoá năm %@?", "Delete %@?", "删除 %@ 年？"),
    "Xoá năm": ("Delete Year", "删除年份"),
    "Mọi tháng đã nhập trong năm này sẽ bị xoá và không khôi phục được.": (
        "Every month entered in this year will be deleted and can't be recovered.", "该年已输入的所有月份都将被删除，且无法恢复。"),
    "Gửi về nhà": ("Sent Home", "寄回家"),
    "Gửi về nhà: \\(Money.shown(year.totalHome, hidden: hidden, locale))": (
        "Gửi về nhà: %@", "Sent home: %@", "寄回家：%@"),
    "Gửi về nhà: \\(Money.shown(home, hidden: hidden, locale))": ("Gửi về nhà: %@", "Sent home: %@", "寄回家：%@"),
    "Tiền thuê nhà": ("Rent", "房租"),
    "Tiền thuê nhà: \\(Money.shown(year.totalRent, hidden: hidden, locale))": ("Tiền thuê nhà: %@", "Rent: %@", "房租：%@"),
    "Tiền thuê nhà: \\(Money.shown(rent, hidden: hidden, locale))": ("Tiền thuê nhà: %@", "Rent: %@", "房租：%@"),
    "Hiện số tiền": ("Show Amounts", "显示金额"),
    "Ẩn số tiền": ("Hide Amounts", "隐藏金额"),
    "Tổng lương đã nhận": ("Salary Received", "已收到的工资"),
    "Tăng trưởng": ("Growth", "增长"),
    "Các tháng": ("Months", "各月"),
    "Năm này đã bị xoá": ("This Year Was Deleted", "该年份已被删除"),
    "Chưa nhập": ("Not entered", "未输入"),
    "Nhập lương tháng này": ("Enter this month's salary", "输入本月工资"),
    "Sửa lương tháng này": ("Edit this month's salary", "修改本月工资"),
    "Chưa có tháng nào được nhập.": ("No month entered yet.", "还没有输入任何月份。"),
    "Tháng": ("Month", "月份"),
    "Loại": ("Kind", "类型"),
    "Lương đã nhận": ("Salary", "工资"),
    "\\(Money.monthName(month, locale)) so với \\(Money.monthName(change.from, locale)): \\(amount)": (
        "%@ so với %@: %@", "%1$@ vs %2$@: %3$@", "%1$@ 与 %2$@ 相比：%3$@"),
    "không đổi": ("no change", "不变"),
    "tăng": ("up", "增加"),
    "giảm": ("down", "减少"),
    "\\(Money.monthName(month, locale)) năm \\(String(year))": ("%@ năm %@", "%1$@ %2$@", "%2$@ 年 %1$@"),
    "Tiền lương đã nhận": ("Salary Received", "已收到的工资"),
    "Tiền gửi về nhà": ("Money Sent Home", "寄回家的钱"),
    "Không bắt buộc. Được thống kê riêng, không trừ vào tiền lương.": (
        "Optional. Counted on its own, not taken from the salary.", "可不填。单独统计，不从工资中扣除。"),
    "Xoá dữ liệu tháng này": ("Delete This Month's Data", "删除本月数据"),
    "Xoá dữ liệu \\(Money.monthName(month, locale))?": ("Xoá dữ liệu %@?", "Delete %@'s data?", "删除 %@ 的数据？"),
    "Tháng này sẽ trở về “Chưa nhập”.": ("This month goes back to “Not entered”.", "本月将恢复为“未输入”。"),
}
