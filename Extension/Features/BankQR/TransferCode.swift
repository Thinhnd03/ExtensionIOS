import Foundation

/// The account that receives, kept on this phone only (UserDefaults).
nonisolated struct ReceivingAccount: Codable, Equatable, Sendable {
    static let key = "bankqr.account"

    /// The bank's number on the interbank network (`Bank.bin`).
    var bin: String
    var number: String
    /// Shown under the code only; the code does not hold it (the banking app looks the owner up itself).
    var holder: String

    var bank: Bank? { Bank.of(bin) }

    /// The number as typed (spaces, dots and dashes between its parts), as the code holds it.
    static func number(from typed: String) -> String {
        typed.filter { !$0.isWhitespace && $0 != "." && $0 != "-" }
    }

    static func isNumber(_ number: String) -> Bool {
        (6...19).contains(number.count) && number.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

extension ReceivingAccount {
    /// From UserDefaults; nil when none is kept, or not one that makes a code.
    nonisolated init?(stored: String) {
        guard let kept = try? JSONDecoder().decode(ReceivingAccount.self, from: Data(stored.utf8)),
              kept.bank != nil, Self.isNumber(kept.number)
        else { return nil }
        self = kept
    }

    nonisolated var stored: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}

/// What a code fills in besides the account. No amount: the one who pays types it; no note: the banking app puts its
/// own.
nonisolated struct TransferDetails: Equatable, Sendable {
    var amount: Int?
    var note = ""
}

/// What a bank transfer's QR code holds, as Vietnamese banking apps read it (NAPAS' transfer code, on EMVCo's QR
/// format): fields of a 2-digit id, a 2-digit length and a value, one after the other, the last one a checksum. Made
/// here, on the phone: nothing is asked of a service, and the account number goes nowhere. The website makes the same
/// code (src/app/extensions/bank-qr/transfer-qr.ts).
nonisolated enum TransferCode {
    /// The longest note the format allows.
    static let noteMax = 25
    /// One fast transfer stays under this (VND).
    static let limit = 500_000_000

    static func text(_ account: ReceivingAccount, _ details: TransferDetails) -> String {
        let receiver = field("00", account.bin) + field("01", account.number)
        var text = field("00", "01")
        // the same code every time (11), or made for one transfer (12)
        text += field("01", details.amount == nil ? "11" : "12")
        text += field("38", field("00", "A000000727") + field("01", receiver) + field("02", "QRIBFTTA"))
        text += field("53", "704")
        if let amount = details.amount { text += field("54", String(amount)) }
        text += field("58", "VN")
        if !details.note.isEmpty { text += field("62", field("08", details.note)) }
        text += "6304"
        return text + checksum(text)
    }

    /// A note as banks take it: no accents, only letters, digits, spaces, "." and "-", at most `noteMax` characters.
    static func note(_ typed: String) -> String {
        let plain = typed
            .replacingOccurrences(of: "\u{0111}", with: "d") // the letter "d" with a stroke: not an accent apart
            .replacingOccurrences(of: "\u{0110}", with: "D")
            .decomposedStringWithCanonicalMapping
        var words: [String] = [""]
        for scalar in plain.unicodeScalars {
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", ".", "-":
                words[words.count - 1].unicodeScalars.append(scalar)
            case "\u{0300}"..."\u{036F}":
                continue // an accent, apart from its letter now
            default:
                words.append("")
            }
        }
        let clean = words.filter { !$0.isEmpty }.joined(separator: " ")
        return String(clean.prefix(noteMax)).trimmingCharacters(in: .whitespaces)
    }

    /// CRC-16/CCITT-FALSE, in 4 hexadecimal digits.
    static func checksum(_ text: String) -> String {
        var crc: UInt16 = 0xFFFF
        for byte in text.utf8 {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                let carries = crc & 0x8000 != 0
                crc <<= 1
                if carries { crc ^= 0x1021 }
            }
        }
        let hex = String(crc, radix: 16, uppercase: true)
        return String(repeating: "0", count: 4 - hex.count) + hex
    }

    private static func field(_ id: String, _ value: String) -> String {
        id + (value.count < 10 ? "0" : "") + String(value.count) + value
    }
}
