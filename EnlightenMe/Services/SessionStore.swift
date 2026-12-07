import Foundation

final class SessionStore {
    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("candle_sessions.json")
    }()

    private(set) var sessions: [CandleSession] = []
    /// 磁盘上有会话文件但读不出来——历史记录已损坏。
    private(set) var loadFailed = false

    init() {
        load()
    }

    func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([CandleSession].self, from: data) else {
            loadFailed = true
            return
        }
        sessions = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    /// 三个写入方法都返回是否真的落盘；失败时内存状态回滚，保持与磁盘一致。
    @discardableResult
    func save(_ session: CandleSession) -> Bool {
        let previous = sessions
        sessions.insert(session, at: 0)
        guard persist() else {
            sessions = previous
            return false
        }
        return true
    }

    @discardableResult
    func update(_ session: CandleSession) -> Bool {
        guard let index = sessions.firstIndex(where: { $0.id == session.id }) else { return false }
        let previous = sessions
        sessions[index] = session
        guard persist() else {
            sessions = previous
            return false
        }
        return true
    }

    @discardableResult
    func delete(id: UUID) -> Bool {
        let previous = sessions
        sessions.removeAll { $0.id == id }
        guard persist() else {
            sessions = previous
            return false
        }
        return true
    }

    private func persist() -> Bool {
        guard let data = try? JSONEncoder().encode(sessions) else { return false }
        do {
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
