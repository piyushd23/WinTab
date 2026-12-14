import Foundation

/// What the keyboard layer asks of the switching engine. `token` ties a command to the
/// session it was typed in, so late commands can never act on a newer session.
struct KeyboardCommand: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case open(backward: Bool)
        case next
        case previous
        case move(MoveDirection)
        case quitApp
        case closeWindow
        case confirm
        case releaseModifiers
        case cancel
    }

    let token: UInt64
    let action: Action
}

enum MoveDirection: Equatable, Sendable {
    case left, right, up, down
}
