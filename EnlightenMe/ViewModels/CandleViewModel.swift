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

    enum PermissionAlertReason {
        case permission
        case audioBusy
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
    @Published var showPermissionAlert = false
    @Published private(set) var permissionAlertReason: PermissionAlertReason = .permission
    /// 正在等待权限/启动麦克风。防止连点导致两次 ignite 并发。
    @Published private(set) var isStarting = false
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
    /// 本次燃烧的总时长快照。燃烧中修改设置不影响这一场。
    private var activeDuration: TimeInterval = 0
    /// 当前暂停是否由「手机翻面」触发——只有这种暂停才会在翻回时自动继续。
    private var pausedByMotion = false

    private static let durationDefaultsKey = "burnDurationMinutes"
    private static let paletteDefaultsKey = "candlePaletteID"

    init() {
        let saved = UserDefaults.standard.integer(forKey: Self.durationDefaultsKey)
        burnMinutes = saved > 0 ? saved : 30
        remaining = TimeInterval(burnMinutes) * 60
        activeDuration = TimeInterval(burnMinutes) * 60
        // 未知或损坏的 id 回落到默认配色，避免读到空值。
        palette = CandlePalette.palette(id: UserDefaults.standard.string(forKey: Self.paletteDefaultsKey))
        sessions = store.sessions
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
    }

    var progress: Double {
        let total = phase == .burning ? activeDuration : totalDuration
        guard total > 0 else { return 0 }
        return 1 - remaining / total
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
                if !granted {
                    self.permissionAlertReason = .permission
                    self.showPermissionAlert = true
                    return
                }
                self.audio.resetLevelMapping()
                // 麦克风起不来时不能进入燃烧态：否则既没声音输入也没录音，
                // 结束后 duration 接近 0，连历史记录都不会留下。
                guard self.audio.start() else {
                    self.permissionAlertReason = .audioBusy
                    self.showPermissionAlert = true
                    return
                }
                let startedAt = Date()
                self.recorder.start(format: self.audio.inputFormat, paletteID: self.palette.id,
                                    startedAt: startedAt)
                self.recording = true
                self.burnStartDate = startedAt
                self.activeDuration = self.totalDuration
                self.pauseStartDate = nil
                self.pausedByMotion = false
                self.isPaused = false
                self.remaining = self.activeDuration
                self.phase = .burning
                self.motion.start()
                self.startCountdown()
                self.updateIdleTimer()
            }
        }
    }

    func extinguish() {
        finishBurn()
    }

    func togglePause() {
        // 翻面朝下时由姿态接管：点蜡身/按按钮都不能把燃烧重新拉起来。
        guard !isFaceDown else { return }
        pausedByMotion = false
        isPaused ? resume() : pause()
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

    private func resume() {
        guard phase == .burning, isPaused else { return }
        guard audio.start() else {
            permissionAlertReason = .audioBusy
            showPermissionAlert = true
            return
        }
        let now = Date()
        if let pauseStart = pauseStartDate, let burnStart = burnStartDate {
            burnStartDate = burnStart.addingTimeInterval(now.timeIntervalSince(pauseStart))
        }
        pauseStartDate = nil
        isPaused = false
        recorder.markResume(at: now.timeIntervalSinceReferenceDate)
        startCountdown()
        updateIdleTimer()
    }

    private func reset() {
        phase = .idle
        remaining = totalDuration
        activeDuration = totalDuration
        level = 0
        burnStartDate = nil
        pauseStartDate = nil
        pausedByMotion = false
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
        if phase == .idle {
            remaining = totalDuration
            activeDuration = totalDuration
        }
    }

    /// 修改蜡体配色，写入本地默认值。燃烧中也可切换，只影响外观。
    func updatePalette(_ palette: CandlePalette) {
        guard palette.id != self.palette.id else { return }
        self.palette = palette
        UserDefaults.standard.set(palette.id, forKey: Self.paletteDefaultsKey)
    }

    func deleteSession(id: UUID) {
        if let session = sessions.first(where: { $0.id == id }) {
            if let checkin = session.checkin {
                MediaStore.delete(checkin)
            }
            if let audioFileName = session.audioFileName {
                AudioStore.delete(audioFileName)
            }
        }
        store.delete(id: id)
        sessions = store.sessions
    }

    func attachCheckin(_ media: CheckInMedia) {
        guard var session = checkinSession else { return }
        session.checkin = media
        store.update(session)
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
        remaining = max(0, activeDuration - Date().timeIntervalSince(start))
        if remaining <= 0 { finishBurn() }
    }

    private func finishBurn() {
        countdown?.invalidate()
        countdown = nil
        audio.stop()
        if recording {
            let session = recorder.finish()
            if session.duration > 0.5 {
                store.save(session)
                sessions = store.sessions
                checkinSession = session
                showCheckIn = true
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
            pausedByMotion = true
            pause()
        } else if pausedByMotion {
            pausedByMotion = false
            resume()
        }
    }

    /// 进入后台或收到音频中断时暂停。麦克风已被系统挂起时不能继续宣称正在燃烧。
    private func pauseForInterruption() {
        guard phase == .burning, !isPaused else { return }
        pause()
    }

    /// 进入历史等全屏次级页面时暂停，避免燃烧录音与历史回放争用音频会话。
    func pauseIfBurning() {
        guard phase == .burning, !isPaused else { return }
        pause()
    }

    /// 燃烧期间保持屏幕常亮；暂停或手机翻面朝下时交还给系统自动锁屏。
    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = phase == .burning && !isPaused && !isFaceDown
    }
}
