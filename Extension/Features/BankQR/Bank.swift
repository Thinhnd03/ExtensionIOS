import Foundation

/// A bank an account can be at, with its number on the interbank network (`bin`), which is what the QR code holds. Kept:
/// banks whose accounts receive fast transfers and that two independent lists give the same number for (December 2026);
/// no e-wallets (a wallet's number is not an account number). The website has the same list
/// (src/app/extensions/bank-qr/banks.ts).
nonisolated struct Bank: Identifiable, Hashable, Sendable {
    let bin: String
    let name: String
    /// The short code people know it by ("VCB"), to find it.
    let code: String

    var id: String { bin }

    static func of(_ bin: String) -> Bank? { all.first { $0.bin == bin } }

    /// By name or code, accents, capitals and spaces aside.
    static func matching(_ query: String) -> [Bank] {
        let wanted = query.filter { !$0.isWhitespace }
        return all.filter { bank in
            bank.code.localizedStandardContains(wanted)
                || bank.name.filter { !$0.isWhitespace }.localizedStandardContains(wanted)
        }
    }

    static let all = popular + others

    /// The most used, first in the list.
    static let popular = [
        Bank(bin: "970436", name: "Vietcombank", code: "VCB"),
        Bank(bin: "970415", name: "VietinBank", code: "ICB"),
        Bank(bin: "970418", name: "BIDV", code: "BIDV"),
        Bank(bin: "970405", name: "Agribank", code: "VBA"),
        Bank(bin: "970422", name: "MB Bank", code: "MB"),
        Bank(bin: "970407", name: "Techcombank", code: "TCB"),
        Bank(bin: "970416", name: "ACB", code: "ACB"),
        Bank(bin: "970432", name: "VPBank", code: "VPB"),
        Bank(bin: "970423", name: "TPBank", code: "TPB"),
        Bank(bin: "970403", name: "Sacombank", code: "STB"),
        Bank(bin: "970437", name: "HDBank", code: "HDB"),
        Bank(bin: "970441", name: "VIB", code: "VIB"),
    ]

    /// The others, by name.
    static let others = [
        Bank(bin: "970425", name: "ABBANK", code: "ABB"),
        Bank(bin: "970409", name: "Bac A Bank", code: "BAB"),
        Bank(bin: "970438", name: "BAOVIET Bank", code: "BVB"),
        Bank(bin: "970454", name: "BVBank (Bản Việt)", code: "VCCB"),
        Bank(bin: "546034", name: "CAKE by VPBank", code: "CAKE"),
        Bank(bin: "970444", name: "CBBank (VCBNeo)", code: "CBB"),
        Bank(bin: "422589", name: "CIMB Bank", code: "CIMB"),
        Bank(bin: "970446", name: "Co-opBank", code: "COOPBANK"),
        Bank(bin: "970431", name: "Eximbank", code: "EIB"),
        Bank(bin: "970408", name: "GPBank", code: "GPB"),
        Bank(bin: "970442", name: "Hong Leong Bank", code: "HLBVN"),
        Bank(bin: "458761", name: "HSBC", code: "HSBC"),
        Bank(bin: "970434", name: "Indovina Bank", code: "IVB"),
        Bank(bin: "668888", name: "Kasikornbank (KBank)", code: "KBank"),
        Bank(bin: "970452", name: "KienlongBank", code: "KLB"),
        Bank(bin: "970449", name: "LPBank", code: "LPB"),
        Bank(bin: "970414", name: "MBV (OceanBank)", code: "MBV"),
        Bank(bin: "970426", name: "MSB", code: "MSB"),
        Bank(bin: "970428", name: "Nam A Bank", code: "NAB"),
        Bank(bin: "970419", name: "NCB", code: "NCB"),
        Bank(bin: "970448", name: "OCB", code: "OCB"),
        Bank(bin: "970430", name: "PGBank", code: "PGB"),
        Bank(bin: "970439", name: "Public Bank", code: "PBVN"),
        Bank(bin: "970412", name: "PVcomBank", code: "PVCB"),
        Bank(bin: "970400", name: "SaigonBank", code: "SGICB"),
        Bank(bin: "970429", name: "SCB", code: "SCB"),
        Bank(bin: "970440", name: "SeABank", code: "SEAB"),
        Bank(bin: "970443", name: "SHB", code: "SHB"),
        Bank(bin: "970424", name: "Shinhan Bank", code: "SHBVN"),
        Bank(bin: "970410", name: "Standard Chartered", code: "SCVN"),
        Bank(bin: "963388", name: "Timo", code: "TIMO"),
        Bank(bin: "546035", name: "Ubank by VPBank", code: "Ubank"),
        Bank(bin: "970458", name: "UOB", code: "UOB"),
        Bank(bin: "970427", name: "VietABank", code: "VAB"),
        Bank(bin: "970433", name: "Vietbank", code: "VIETBANK"),
        Bank(bin: "970406", name: "Vikki Bank (DongA)", code: "Vikki"),
        Bank(bin: "970421", name: "VRB", code: "VRB"),
        Bank(bin: "970457", name: "Woori Bank", code: "WVN"),
    ]
}
