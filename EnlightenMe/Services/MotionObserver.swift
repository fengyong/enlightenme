import CoreMotion

/// 监测手机是否翻面朝下（屏幕朝向桌面）。
///
/// 取 CoreMotion 重力向量在设备坐标系 z 轴上的分量：屏幕朝上平放约 -1，屏幕朝下约 +1。
/// 进入与退出阈值不对称（> 0.85 / < 0.6），避免斜放或手抖时状态来回跳。
/// 设备不支持运动数据（模拟器）时始终返回 false，行为等同「一直屏幕朝上」。
@MainActor
final class MotionObserver: ObservableObject {
    @Published private(set) var isFaceDown = false

    private let manager = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.enlightenme.motion"
        queue.qualityOfService = .utility
        return queue
    }()

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 0.1
        // @Sendable：否则闭包会继承 start() 的 MainActor 隔离，而 CoreMotion 在自己的队列上调用它，
        // 运行时隔离断言会直接 SIGTRAP。
        manager.startDeviceMotionUpdates(to: queue) { @Sendable [weak self] motion, _ in
            guard let motion else { return }
            let z = motion.gravity.z
            Task { @MainActor in
                self?.update(gravityZ: z)
            }
        }
    }

    func stop() {
        guard manager.isDeviceMotionActive else { return }
        manager.stopDeviceMotionUpdates()
        isFaceDown = false
    }

    private func update(gravityZ z: Double) {
        if z > 0.85 {
            isFaceDown = true
        } else if z < 0.6 {
            isFaceDown = false
        }
    }
}
