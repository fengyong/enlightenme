import SwiftUI
import AVFoundation
import AVKit

struct CheckInView: View {
    let onSave: (CheckInMedia) -> Void
    let onSkip: () -> Void

    @State private var pickerType: CameraPicker.MediaType?
    @State private var capturedImage: UIImage?
    /// 已写入本地、等待用户确认的打卡媒体；重拍/关闭弹窗时需要清理。
    @State private var previewMedia: CheckInMedia?
    @State private var showPermissionAlert = false
    @State private var showSaveError = false
    /// 防止「保存打卡」连点重复 attach。
    @State private var isSaving = false
    @State private var didSubmit = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 28) {
                    Spacer()

                    if previewMedia != nil {
                        previewPanel
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "camera.aperture")
                                .font(.system(size: 46))
                                .foregroundStyle(.orange)
                            Text("为这一刻留念")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white)
                            Text("拍张照片或录段视频，记录本次烛光")
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.6))
                        }

                        GlassEffectContainer(spacing: 12) {
                            VStack(spacing: 12) {
                                checkInButton(title: "拍照", systemImage: "camera.fill") {
                                    openPicker(.photo)
                                }
                                checkInButton(title: "录视频", systemImage: "video.fill") {
                                    openPicker(.video)
                                }
                                Button {
                                    onSkip()
                                } label: {
                                    Text("跳过")
                                        .font(.headline)
                                        .frame(maxWidth: .infinity)
                                }
                                .controlSize(.large)
                                .buttonStyle(.glass)
                            }
                        }
                        .padding(.horizontal, 48)
                    }

                    Spacer()

                    if previewMedia != nil {
                        Button("保存打卡") {
                            saveCheckIn()
                        }
                        .font(.headline)
                        .controlSize(.large)
                        .buttonStyle(.glassProminent)
                        .tint(.orange)
                        .padding(.bottom, 20)
                        .disabled(isSaving)
                    }
                }
                .alert("保存打卡失败", isPresented: $showSaveError) {
                    Button("好", role: .cancel) {}
                } message: {
                    Text("没有成功写入本地，请重试或检查可用存储空间。")
                }
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .alert("需要相机/麦克风权限", isPresented: $showPermissionAlert) {
                Button("去设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("请在系统设置中允许使用相机与麦克风。")
            }
            .fullScreenCover(item: $pickerType) { type in
                CameraPicker(mediaType: type) { image, videoURL in
                    handleCapture(image: image, videoURL: videoURL)
                    pickerType = nil
                } onCancel: {
                    pickerType = nil
                }
                .ignoresSafeArea()
            }
            .onDisappear {
                cleanupPendingMediaIfNeeded()
            }
        }
    }

    @ViewBuilder
    private var previewPanel: some View {
        VStack(spacing: 18) {
            if let media = previewMedia {
                if media.kind == .photo, let image = capturedImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 380)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                } else if media.kind == .video, let url = MediaStore.url(for: media) {
                    VideoPreview(url: url)
                        .frame(height: 380)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            Button("重拍") {
                discardPendingMedia()
            }
            .font(.subheadline)
            .buttonStyle(.glass)
        }
        .padding(.horizontal, 30)
    }

    private func checkInButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .buttonStyle(.glass)
    }

    private func openPicker(_ type: CameraPicker.MediaType) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            pickerType = type
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted { pickerType = type }
                    else { showPermissionAlert = true }
                }
            }
        default:
            showPermissionAlert = true
        }
    }

    private func handleCapture(image: UIImage?, videoURL: URL?) {
        discardPendingMedia()
        if let image = image {
            guard let media = MediaStore.savePhoto(image) else {
                showSaveError = true
                return
            }
            capturedImage = image
            previewMedia = media
        } else if let url = videoURL {
            guard let media = MediaStore.saveVideo(at: url) else {
                showSaveError = true
                return
            }
            capturedImage = nil
            previewMedia = media
        }
    }

    /// 用户确认后才挂到会话；媒体在拍摄回来时就已落到 App 沙盒，
    /// 所以不依赖相机返回的临时视频 URL，取消时由 onDisappear 清理。
    private func saveCheckIn() {
        guard !isSaving, let media = previewMedia else { return }
        isSaving = true
        didSubmit = true
        onSave(media)
    }

    private func discardPendingMedia() {
        if let media = previewMedia {
            MediaStore.delete(media)
        }
        previewMedia = nil
        capturedImage = nil
        isSaving = false
        didSubmit = false
    }

    private func cleanupPendingMediaIfNeeded() {
        guard !didSubmit, let media = previewMedia else { return }
        MediaStore.delete(media)
        previewMedia = nil
        capturedImage = nil
    }
}

struct VideoPreview: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black
            if let player = player {
                VideoPlayer(player: player)
            } else {
                ProgressView().tint(.orange)
            }
        }
        .onAppear { player = AVPlayer(url: url) }
        .onDisappear { player?.pause(); player = nil }
    }
}
