import SwiftUI

@main
struct EnlightenMeApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
                // 全局锁定暗色：夜间使用，页面风格与首页保持一致
                .preferredColorScheme(.dark)
        }
    }
}
