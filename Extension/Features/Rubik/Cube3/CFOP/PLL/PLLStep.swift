import Foundation

/// CFOP step 4, PLL: the 21 cases that put the top layer's pieces in place (PLL.json; named PLL Aa…), in the shared
/// trainer.
struct PLLStep: CFOPStep {
    private static let loaded = CFOPData.load("PLL")
    var data: CFOPData { Self.loaded }

    var title: String { String(localized: "21 thế PLL", bundle: .app) }
    var lead: String {
        String(localized: "Bước 4 của CFOP. Sau OLL, hoán đổi vị trí các viên tầng trên để hoàn thành khối.", bundle: .app)
    }
    var guide: [String] { CFOPText.movesGuide }
    var groups: [String] {
        [
            String(localized: "Chỉ đổi góc", bundle: .app),
            String(localized: "Đổi góc và cạnh", bundle: .app),
            String(localized: "Chỉ đổi cạnh", bundle: .app),
        ]
    }
    var done: String { String(localized: "Các viên tầng cuối đã đúng vị trí.", bundle: .app) }
    var catalogLead: String {
        description("So các dải màu quanh mặt trên. Dải dưới hình là phía trước (F). Nếu cả tầng trên đã cùng mẫu nhưng lệch tâm, chỉnh U sau khi giải.")
    }
    var all: String { String(localized: "Tất cả 21 thế", bundle: .app) }
    var footer: String { String(localized: "CFOP 3×3 · PLL · Tham khảo danh mục công thức: aqchess.com/rubik/algorithms", bundle: .app) }

    func description(_ vi: String) -> String {
        switch vi {
        case "So các dải màu quanh mặt trên. Dải dưới hình là phía trước (F). Nếu cả tầng trên đã cùng mẫu nhưng lệch tâm, chỉnh U sau khi giải.":
            String(localized: "So các dải màu quanh mặt trên. Dải dưới hình là phía trước (F). Nếu cả tầng trên đã cùng mẫu nhưng lệch tâm, chỉnh U sau khi giải.", bundle: .app)
        default:
            vi
        }
    }
}
