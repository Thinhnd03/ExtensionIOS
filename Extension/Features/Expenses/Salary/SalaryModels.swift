import Foundation

// Quản lý lương: what the API gives (D:\Tool\ExtensionApi\src\expenses\salary.ts). Amounts are VND, whole (Int64).
// Salaries are counted on their own: never a spending cycle's money.

/// One month written: the salary received and, when written, the money sent home and the rent (nil: not written,
/// unlike 0).
nonisolated struct SalaryMonth: Codable, Sendable, Hashable {
    var month: Int
    var salary: Int64
    var home: Int64?
    var rent: Int64?
}

/// One year of salaries: only the months written are in `months` (a month left out is "not written").
nonisolated struct SalaryYear: Codable, Sendable, Identifiable, Hashable {
    var year: Int
    var months: [SalaryMonth]

    var id: Int { year }

    /// The month written, or nil when it is not.
    func month(_ number: Int) -> SalaryMonth? { months.first { $0.month == number } }

    /// Every salary written this year.
    var totalSalary: Int64 { months.reduce(0) { $0 + $1.salary } }

    /// Every amount sent home this year (on its own: never taken from the salaries).
    var totalHome: Int64 { months.reduce(0) { $0 + ($1.home ?? 0) } }

    /// Every rent paid this year (on its own too).
    var totalRent: Int64 { months.reduce(0) { $0 + ($1.rent ?? 0) } }

    /// How this month's salary compares with the last month written before it (months not written are skipped):
    /// nil for the first month written, or a month not written.
    func change(at number: Int) -> SalaryChange? {
        guard let now = month(number),
              let before = months.filter({ $0.month < number }).max(by: { $0.month < $1.month })
        else { return nil }
        return SalaryChange(from: before.month, before: before.salary, now: now.salary)
    }
}

/// A month's salary against the last month written before it.
nonisolated struct SalaryChange: Sendable, Hashable {
    /// The month compared with.
    var from: Int
    var before: Int64
    var now: Int64

    var difference: Int64 { now - before }

    /// The change as a share of the month before (nil when that month was 0: no share of nothing).
    var ratio: Double? { before > 0 ? Double(difference) / Double(before) : nil }
}
