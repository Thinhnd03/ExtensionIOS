import Foundation
import Testing
@testable import Extension

/// Mã QR chuyển khoản: the code must be the one banking apps read. The first example is NAPAS' own; the website's
/// (src/app/extensions/bank-qr/transfer-qr.ts) gives the same texts for the same transfers.
struct BankQRTests {
    private let account = ReceivingAccount(bin: "970403", number: "0011012345678", holder: "NGUYEN VAN A")

    @Test func accountOnly() {
        #expect(TransferCode.text(account, TransferDetails())
            == "00020101021138570010A00000072701270006970403011300110123456780208QRIBFTTA53037045802VN63049E6F")
    }

    @Test func amountAndNote() {
        let mb = ReceivingAccount(bin: "970422", number: "0011012345678", holder: "")
        #expect(TransferCode.text(mb, TransferDetails(amount: 180_000, note: "Tien an trua thu Hai than"))
            == "00020101021238570010A00000072701270006970422011300110123456780208QRIBFTTA530370454061800005802VN"
            + "62290825Tien an trua thu Hai than63043A94")
        #expect(TransferCode.text(mb, TransferDetails(note: "Tien an trua thu Hai than")).hasSuffix("6304C701"))
        #expect(TransferCode.text(mb, TransferDetails(amount: 250_000)).hasSuffix("54062500005802VN6304C575"))
    }

    @Test func checksum() {
        #expect(TransferCode.checksum("123456789") == "29B1")
    }

    @Test func notesAsBanksTakeThem() {
        #expect(TransferCode.note("Tiền ăn trưa — thứ Hai, tháng 12!") == "Tien an trua thu Hai than")
        #expect(TransferCode.note("Đặng Văn Đức trả nợ") == "Dang Van Duc tra no")
        #expect(TransferCode.note("  a.b-c/d ") == "a.b-c d")
        #expect(TransferCode.note("你好 abc") == "abc")
        #expect(TransferCode.note("你好").isEmpty)
    }

    @Test func accountNumbers() {
        #expect(ReceivingAccount.number(from: "0011 0123-45.678") == "0011012345678")
        #expect(ReceivingAccount.isNumber("123456"))
        #expect(ReceivingAccount.isNumber("VQRQ0001ABCD"))
        #expect(!ReceivingAccount.isNumber("12345"))
        #expect(!ReceivingAccount.isNumber("12345678901234567890"))
        #expect(!ReceivingAccount.isNumber("12345đ"))
    }

    @Test func accountKept() {
        #expect(ReceivingAccount(stored: account.stored) == account)
        #expect(ReceivingAccount(stored: "") == nil)
        #expect(ReceivingAccount(stored: "{\"bin\":\"000000\",\"number\":\"0011012345678\",\"holder\":\"\"}") == nil)
    }

    @Test func banks() {
        #expect(Set(Bank.all.map(\.bin)).count == Bank.all.count)
        #expect(Bank.all.allSatisfy { $0.bin.count == 6 })
        #expect(Bank.matching("vcb").first?.name == "Vietcombank")
        #expect(Bank.matching("Vietin").first?.bin == "970415")
        #expect(Bank.matching("không có").isEmpty)
        #expect(Bank.matching("mb bank").first?.bin == "970422")
        #expect(Bank.matching("ban viet").first?.bin == "970454")
    }

    @MainActor @Test func picture() throws {
        let details = TransferDetails(amount: 180_000, note: "Tien an trua")
        let code = try #require(BankQRPicture.code(account, details))
        let file = try #require(BankQRPicture.file(code, account, details, Locale(identifier: "vi")))
        #expect(file.lastPathComponent == "qr-0011012345678-180000.png")
        let png = try Data(contentsOf: file)
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }
}
