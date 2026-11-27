import Foundation

struct CheckInMedia: Codable, Equatable {
    enum Kind: String, Codable {
        case photo
        case video
    }

    let kind: Kind
    let filename: String
}
