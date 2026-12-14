import Foundation

final class SessionStore {
    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("candle_sessions.json")
    }()
    /// 解析失败的索引原文件改名保留在这里，避免被下一次保存覆盖。
    private let corruptFileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("candle_sessions.corrupt.json")
    }()

    private(set) var sessions: [CandleSession] = []
    /// 磁盘上有会话文件但读不出来——历史记录已损坏。
    private(set) var loadFailed = false

    init() {
        load()
    }

    func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            loadFailed = true
            print("[SessionStore] 读取历史索引失败：\(error.localizedDescription)")
            return
        }
        do {
            let decoded = try JSONDecoder().decode([CandleSession].self, from: data)
            sessions = decoded.sorted { $0.createdAt > $1.createdAt }
        } catch {
            loadFailed = true
            print("[SessionStore] 历史索引解析失败：\(error.localizedDescription)")
            quarantineCorruptIndex()
        }
    }

    /// 索引损坏时不要静默丢掉证据：改名为 corrupt 副本，下一次保存会写新的索引文件。
    private func quarantineCorruptIndex() {
        do {
            if FileManager.default.fileExists(atPath: corruptFileURL.path) {
                try FileManager.default.removeItem(at: corruptFileURL)
            }
            try FileManager.default.moveItem(at: fileURL, to: corruptFileURL)
        } catch {
            print("[SessionStore] 保留损坏的会话索引失败：\(error.localizedDescription)")
        }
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
