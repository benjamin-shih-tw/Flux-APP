import AVFoundation
import SwiftUI
import UIKit

struct SideWaterScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let name: String
    let profile: SideWaterProfile
    let baseline: BottleScanBaseline?
    let onSave: (Double, Double, Date, ScanSaveIntent) throws -> Void
    let onManual: () -> Void

    @State private var eligible = false
    @State private var cameraPresented = false
    @State private var cameraDenied = false
    @State private var openingCamera = false
    @State private var pendingPhoto: (image: UIImage, selectedAt: Date)?
    @State private var photo: UIImage?
    @State private var pixels: SideWaterPixels?
    @State private var capturedAt: Date?
    @State private var bottom: CGPoint?
    @State private var geometry: SideWaterGeometry?
    @State private var fraction: Double?
    @State private var finding: SideWaterLineDetector.Result?
    @State private var isManualLine = false
    @State private var recordDrink = false
    @State private var errorMessage: String?

    private var remaining: Double? { fraction.flatMap { profile.remaining(at: $0) } }
    private var suggestedDrink: Int? {
        guard let capturedAt, let remaining else { return nil }
        return ScanSaveIntent.recordDrink.recordedAmount(
            previous: baseline?.comparison(at: capturedAt, capacity: profile.capacityML),
            remaining: remaining, capacity: profile.capacityML
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("只支援側面看得到水線的水瓶", systemImage: "info.circle.fill")
                        .font(.headline)
                    Text("適用：透明、半透明，或有足夠寬且連續的透明水位窗的圓形瓶身。不透明、金屬保溫瓶，或水線被標籤遮住時，請改用俯拍或手動記錄。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text(name).font(.headline)

                    if let photo {
                        Text(instruction).font(.subheadline.bold())
                        photoPreview(photo)
                        if let remaining, let fraction {
                            LabeledContent("側拍估計剩餘", value: "約 \(Int(remaining.rounded())) mL")
                                .font(.headline)
                            Text("水面距瓶底約 \((profile.heightCM * fraction).formatted(.number.precision(.fractionLength(1)))) cm。請先確認藍線與實際水線吻合；不吻合可以在照片上點選正確水線。")
                                .font(.footnote).foregroundStyle(.secondary)
                            if let amount = suggestedDrink {
                                Toggle("確認喝掉約 \(amount) mL", isOn: $recordDrink)
                            }
                            Button(recordDrink && suggestedDrink != nil ? "確認並記錄飲水" : "確認，只更新瓶內水量", action: save)
                                .buttonStyle(.borderedProminent)
                        }
                        HStack {
                            Button("重拍", action: startCamera)
                            Button("重新標記瓶底與瓶口", action: resetMarks)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Text("將瓶子直立放在平面上並取下瓶蓋。用後鏡頭對準瓶身中段，正面平視拍下完整瓶子，避免從上往下拍。")
                            .font(.subheadline)
                        Toggle("這個瓶子的側面能看見水線", isOn: $eligible)
                        Button(action: startCamera) {
                            Label("拍一張側面照", systemImage: "camera")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!eligible || openingCamera)
                    }
                    if cameraDenied {
                        Button("開啟系統設定以允許相機") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                    HStack {
                        Button("改用俯拍") { dismiss() }
                        Button("手動記錄飲水", action: onManual)
                    }
                    .font(.subheadline)
                }
                .padding(20)
            }
            .navigationTitle("側拍水量")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("關閉") { dismiss() } } }
            .fullScreenCover(isPresented: $cameraPresented, onDismiss: usePendingPhoto) {
                SideWaterPhotoPicker { image in
                    pendingPhoto = image.map { ($0, Date()) }
                    cameraPresented = false
                }
                .ignoresSafeArea()
            }
            .alert("側拍未完成", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage ?? "") }
        }
    }

    private var instruction: String {
        if bottom == nil { return "① 點選照片中的瓶底中心（瓶子和桌面的接觸高度）。" }
        if geometry == nil { return "② 點選瓶口中心（不要點瓶蓋或瓶肩）。" }
        if isManualLine { return "已標記手動水線。請核對藍線後再儲存。" }
        switch finding {
        case .found: return "③ 已找到一條候選水線。請確認藍線確實是水與空氣的交界。"
        case .ambiguous: return "③ 找到多條可能的線。有看見水線才點選；看不清就重拍或改用俯拍。"
        default: return "③ 沒有可靠的水線。有看見水線才點選；看不清就重拍或改用俯拍。"
        }
    }

    private func photoPreview(_ photo: UIImage) -> some View {
        // The image view and the tap target share exactly the same fitted rectangle.
        GeometryReader { proxy in
            let scale = min(proxy.size.width / photo.size.width, proxy.size.height / photo.size.height)
            let fitted = CGSize(width: scale * photo.size.width, height: scale * photo.size.height)
            ZStack {
                Image(uiImage: photo)
                    .resizable()
                    .frame(width: fitted.width, height: fitted.height)
                Canvas { context, _ in
                    if let bottom { drawMarker(bottom, scale, in: context) }
                    if let geometry {
                        drawMarker(geometry.top, scale, in: context)
                        if let fraction {
                            let radius = profile.projectedRadius(at: fraction, in: geometry) * 0.82
                            let a = geometry.point(at: fraction, lateral: -radius)
                            let b = geometry.point(at: fraction, lateral: radius)
                            var line = Path()
                            line.move(to: CGPoint(x: a.x * scale, y: a.y * scale))
                            line.addLine(to: CGPoint(x: b.x * scale, y: b.y * scale))
                            context.stroke(line, with: .color(.cyan), lineWidth: 3)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .frame(width: fitted.width, height: fitted.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { event in
                mark(CGPoint(x: event.location.x / scale, y: event.location.y / scale), imageSize: photo.size)
            })
            .accessibilityLabel("水瓶側拍標記照片")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 380)
    }

    private func drawMarker(_ point: CGPoint, _ scale: Double, in context: GraphicsContext) {
        let rect = CGRect(x: point.x * scale - 5, y: point.y * scale - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: rect), with: .color(.yellow))
        context.stroke(Path(ellipseIn: rect), with: .color(.black), lineWidth: 1.5)
    }

    private func mark(_ point: CGPoint, imageSize: CGSize) {
        if let geometry {
            let f = geometry.fraction(at: point)
            guard SideWaterLineDetector.measurableRange.contains(f),
                  abs(geometry.lateral(at: point)) <= profile.projectedRadius(at: f, in: geometry),
                  profile.remaining(at: f) != nil else {
                errorMessage = "請點瓶身內看得見的水線，避開瓶口與瓶底。如果水線不在照片中，請改用俯拍。"
                return
            }
            fraction = f
            isManualLine = true
            recordDrink = false
        } else if let bottom {
            guard let candidate = SideWaterGeometry(bottom: bottom, top: point, imageSize: imageSize) else {
                errorMessage = "請確認瓶子夠大且直立、兩端都在照片內。先點瓶底中心，再點瓶口中心；需要時可重拍。"
                return
            }
            geometry = candidate
            if let pixels {
                let finding = SideWaterLineDetector.detect(in: pixels, geometry: candidate, profile: profile)
                self.finding = finding
                if case .found(let f) = finding { fraction = f }
            }
        } else {
            bottom = point
        }
    }

    private func resetMarks() {
        bottom = nil
        geometry = nil
        fraction = nil
        finding = nil
        isManualLine = false
        recordDrink = false
    }

    private func startCamera() {
        guard eligible, !openingCamera else { return }
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorMessage = "此裝置目前無法使用相機。"
            return
        }
        openingCamera = true
        Task { @MainActor in
            defer { openingCamera = false }
            let allowed: Bool
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: allowed = true
            case .notDetermined: allowed = await AVCaptureDevice.requestAccess(for: .video)
            default: allowed = false
            }
            cameraDenied = !allowed
            if allowed { cameraPresented = true }
        }
    }

    private func usePendingPhoto() {
        guard let pending = pendingPhoto else { return }
        pendingPhoto = nil
        guard let prepared = SideWaterPhoto(pending.image) else {
            errorMessage = "無法讀取這張照片，請重拍。"
            return
        }
        resetMarks()
        photo = prepared.image
        pixels = prepared.pixels
        capturedAt = pending.selectedAt
    }

    private func save() {
        guard let remaining, let fraction, let capturedAt else { return }
        do {
            try onSave(remaining, fraction * profile.heightCM, capturedAt,
                       recordDrink && suggestedDrink != nil ? .recordDrink : .remainingOnly)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct SideWaterPhotoPicker: UIViewControllerRepresentable {
    var completion: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        if UIImagePickerController.isCameraDeviceAvailable(.rear) { picker.cameraDevice = .rear }
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {
        context.coordinator.completion = completion
    }

    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        var completion: (UIImage?) -> Void
        init(completion: @escaping (UIImage?) -> Void) { self.completion = completion }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            completion(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(nil) }
    }
}

struct SideWaterPhoto {
    let image: UIImage
    let pixels: SideWaterPixels

    init?(_ original: UIImage) {
        let longest = max(original.size.width, original.size.height)
        guard longest.isFinite, longest > 0 else { return nil }
        let scale = min(1, 900 / longest)
        let width = max(1, Int((original.size.width * scale).rounded()))
        let height = max(1, Int((original.size.height * scale).rounded()))
        let size = CGSize(width: width, height: height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            original.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cgImage = upright.cgImage, let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let copied = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4, space: colorSpace,
                                          bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            context.draw(cgImage, in: CGRect(origin: .zero, size: size))
            return true
        }
        guard copied, let pixels = SideWaterPixels(width: width, height: height, rgba: rgba) else { return nil }
        image = upright
        self.pixels = pixels
    }
}
