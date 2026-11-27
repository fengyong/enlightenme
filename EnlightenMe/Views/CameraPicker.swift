import SwiftUI
import UIKit

struct CameraPicker: UIViewControllerRepresentable {
    enum MediaType: Identifiable {
        case photo
        case video

        var id: Int {
            switch self {
            case .photo: return 0
            case .video: return 1
            }
        }
    }

    let mediaType: MediaType
    let onCapture: (UIImage?, URL?) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = mediaType == .photo ? ["public.image"] : ["public.movie"]
        picker.videoQuality = .typeHigh
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (UIImage?, URL?) -> Void
        let onCancel: () -> Void

        init(onCapture: @escaping (UIImage?, URL?) -> Void, onCancel: @escaping () -> Void) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            let videoURL = info[.mediaURL] as? URL
            onCapture(image, videoURL)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}
