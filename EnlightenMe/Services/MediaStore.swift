import Foundation
import UIKit

enum MediaStore {
    private static var directory: URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("CheckIns", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static func savePhoto(_ image: UIImage) -> CheckInMedia? {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return nil }
        let filename = "\(UUID().uuidString).jpg"
        guard write(data, filename: filename) else { return nil }
        return CheckInMedia(kind: .photo, filename: filename)
    }

    static func saveVideo(at url: URL) -> CheckInMedia? {
        let filename = "\(UUID().uuidString).mov"
        let destination = directory.appendingPathComponent(filename)
        do {
            try FileManager.default.copyItem(at: url, to: destination)
            return CheckInMedia(kind: .video, filename: filename)
        } catch {
            return nil
        }
    }

    static func url(for media: CheckInMedia) -> URL? {
        let url = directory.appendingPathComponent(media.filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func delete(_ media: CheckInMedia) {
        let url = directory.appendingPathComponent(media.filename)
        try? FileManager.default.removeItem(at: url)
    }

    private static func write(_ data: Data, filename: String) -> Bool {
        do {
            try data.write(to: directory.appendingPathComponent(filename), options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
