import Foundation

final class SessionStore {
    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("candle_sessions.json")
    }()
    /// 解析失败的索引原文件会改名保留在这里，避免被下一次保存覆盖。
    private let corruptFileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("candle_sessions.corrupt.json")
    }()

    private(set) var sessions: [CandleSession] = []
    /// 上次 load() 是否因读取/解析失败而没有拿到完整历史。
    private(set) var loadFailed = false

    init() {
        load()
    }

    func load() {
        loadFailed = false
        sessions = []
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode([CandleSession].self, from: data)
            sessions = decoded.sorted { $0.createdAt > $1.createdAt }
        } catch {
            loadFailed = true
            print("[SessionStore] 历史索引读取或解析失败：\(error.localizedDescription)")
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

    func save(_ session: CandleSession) {
        sessions.insert(session, at: 0)
        persist()
    }

    func update(_ session: CandleSession) {
        guard let index = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[index] = session
        persist()
    }

    func delete(id: UUID) {
        sessions.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
