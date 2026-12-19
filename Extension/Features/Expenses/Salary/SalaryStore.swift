import Foundation
import Observation

// the bodies of the calls (nil fields are left out: `home` / `rent` not written)
private nonisolated struct NewYearBody: Encodable, Sendable { var year: Int }

private nonisolated struct MonthBody: Encodable, Sendable { var salary: Int64; var home: Int64?; var rent: Int64? }

private nonisolated struct YearsAnswer: Decodable, Sendable { var years: [SalaryYear] }

private nonisolated struct YearAnswer: Decodable, Sendable { var year: SalaryYear }

/// Quản lý lương for the whole app: the account's salary years, newest first. Saved on the server with the rest of Chi
/// tiêu cá nhân (the same account and API), kept in the cache so the screens show them at once (and offline).
@Observable
final class SalaryStore {
    let api: APIClient

    /// Newest first.
    private(set) var years: [SalaryYear] = []
    /// The server has given the years since sign-in: until then an empty list means "not known yet".
    private(set) var loaded = false
    /// The amounts are shown (after Face ID / the passcode), on every salary screen at once; hidden again when the
    /// app goes to the background or Mở rộng is left.
    private(set) var amountsShown = false

    private static let cacheKey = "expenses.salary"

    init(api: APIClient) {
        self.api = api
        years = Cache.read([SalaryYear].self, Self.cacheKey) ?? []
    }

    func year(_ number: Int) -> SalaryYear? { years.first { $0.year == number } }

    func load() async throws {
        let a: YearsAnswer = try await api.send("GET", "expenses/salary")
        set(a.years)
        loaded = true
    }

    @discardableResult
    func addYear(_ number: Int) async throws -> SalaryYear {
        let a: YearAnswer = try await api.send("POST", "expenses/salary", json: NewYearBody(year: number))
        put(a.year)
        return a.year
    }

    /// The year and every month written in it.
    func deleteYear(_ number: Int) async throws {
        let _: Empty = try await api.send("DELETE", "expenses/salary/\(number)")
        set(years.filter { $0.year != number })
    }

    /// A month written (or written again); `home` / `rent` nil: not written.
    func saveMonth(_ month: Int, of year: Int, salary: Int64, home: Int64?, rent: Int64?) async throws {
        let a: YearAnswer = try await api.send(
            "PUT", "expenses/salary/\(year)/months/\(month)", json: MonthBody(salary: salary, home: home, rent: rent))
        put(a.year)
    }

    /// The month back to "not written".
    func clearMonth(_ month: Int, of year: Int) async throws {
        let a: YearAnswer = try await api.send("DELETE", "expenses/salary/\(year)/months/\(month)")
        put(a.year)
    }

    // ---- the amounts shown or hidden ----

    /// Shows the amounts once Face ID / the passcode said yes (hidden: asks; shown: hides).
    func toggleAmounts() async {
        if amountsShown {
            amountsShown = false
        } else if await DeviceLock.unlock(reason: String(localized: "Hiện số tiền lương", bundle: .app)) {
            amountsShown = true
        }
    }

    func hideAmounts() {
        amountsShown = false
    }

    /// Signed out: nothing of the account stays (the cache is cleared by the sign-out itself).
    func reset() {
        years = []
        loaded = false
        amountsShown = false
    }

    // ---- state ----

    private func put(_ year: SalaryYear) {
        var list = years.filter { $0.year != year.year }
        list.append(year)
        set(list)
    }

    private func set(_ list: [SalaryYear]) {
        years = list.sorted { $0.year > $1.year }
        Cache.write(years, Self.cacheKey)
    }
}
