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
