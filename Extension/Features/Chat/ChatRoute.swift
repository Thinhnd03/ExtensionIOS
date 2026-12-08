import SwiftUI

/// Screens pushed in Chat's inbox (and Cài đặt's Chat rows).
enum ChatRoute: Hashable {
    case conversation(String)
    /// The hidden conversations (after Face ID / the passcode).
    case hidden
    case connections
    case tags
    case plan
}

/// The screens pushed from Chat (and from Settings).
extension View {
    func chatDestinations() -> some View {
        navigationDestination(for: ChatRoute.self) { route in
            switch route {
            case .conversation(let id): ThreadScreen(conversationId: id)
            case .connections: ConnectionsScreen()
            case .tags: TagsScreen()
            case .plan: PlanScreen()
            case .hidden: HiddenChatsScreen()
            }
        }
    }
}
