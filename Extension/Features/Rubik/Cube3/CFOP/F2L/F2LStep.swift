import Foundation

/// CFOP step 2, F2L: the 41 cases (F2L.json, numbered as on SpeedCubeDB), in the shared trainer.
struct F2LStep: CFOPStep {
    private static let loaded = CFOPData.load("F2L")
    var data: CFOPData { Self.loaded }

    var title: String { String(localized: "41 thế F2L", bundle: .app) }
    var lead: String {
        String(localized: "Ghép một góc trắng với cạnh tầng giữa cùng màu. Đưa cả cặp vào khe giữa hai tâm tương ứng, rồi lặp lại cho ba khe còn lại.", bundle: .app)
    }
    var guide: [String] {
        [
            String(localized: "Làm dấu cộng trắng ở đáy, khớp bốn cạnh với bốn tâm bên. Trong hình, tâm vàng ở trên, xanh lá ở trước, cam bên phải. Khe đích ở trước–phải.", bundle: .app),
            String(localized: "**G** là góc trắng–xanh lá–cam. **C** là cạnh xanh lá–cam. Các ô xám có thể là màu bất kỳ. Đổi sang cặp màu khác bằng cách đưa khe tương ứng về trước–phải và so màu theo hai tâm mới.", bundle: .app),
            String(localized: "**U** là mặt trên, **R** là mặt phải, **F** là mặt trước. Nhìn thẳng vào mặt đang xoay. Chữ đứng một mình là 90° thuận chiều kim đồng hồ, dấu **'** là ngược chiều, số **2** là 180°. Khoảng trống giữa các cụm chỉ để dễ đọc.", bundle: .app),
            String(localized: "Nếu một viên mắc ở khe khác, đưa khe đó về trước–phải, thử **R U R'** để lấy viên ra tầng trên. Sau đó đưa khe đích về trước–phải rồi đối chiếu lại hình. Với viên cạnh ở tầng giữa của khe đó, ba nước này cũng đưa cạnh ra ngoài.", bundle: .app),
        ]
    }
    var groups: [String] {
        [
            String(localized: "Bốn thế cơ bản", bundle: .app),
            String(localized: "Ô trắng hướng sang bên", bundle: .app),
            String(localized: "Ô trắng hướng lên", bundle: .app),
            String(localized: "Góc ở tầng đáy", bundle: .app),
            String(localized: "Cạnh ở trong khe", bundle: .app),
            String(localized: "Cả hai viên ở trong khe", bundle: .app),
        ]
    }
    var done: String { String(localized: "Cặp đã vào khe. Hai màu bên khớp tâm xanh lá và tâm cam.", bundle: .app) }
    var catalogLead: String {
        String(localized: "Đặt khe cần giải ở trước–phải. So vị trí góc, hướng ô trắng và màu ô mặt trên của cạnh. Chọn hình trùng để tập.", bundle: .app)
    }
    var all: String { String(localized: "Tất cả 41 thế", bundle: .app) }
    var footer: String {
        String(localized: "Đánh số theo SpeedCubeDB. Mỗi trường hợp có một cách giải dùng các mặt U, R, F. Nếu bảng khác dùng số khác, đối chiếu vị trí và hướng của hai viên.", bundle: .app)
    }

    /// The letters on the corner's and the edge's stickers: the first letter of "Góc" / "Cạnh" in the language.
    var letters: [String: String] {
        [
            "G": String(String(localized: "Góc", bundle: .app).prefix(1)),
            "C": String(String(localized: "Cạnh", bundle: .app).prefix(1)),
        ]
    }

    func label(_ item: CFOPData.Case) -> String { String(localized: "Thế \(item.number)", bundle: .app) }
    func heading(_ item: CFOPData.Case) -> String { String(localized: "Trường hợp \(item.number)", bundle: .app) }

    func description(_ vi: String) -> String {
        switch vi {
        case "Cạnh nằm trong khe, bị lật (hai màu ngược tâm).":
            String(localized: "Cạnh nằm trong khe, bị lật (hai màu ngược tâm).", bundle: .app)
        case "Cạnh nằm trong khe, khớp cả hai tâm.":
            String(localized: "Cạnh nằm trong khe, khớp cả hai tâm.", bundle: .app)
        case "Cạnh trên–phải, ô cam hướng lên.":
            String(localized: "Cạnh trên–phải, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–phải, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–phải, ô xanh lá hướng lên.", bundle: .app)
        case "Cạnh trên–sau, ô cam hướng lên.":
            String(localized: "Cạnh trên–sau, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–sau, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–sau, ô xanh lá hướng lên.", bundle: .app)
        case "Cạnh trên–trái, ô cam hướng lên.":
            String(localized: "Cạnh trên–trái, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–trái, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–trái, ô xanh lá hướng lên.", bundle: .app)
        case "Cạnh trên–trước, ô cam hướng lên.":
            String(localized: "Cạnh trên–trước, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–trước, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–trước, ô xanh lá hướng lên.", bundle: .app)
        case "Góc dưới–trước–phải, ô trắng hướng ra trước.":
            String(localized: "Góc dưới–trước–phải, ô trắng hướng ra trước.", bundle: .app)
        case "Góc dưới–trước–phải, ô trắng hướng sang phải.":
            String(localized: "Góc dưới–trước–phải, ô trắng hướng sang phải.", bundle: .app)
        case "Góc dưới–trước–phải, ô trắng hướng xuống đáy.":
            String(localized: "Góc dưới–trước–phải, ô trắng hướng xuống đáy.", bundle: .app)
        case "Góc trên–trước–phải, ô trắng hướng lên trên.":
            String(localized: "Góc trên–trước–phải, ô trắng hướng lên trên.", bundle: .app)
        case "Góc trên–trước–phải, ô trắng hướng ra trước.":
            String(localized: "Góc trên–trước–phải, ô trắng hướng ra trước.", bundle: .app)
        case "Góc trên–trước–phải, ô trắng hướng sang phải.":
            String(localized: "Góc trên–trước–phải, ô trắng hướng sang phải.", bundle: .app)
        default:
            vi
        }
    }
}
