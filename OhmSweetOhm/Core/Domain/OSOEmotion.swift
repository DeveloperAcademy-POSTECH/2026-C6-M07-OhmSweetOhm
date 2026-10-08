import Foundation

enum OSOEmotion: UInt8, CaseIterable, Sendable {
    case idle = 0
    case greeting = 1
    case happy = 2
    case surprised = 3
    case questioned = 4
    case disappointed = 5
    case angry = 6
}
