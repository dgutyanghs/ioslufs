import SwiftUI
import AVFoundation
import Photos
import MobileCoreServices
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var showingVideoPicker = false
    @State private var videoURL: URL?
    @State private var selectedLUFS: LUFSLevel = .minus16
    @State private var isProcessing = false
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var processedVideoURL: URL?
    
    enum LUFSLevel: String, CaseIterable {
        case minus10 = "-10 LUFS"
        case minus12 = "-12 LUFS"
        case minus16 = "-16 LUFS"
        case minus24 = "-24 LUFS"
        
        var value: Float {
            switch self {
            case .minus10: return -10.0
            case .minus12: return -12.0
            case .minus16: return -16.0
            case .minus24: return -24.0
            }
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // 标题
                Text("视频响度调节器")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .padding(.top)
                
                // 视频选择器 - iOS 14兼容版本
                Button(action: {
                    showingVideoPicker = true
                }) {
                    VStack {
                        Image(systemName: "video.badge.plus")
                            .font(.system(size: 50))
                            .foregroundColor(.blue)
                        Text("选择视频")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(12)
                }
                .padding(.horizontal)
                .sheet(isPresented: $showingVideoPicker) {
                    VideoPickerView { url in
                        self.videoURL = url
                    }
                }
                
                // 显示选中的视频信息
                if let videoURL = videoURL {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("已选择视频:")
                            .font(.headline)
                        Text(videoURL.lastPathComponent)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color.green.opacity(0.1))
                    .cornerRadius(8)
                    .padding(.horizontal)
                }
                
                // LUFS选择器
                VStack(alignment: .leading, spacing: 12) {
                    Text("选择目标响度 (LUFS)")
                        .font(.headline)
                        .padding(.horizontal)
                    
                    // iOS 14兼容的网格布局
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            ForEach(Array(LUFSLevel.allCases.prefix(2)), id: \.self) { level in
                                lufsButton(for: level)
                            }
                        }
                        HStack(spacing: 12) {
                            ForEach(Array(LUFSLevel.allCases.suffix(2)), id: \.self) { level in
                                lufsButton(for: level)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                
                Spacer()
                
                // 处理按钮
                Button(action: {
                    processVideo()
                }) {
                    HStack {
                        if isProcessing {
                            if #available(iOS 14.0, *) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .progressViewStyle(CircularProgressViewStyle(tint: .white))
                            } else {
                                // iOS 14以下的加载指示器
                                Text("⏳")
                            }
                        }
                        Text(isProcessing ? "处理中..." : "开始处理")
                            .font(.headline)
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(videoURL != nil && !isProcessing ? Color.blue : Color.gray)
                    .cornerRadius(12)
                }
                .disabled(videoURL == nil || isProcessing)
                .padding(.horizontal)
                .padding(.bottom)
            }
        }
        .alert(isPresented: $showAlert) {
            Alert(title: Text("提示"), message: Text(alertMessage), dismissButton: .default(Text("确定")))
        }
    }
    
    private func lufsButton(for level: LUFSLevel) -> some View {
        Button(action: {
            selectedLUFS = level
        }) {
            Text(level.rawValue)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(selectedLUFS == level ? .white : .primary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(selectedLUFS == level ? Color.blue : Color.gray.opacity(0.2))
                .cornerRadius(10)
        }
    }
    
    private func processVideo() {
        guard let inputURL = videoURL else { return }
        
        // 检查相册权限
        checkPhotoLibraryPermission { granted in
            if !granted {
                DispatchQueue.main.async {
                    self.alertMessage = "需要相册访问权限才能保存处理后的视频。请在设置中允许访问相册。"
                    self.showAlert = true
                }
                return
            }
            
            DispatchQueue.main.async {
                self.isProcessing = true
            }
            
            let audioProcessor = AudioProcessor()
            audioProcessor.adjustVideoLUFS(
                inputURL: inputURL,
                targetLUFS: self.selectedLUFS.value
            ) { result in
                DispatchQueue.main.async {
                    self.isProcessing = false
                    
                    switch result {
                    case .success(let outputURL):
                        self.processedVideoURL = outputURL
                        self.saveToPhotoLibrary(url: outputURL)
                    case .failure(let error):
                        self.alertMessage = "处理失败: \(error.localizedDescription)"
                        self.showAlert = true
                    }
                }
            }
        }
    }
    
    private func checkPhotoLibraryPermission(completion: @escaping (Bool) -> Void) {
        let status = PHPhotoLibrary.authorizationStatus()
        
        switch status {
        case .authorized, .limited:
            completion(true)
        case .denied, .restricted:
            completion(false)
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization { newStatus in
                completion(newStatus == .authorized || newStatus == .limited)
            }
        @unknown default:
            completion(false)
        }
    }
    
    private func saveToPhotoLibrary(url: URL) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }) { success, error in
            DispatchQueue.main.async {
                if success {
                    self.alertMessage = "视频处理完成！已成功保存到相册。\n\n目标响度: \(self.selectedLUFS.rawValue)"
                    self.showAlert = true
                    
                    // 清理临时文件
                    try? FileManager.default.removeItem(at: url)
                } else {
                    let errorMessage = error?.localizedDescription ?? "未知错误"
                    self.alertMessage = "视频处理完成，但保存到相册失败: \(errorMessage)"
                    self.showAlert = true
                }
            }
        }
    }
}

// iOS 14兼容的视频选择器
struct VideoPickerView: UIViewControllerRepresentable {
    let onVideoPicked: (URL) -> Void
    
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = .photoLibrary
        picker.mediaTypes = ["public.movie"]
        picker.allowsEditing = false
        return picker
    }
    
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: VideoPickerView
        
        init(_ parent: VideoPickerView) {
            self.parent = parent
        }
        
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let url = info[.mediaURL] as? URL {
                parent.onVideoPicked(url)
            }
            picker.dismiss(animated: true)
        }
        
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

#Preview {
    ContentView()
}