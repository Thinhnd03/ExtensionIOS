import Foundation

/// CFOP step 1, Cross: six examples of bringing the white edges to the bottom (Cross.json), in the shared trainer.
struct CrossStep: CFOPStep {
    private static let loaded = CFOPData.load("Cross")
    var data: CFOPData { Self.loaded }

    var title: String { String(localized: "Cross · Dấu cộng trắng", bundle: .app) }
    var lead: String {
        String(localized: "Bước 1 của CFOP. Sáu ví dụ giúp tập đưa cạnh trắng về đáy. Khi giải thực tế, hãy chọn thứ tự các cạnh theo trạng thái khối.", bundle: .app)
    }
    var guide: [String] { CFOPText.movesGuide }
    var groups: [String] {
        [String(localized: "Một cạnh", bundle: .app), String(localized: "Phối hợp nhiều nước", bundle: .app)]
    }
    var done: String { String(localized: "Bốn cạnh trắng ở đáy và cả bốn màu bên khớp tâm.", bundle: .app) }
    var catalogLead: String { description(Self.keepWhiteDown) }
    var all: String { String(localized: "Tất cả 6 thế", bundle: .app) }
    var footer: String { String(localized: "CFOP 3×3 · Cross · Các ví dụ luyện dấu cộng", bundle: .app) }

    private static let keepWhiteDown = "Giữ tâm trắng ở đáy. Chọn “Xem cả 6 mặt” để theo dõi cạnh trắng và màu tâm bên."

    func label(_ item: CFOPData.Case) -> String {
        switch item.name {
        case "Cạnh ở mặt trước": String(localized: "Cạnh ở mặt trước", bundle: .app)
        case "Ô trắng hướng lên": String(localized: "Ô trắng hướng lên", bundle: .app)
        case "Xoay tầng trên để khớp tâm": String(localized: "Xoay tầng trên để khớp tâm", bundle: .app)
        case "Đưa hai cạnh về đáy": String(localized: "Đưa hai cạnh về đáy", bundle: .app)
        case "Đưa cạnh tầng giữa vào khe": String(localized: "Đưa cạnh tầng giữa vào khe", bundle: .app)
        case "Hoàn thành bốn cạnh": String(localized: "Hoàn thành bốn cạnh", bundle: .app)
        default: item.name
        }
    }

    func description(_ vi: String) -> String {
        switch vi {
        case "Giữ tâm trắng ở đáy. Chọn “Xem cả 6 mặt” để theo dõi cạnh trắng và màu tâm bên.":
            String(localized: "Giữ tâm trắng ở đáy. Chọn “Xem cả 6 mặt” để theo dõi cạnh trắng và màu tâm bên.", bundle: .app)
        default:
            vi
        }
    }
}
