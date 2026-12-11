import Foundation

/// CFOP step 3, OLL: the 57 cases that make the whole top face yellow (OLL.json; named OLL 01…), in the shared trainer.
struct OLLStep: CFOPStep {
    private static let loaded = CFOPData.load("OLL")
    var data: CFOPData { Self.loaded }

    var title: String { String(localized: "57 thế OLL", bundle: .app) }
    var lead: String { String(localized: "Bước 3 của CFOP. Sau F2L, xoay để cả mặt trên có màu vàng.", bundle: .app) }
    var guide: [String] { CFOPText.movesGuide }
    var groups: [String] {
        [
            String(localized: "Theo số cạnh vàng hướng lên · 0", bundle: .app),
            String(localized: "Theo số cạnh vàng hướng lên · 2", bundle: .app),
            String(localized: "Theo số cạnh vàng hướng lên · 4", bundle: .app),
        ]
    }
    var done: String { String(localized: "Toàn bộ mặt trên đã vàng. Tiếp theo là PLL.", bundle: .app) }
    var catalogLead: String { description("Đối chiếu các ô vàng trên mặt U và bốn dải bên. Dải dưới hình là phía trước (F).") }
    var all: String { String(localized: "Tất cả 57 thế", bundle: .app) }
    var footer: String { String(localized: "CFOP 3×3 · OLL · Tham khảo danh mục công thức: aqchess.com/rubik/algorithms", bundle: .app) }

    func description(_ vi: String) -> String {
        switch vi {
        case "Đối chiếu các ô vàng trên mặt U và bốn dải bên. Dải dưới hình là phía trước (F).":
            String(localized: "Đối chiếu các ô vàng trên mặt U và bốn dải bên. Dải dưới hình là phía trước (F).", bundle: .app)
        default:
            vi
        }
    }
}
