import SwiftUI

struct CheckInDetailView: View {
    let media: CheckInMedia?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let media = media, let url = MediaStore.url(for: media) {
                    if media.kind == .photo, let image = UIImage(contentsOfFile: url.path) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    } else if media.kind == .video {
                        VideoPreview(url: url)
                    }
                } else {
                    Text("打卡媒体已不可用")
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .navigationTitle("打卡留念")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
