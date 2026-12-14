import SwiftUI
import Combine
import UIKit
import AVFoundation

@MainActor
final class CandleViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case burning
    }

    /// 燃烧时长（分钟），默认 30，持久化在 UserDefaults。
    @Published private(set) var burnMinutes: Int

    /// 蜡体配色，持久化在 UserDefaults。
    @Published private(set) var palette: CandlePalette = .default

    var totalDuration: TimeInterval { TimeInterval(burnMinutes) * 60 }

    @Published var phase: Phase = .idle
    @Published var level: Float = 0
    @Published var remaining: TimeInterval = 30 * 60
    @Published var isPaused = false
    /// 手机当前是否翻面朝下。
    @Published private(set) var isFaceDown = false
    /// 当前暂停是否由「手机翻面」触发——只有这种暂停才会在翻回时自动继续。
    @Published private(set) var isPausedByMotion = false
    @Published var activeAlert: AppAlert?
    /// 正在等待权限/启动麦克风。防止连点导致两次 ignite 并发。
    @Published private(set) var isStarting = false
    /// 给设置页等次级界面观察的轻量状态，避免它们订阅整个 ViewModel（level 会高频刷新）。
    let burnStatus = BurnStatusMonitor()
    @Published var showCheckIn = false
    @Published var checkinSession: CandleSession?
    @Published private(set) var sessions: [CandleSession] = []

    private let audio = AudioEngine()
    private let recorder = SessionRecorder()
    private let store = SessionStore()
    private let motion = MotionObserver()
    private var cancellables = Set<AnyCancellable>()
    private var burnStartDate: Date?
    private var pauseStartDate: Date?
    private var countdown: Timer?
    private var recording = false

    private static let durationDefaultsKey = "burnDurationMinutes"
    private static let paletteDefaultsKey = "candlePaletteID"

    init() {
        let saved = UserDefaults.standard.integer(forKey: Self.durationDefaultsKey)
        burnMinutes = saved > 0 ? saved : 30
        remaining = TimeInterval(burnMinutes) * 60
        // 未知或损坏的 id 回落到默认配色，避免读到空值。
        palette = CandlePalette.palette(id: UserDefaults.standard.string(forKey: Self.paletteDefaultsKey))
        sessions = store.sessions
        if store.loadFailed {
            activeAlert = .saveFailure("历史记录读取失败，可能已损坏。")
        }
        let recorder = self.recorder
        audio.onBuffer = { buffer in
            recorder.write(buffer)
        }
        audio.onEnvelope = { mapped, time in
            recorder.sample(mapped, at: time)
        }
        audio.onLevel = { [weak self] mapped in
            Task { @MainActor in
                self?.level = mapped
            }
        }

        motion.$isFaceDown
            .removeDuplicates()
            .sink { [weak self] faceDown in
                Task { @MainActor in
                    self?.handleFaceDown(faceDown)
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateIdleTimer()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    UIApplication.shared.isIdleTimerDisabled = false
                    self?.pauseForInterruption()
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] notification in
                let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let type = rawType.flatMap { AVAudioSession.InterruptionType(rawValue: $0) }
                guard type == .began else { return }
                Task { @MainActor in
                    self?.pauseForInterruption()
                }
            }
            .store(in: &cancellables)

        Publishers.CombineLatest3($phase, $isPaused, $isFaceDown)
            .sink { [weak self] phase, paused, faceDown in
                Task { @MainActor in
                    self?.burnStatus.update(
                        isBurning: phase == .burning,
                        isRecording: phase == .burning && !paused && !faceDown
                    )
                }
            }
            .store(in: &cancellables)
    }

    var progress: Double {
        1 - remaining / totalDuration
    }

    var remainingText: String {
        let total = Int(remaining.rounded(.up))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    /// 当前是否正在录音。火焰渐弱期间仍算录音，暂停/翻面/切后台后会立刻变成 false。
    var isRecording: Bool {
        phase == .burning && !isPaused && !isFaceDown
    }

    func ignite() {
        guard phase == .idle, !isStarting else { return }
        isStarting = true
        audio.requestPermission { [weak self] granted in
            Task { @MainActor in
                guard let self = self else { return }
                defer { self.isStarting = false }
                guard granted else {
                    self.activeAlert = .microphonePermission
                    return
                }
                self.audio.resetLevelMapping()
                // 音频起不来就停在待点燃界面，不留下「没有声音、没有录音、没有打卡」的假燃烧
                guard self.audio.start() else {
                    self.activeAlert = .audioFailure(self.audio.authorizationMessage ?? "请重试。")
                    return
                }
                let startedAt = Date()
                self.recorder.start(format: self.audio.inputFormat, paletteID: self.palette.id,
                                    startedAt: startedAt)
                self.recording = true
                self.burnStartDate = startedAt
                self.pauseStartDate = nil
                self.isPausedByMotion = false
                self.isPaused = false
                self.remaining = self.totalDuration
                self.phase = .burning
                self.motion.start()
                self.startCountdown()
                if self.isFaceDown {
                    // 点燃时手机已经朝下：立刻按姿态暂停，避免朝下燃烧还允许锁屏
                    self.isPausedByMotion = true
                    self.pause()
                }
                self.updateIdleTimer()
            }
        }
    }

    func extinguish() {
        finishBurn()
    }

    func togglePause() {
        // 朝下时姿态接管，底栏「继续」不能绕过它
        guard !isFaceDown else { return }
        if isPaused { resume() } else { pause() }
    }

    private func pause() {
        guard phase == .burning, !isPaused else { return }
        isPaused = true
        pauseStartDate = Date()
        recorder.markPause(at: Date().timeIntervalSinceReferenceDate)
        audio.stop()
        countdown?.invalidate()
        countdown = nil
        level = 0
        updateIdleTimer()
    }

    @discardableResult
    private func resume() -> Bool {
        guard phase == .burning, isPaused else { return false }
        guard audio.start() else {
            activeAlert = .audioFailure(audio.authorizationMessage ?? "请重试。")
            return false
        }
        if let pauseStart = pauseStartDate, let burnStart = burnStartDate {
            burnStartDate = burnStart.addingTimeInterval(Date().timeIntervalSince(pauseStart))
        }
        pauseStartDate = nil
        isPaused = false
        recorder.markResume(at: Date().timeIntervalSinceReferenceDate)
        startCountdown()
        updateIdleTimer()
        return true
    }

    private func reset() {
        phase = .idle
        remaining = totalDuration
        level = 0
        burnStartDate = nil
        pauseStartDate = nil
        isPausedByMotion = false
        isPaused = false
        recording = false
        motion.stop()
        updateIdleTimer()
    }

    /// 修改燃烧时长（分钟），写入本地默认值。
    func updateBurnMinutes(_ minutes: Int) {
        let clamped = max(1, min(240, minutes))
        guard clamped != burnMinutes else { return }
        burnMinutes = clamped
        UserDefaults.standard.set(clamped, forKey: Self.durationDefaultsKey)
        if phase == .idle { remaining = totalDuration }
    }

    /// 修改蜡体配色，写入本地默认值。燃烧中也可切换，只影响外观。
    func updatePalette(_ palette: CandlePalette) {
        guard palette.id != self.palette.id else { return }
        self.palette = palette
        UserDefaults.standard.set(palette.id, forKey: Self.paletteDefaultsKey)
    }

    func deleteSession(id: UUID) {
        guard let session = sessions.first(where: { $0.id == id }) else { return }
        // 先让 JSON 落盘，成功后才删媒体，避免留下「记录还在、媒体已删」
        guard store.delete(id: id) else {
            activeAlert = .saveFailure("历史记录没能写入本机，这条记录暂时删不掉。")
            return
        }
        sessions = store.sessions
        if let checkin = session.checkin {
            MediaStore.delete(checkin)
        }
        if let audioFileName = session.audioFileName {
            AudioStore.delete(audioFileName)
        }
    }

    func attachCheckin(_ media: CheckInMedia) {
        guard var session = checkinSession else { return }
        session.checkin = media
        guard store.update(session) else {
            MediaStore.delete(media)
            checkinSession = nil
            showCheckIn = false
            activeAlert = .saveFailure("打卡留念没能保存，请重新拍一次。")
            return
        }
        sessions = store.sessions
        checkinSession = nil
        showCheckIn = false
    }

    func skipCheckin() {
        checkinSession = nil
        showCheckIn = false
    }

    private func startCountdown() {
        countdown?.invalidate()
        countdown = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }

    private func tick() {
        guard let start = burnStartDate else { return }
        remaining = max(0, totalDuration - Date().timeIntervalSince(start))
        if remaining <= 0 { finishBurn() }
    }

    private func finishBurn() {
        countdown?.invalidate()
        countdown = nil
        audio.stop()
        if recording {
            let session = recorder.finish()
            if session.duration > 0.5 {
                if store.save(session) {
                    sessions = store.sessions
                    checkinSession = session
                    showCheckIn = true
                } else {
                    if let name = session.audioFileName {
                        AudioStore.delete(name)
                    }
                    activeAlert = .saveFailure("这次燃烧没能存进历史记录。")
                }
            }
        }
        // 燃尽或熄灭后直接回到待点燃界面，没有「已燃尽」的中间状态。
        reset()
    }

    /// 手机翻面朝下：自动暂停燃烧并把屏幕交还给系统自动锁屏；翻回后自动继续。
    private func handleFaceDown(_ faceDown: Bool) {
        isFaceDown = faceDown
        updateIdleTimer()
        guard phase == .burning else { return }
        if faceDown {
            guard !isPaused else { return }
            isPausedByMotion = true
            pause()
        } else if isPausedByMotion {
            // 恢复失败时保留姿态标记，下次翻面还能再试
            if resume() { isPausedByMotion = false }
        }
    }

    /// 进入后台或收到音频中断时暂停。麦克风已被系统挂起时不能继续宣称正在燃烧。
    private func pauseForInterruption() {
        guard phase == .burning, !isPaused else { return }
        isPausedByMotion = false
        pause()
    }

    /// 进入历史等全屏次级页面时暂停，避免燃烧录音与历史回放争用音频会话。
    func pauseIfBurning() {
        guard phase == .burning, !isPaused else { return }
        isPausedByMotion = false
        pause()
    }

    /// 燃烧期间保持屏幕常亮；暂停或手机翻面朝下时交还给系统自动锁屏。
    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = phase == .burning && !isPaused && !isFaceDown
    }
}

/// 主界面唯一的一套弹窗，避免同一视图挂多个 alert 互相顶掉。
enum AppAlert: Identifiable {
    case microphonePermission
    case audioFailure(String)
    case saveFailure(String)

    var id: String {
        switch self {
        case .microphonePermission: return "microphonePermission"
        case .audioFailure(let message): return "audio:" + message
        case .saveFailure(let message): return "save:" + message
        }
    }
}

/// 只暴露「是否燃烧/是否录音」两个低频状态，供设置页等次级界面观察。
final class BurnStatusMonitor: ObservableObject {
    @Published private(set) var isBurning = false
    @Published private(set) var isRecording = false

    func update(isBurning: Bool, isRecording: Bool) {
        if self.isBurning != isBurning { self.isBurning = isBurning }
        if self.isRecording != isRecording { self.isRecording = isRecording }
    }
}
