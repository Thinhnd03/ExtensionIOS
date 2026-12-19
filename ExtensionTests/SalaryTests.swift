import Foundation
import Testing
@testable import Extension

/// Quản lý lương: the totals, the comparison between months, and the API's JSON.
struct SalaryTests {
    private let year = SalaryYear(year: 2026, months: [
        SalaryMonth(month: 1, salary: 15_000_000, home: 5_000_000, rent: 3_000_000),
        SalaryMonth(month: 2, salary: 16_500_000, home: nil),
        SalaryMonth(month: 3, salary: 18_000_000, home: 6_000_000),
        SalaryMonth(month: 6, salary: 0, home: 0),
    ])

    @Test func totals() {
        #expect(year.totalSalary == 49_500_000)
        // sent home is counted on its own, never taken from the salaries
        #expect(year.totalHome == 11_000_000)
        #expect(year.totalRent == 3_000_000)
        let empty = SalaryYear(year: 2025, months: [])
        #expect(empty.totalSalary == 0)
        #expect(empty.totalHome == 0)
        #expect(empty.totalRent == 0)
    }

    @Test func monthsWrittenOrNot() {
        #expect(year.month(2)?.salary == 16_500_000)
        #expect(year.month(2)?.home == nil)
        // 0 written is not "not written"
        #expect(year.month(6)?.salary == 0)
        #expect(year.month(4) == nil)
    }

    @Test func growthSkipsMonthsNotWritten() {
        #expect(year.change(at: 1) == nil) // the first month written has nothing before it
        let feb = year.change(at: 2)
        #expect(feb?.from == 1)
        #expect(feb?.difference == 1_500_000)
        #expect(feb?.ratio == 0.1)
        // June is compared with March: April and May were not written
        let june = year.change(at: 6)
        #expect(june?.from == 3)
        #expect(june?.difference == -18_000_000)
        #expect(year.change(at: 4) == nil)
        // a month after one at 0 has no share of nothing
        let after = SalaryYear(year: 2026, months: [
            SalaryMonth(month: 1, salary: 0), SalaryMonth(month: 2, salary: 5_000_000),
        ])
        #expect(after.change(at: 2)?.ratio == nil)
    }

    @Test func largeAmountsStayExact() {
        let big = SalaryYear(year: 2026, months: (1...12).map { SalaryMonth(month: $0, salary: 999_999_999_999) })
        #expect(big.totalSalary == 11_999_999_999_988)
    }

    @Test func decodesTheAPI() throws {
        let json = Data(#"{"year":2026,"months":[{"month":1,"salary":15000000,"home":5000000,"rent":3000000},{"month":2,"salary":0,"home":null,"rent":null}]}"#.utf8)
        let decoded = try JSONDecoder().decode(SalaryYear.self, from: json)
        #expect(decoded.months == [
            SalaryMonth(month: 1, salary: 15_000_000, home: 5_000_000, rent: 3_000_000),
            SalaryMonth(month: 2, salary: 0, home: nil, rent: nil),
        ])
        // a month without money sent home or rent is sent without them (not written)
        let sent = try #require(String(data: JSONEncoder().encode(SalaryMonth(month: 3, salary: 1)), encoding: .utf8))
        #expect(!sent.contains("home"))
        #expect(!sent.contains("rent"))
    }
}
