import Foundation

final class SessionStore {
    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("candle_sessions.json")
    }()

    private(set) var sessions: [CandleSession] = []

    init() {
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([CandleSession].self, from: data) else { return }
        sessions = decoded.sorted { $0.createdAt > $1.createdAt }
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
