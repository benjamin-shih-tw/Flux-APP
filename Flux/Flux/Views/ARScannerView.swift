import SwiftUI
import AVFoundation
import SwiftData
import UIKit

// MARK: - Main AR Scanner View
struct ARScannerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(WaterAPIManager.self) private var apiManager

    @Query(filter: #Predicate<BottleProfile> { $0.isDefault == true }) private var defaultBottles: [BottleProfile]
    @Query private var allBottles: [BottleProfile]
    @Query private var settingsList: [UserSettings]

    private var currentSettings: UserSettings {
        if let first = settingsList.first { return first }
        let new = UserSettings()
        modelContext.insert(new)
        return new
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var submitting = false
    @State private var calibratedCapture: CalibratedWaterCapture?
    @State private var scanBottle: BottleProfile?
    @State private var scanBottleSignature: String?
    @State private var scanReview: WaterScanReview? = nil
    @State private var showReviewSheet = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showBottleSelector = false
    @State private var showBottleProfileScanner = false
    @State private var showScanHelp = false
    @State private var showManualEntry = false
    @State private var manualAfterReview = false
    @State private var showStartingLevel = false
    @State private var cameraDenied = false
    @State private var retryCapturedPhoto = false
    @State private var baselineAtCapture: BottleScanBaseline?
    @State private var sideScan: SideScanSession?
    @State private var showUnsupportedSideScan = false

    private struct SideScanSession: Identifiable {
        let id: UUID
        let name: String
        let signature: String
        let profile: SideWaterProfile
        let baseline: BottleScanBaseline?
    }

    // The bottle used for this scan
    private var activeBottle: BottleProfile? {
        defaultBottles.first ?? allBottles.first
    }

    var body: some View {
        NavigationStack {
            ZStack {
                FluxTheme.background.ignoresSafeArea()
                RadialGradient(colors: [FluxTheme.accent.opacity(0.11), .clear], center: .center, startRadius: 30, endRadius: 320)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack {
                        Text("掃描水瓶")
                            .font(.fluxFont(size: 28, relativeTo: .largeTitle, weight: .bold))
                        Spacer()
                        Button { showScanHelp = true } label: {
                            Image(systemName: "questionmark.circle")
                                .font(.system(size: 18))
                                .frame(width: 38, height: 38)
                                .fluxCard(cornerRadius: 19)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("掃描說明")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 12)

                    HStack {
                        Image(systemName: "waterbottle.fill")
                            .font(.system(size: 25))
                            .foregroundColor(FluxTheme.accent)
                            .frame(width: 40)
                        if let bottle = activeBottle {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bottle.name)
                                    .font(.fluxFont(.subheadline, weight: .semibold))
                                    .bold()
                                    .foregroundColor(.white)
                                Text(bottle.displaySummary)
                                    .font(.fluxFont(.caption))
                                    .foregroundColor(.gray)
                            }
                        } else {
                            Text("尚未建立水瓶")
                                .font(.fluxFont(.caption))
                                .foregroundColor(.orange)
                        }
                        Spacer()
                        Button {
                            showBottleSelector = true
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .fluxCard(cornerRadius: 18)
                    .padding(.horizontal, 16)

                    Group {
                        if scenePhase == .active && !showBottleSelector && !showBottleProfileScanner && !showScanHelp
                            && !showReviewSheet && !showError && !showManualEntry && !showStartingLevel
                            && !retryCapturedPhoto && sideScan == nil {
                            CalibratedWaterCameraView(
                                hasBottle: activeBottle != nil,
                                bottleOpeningDiameterCM: activeBottle?.diameterCM,
                                onCameraPermission: { cameraDenied = !$0 }
                            ) { capture in
                                guard !submitting, let bottle = activeBottle else { return nil }
                                submitting = true
                                calibratedCapture = capture
                                scanBottle = bottle
                                scanBottleSignature = bottleSignature(bottle)
                                baselineAtCapture = currentSettings.scanBaseline(for: bottle.measurementID)
                                defer { submitting = false }
                                return await sendImageToAPI(capture)
                            }
                            .id(activeBottle?.measurementID)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 26))
                    .padding(.horizontal, 12)
                    .padding(.top, 13)
                    Button(action: beginSideScan) {
                        Label("側拍水量（限可見水線的水瓶）", systemImage: "camera")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .font(.fluxFont(.caption, weight: .semibold))
                    .buttonStyle(.bordered)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
                    .disabled(submitting || activeBottle == nil)
                    if cameraDenied {
                        Button("在系統設定允許相機") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .font(.fluxFont(.caption, weight: .semibold))
                    }
                    HStack {
                        Button("手動記錄飲水") { showManualEntry = true }
                        Spacer()
                        Button("設定本瓶起始水量") { showStartingLevel = true }
                            .disabled(activeBottle == nil)
                    }
                    .font(.fluxFont(.caption, weight: .semibold))
                    .padding(.horizontal, 22)
                    .disabled(submitting)

                    Spacer(minLength: 8)

                    HStack(spacing: 12) {
                        Button {
                            showBottleProfileScanner = true
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "arkit")
                                    .font(.system(size: 18))
                                Text("新增\n水瓶")
                                    .font(.fluxFont(size: 11, relativeTo: .caption, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .frame(width: 98, height: 50)
                            .fluxCard(cornerRadius: 16)
                        }

                        Button {
                            showBottleSelector = true
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "list.bullet")
                                    .font(.system(size: 18))
                                Text("我的水瓶")
                                    .font(.fluxFont(size: 11, relativeTo: .caption, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .frame(width: 98, height: 50)
                            .fluxCard(cornerRadius: 16)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
            .navigationBarHidden(true)
            .alert("掃描水瓶", isPresented: $showScanHelp) {
                Button("知道了", role: .cancel) { }
            } message: {
                Text("俯拍：將瓶口內緣對齊圓框並保持水平。側拍：只支援側面可見水線的特定水瓶，請從「側拍水量」進入。")
            }
            .sheet(isPresented: $showReviewSheet, onDismiss: {
                if manualAfterReview {
                    manualAfterReview = false
                    showManualEntry = true
                }
            }) {
                if let review = scanReview, let bottle = scanBottle, let capture = calibratedCapture {
                    let selectedRawImage: UIImage = {
                        let idx = review.selectedFocusIndex
                        if idx > 0, idx <= capture.focusFrames.count {
                            return capture.focusFrames[idx - 1].image
                        }
                        return capture.image
                    }()
                    WaterSurfaceReviewSheet(
                        review: review,
                        bottle: bottle,
                        baseSensorImage: selectedRawImage,
                        previousRemaining: baselineAtCapture?.comparison(at: capture.capturedAt, capacity: bottle.totalVolumeMl),
                        onConfirm: { result, intent in
                            try applyScanResult(result, bottle: bottle, capturedAt: capture.capturedAt, intent: intent)
                            showReviewSheet = false
                            scanReview = nil
                        },
                        onRetake: {
                            showReviewSheet = false
                            scanReview = nil
                        },
                        onUseManual: {
                            manualAfterReview = true
                            showReviewSheet = false
                            scanReview = nil
                        }
                    )
                    .presentationDetents([.large])
                    .interactiveDismissDisabled(true)
                }
            }
            .sheet(isPresented: $showBottleSelector) {
                BottleSelectorSheet()
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: $sideScan, onDismiss: {
                if manualAfterReview {
                    manualAfterReview = false
                    showManualEntry = true
                }
            }) { session in
                SideWaterScanSheet(name: session.name, profile: session.profile, baseline: session.baseline) { remaining, height, date, intent in
                    guard let bottle = activeBottle, bottle.measurementID == session.id,
                          bottleSignature(bottle) == session.signature else {
                        throw HydrationRecordStore.RecordError.scanChanged
                    }
                    try HydrationRecordStore.recordScan(
                        remaining: remaining, capturedAt: date, heightCM: height, outerRadius: nil,
                        bottle: bottle, settings: currentSettings, expectedBaseline: session.baseline,
                        intent: intent, in: modelContext
                    )
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                } onManual: {
                    manualAfterReview = true
                    sideScan = nil
                }
            }
            .alert("這個水瓶無法側拍估量", isPresented: $showUnsupportedSideScan) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("側拍需要已儲存的有效瓶身剖面，以及從側面看得見的水線。你可以改用俯拍或手動記錄。")
            }
            .sheet(isPresented: $showManualEntry) {
                WaterRecordForm(title: "手動記錄飲水", footer: "只新增飲水紀錄。如果已選水瓶，下次掃描會重新建立該瓶基準。") { amount, date in
                    try HydrationRecordStore.recordManualDrink(
                        amount: amount, at: date, in: modelContext, invalidatingBottle: activeBottle?.measurementID,
                        settings: settingsList.first
                    )
                    calibratedCapture = nil
                }
            }
            .sheet(isPresented: $showStartingLevel) {
                if let bottle = activeBottle {
                    BottleStartingLevelForm(bottle: bottle, baseline: settingsList.first?.scanBaseline(for: bottle.measurementID)) { amount in
                        try HydrationRecordStore.save(in: modelContext) {
                            if let amount {
                                let baseline = BottleScanBaseline(remainingML: amount, capacityML: bottle.totalVolumeMl, capturedAt: Date())
                                try currentSettings.setScanBaseline(baseline, for: bottle.measurementID)
                            } else {
                                try currentSettings.clearScanBaseline(for: bottle.measurementID)
                            }
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: $showBottleProfileScanner) {
                BottleProfileScannerView()
            }
            .alert("掃描未完成", isPresented: $showError) {
                if retryable, let capture = calibratedCapture {
                    Button("重試這張照片") { retryPhoto(capture) }
                }
                Button("手動記錄飲水") { showManualEntry = true }
                Button("重新拍攝", role: .cancel) { calibratedCapture = nil }
            } message: {
                Text(errorMessage)
            }
        }
    }

    @State private var retryable = false

    private func beginSideScan() {
        guard !submitting, let bottle = activeBottle else { return }
        guard let profile = SideWaterProfile(heightCM: bottle.heightCM, capacityML: bottle.totalVolumeMl,
                                             heights: bottle.profileHeightCM, radii: bottle.profileRadiusCM) else {
            showUnsupportedSideScan = true
            return
        }
        sideScan = SideScanSession(id: bottle.measurementID, name: bottle.name, signature: bottleSignature(bottle),
                                   profile: profile, baseline: currentSettings.scanBaseline(for: bottle.measurementID))
    }

    private func retryPhoto(_ capture: CalibratedWaterCapture) {
        retryCapturedPhoto = true
        submitting = true
        Task { @MainActor in
            _ = await sendImageToAPI(capture)
            submitting = false
            retryCapturedPhoto = false
        }
    }

    // MARK: - Helpers
    @MainActor
    private func sendImageToAPI(_ capture: CalibratedWaterCapture) async -> String? {
        retryable = false
        guard let bottle = scanBottle,
              scanIsCurrent(bottle) else {
            errorMessage = "瓶子資料已變更，請重新拍攝。"
            showError = true
            return nil
        }

        do {
            // The backend measures the bottle only; drink accounting is local
            // and requires a separate, explicit user decision.
            let review = try await apiManager.scanWaterVolumeForReview(
                capture: capture,
                bottle: bottle
            )
            await MainActor.run {
                guard scanIsCurrent(bottle) else {
                    errorMessage = "量測期間瓶子資料已變更，請重新拍攝。"
                    showError = true
                    return
                }
                scanReview = review
                showReviewSheet = true
            }
        } catch WaterAPIManager.APIError.retake(let reason) {
            errorMessage = reason.contains("height")
                ? "這張照片無法判定唯一水位。請換個距離重拍，或直接手動記錄。"
                : "未能確認水面。請避開反光、對準瓶口再拍，或直接手動記錄。"
            showError = true
        } catch WaterAPIManager.APIError.connectionFailed {
            retryable = true
            errorMessage = "無法連到掃描服務。請確認 Mac 後台和手機在同一個網路，且已允許 Flux 使用區域網路。連線恢復後可以重試原照片。"
            showError = true
        } catch is CancellationError {
            return nil
        } catch {
            await MainActor.run {
                errorMessage = error.localizedDescription
                showError = true
            }
        }
        return nil
    }

    // Snapshot all geometric inputs so editing a bottle cannot reinterpret a scan.
    private func bottleSignature(_ bottle: BottleProfile) -> String {
        "\(bottle.measurementID)|\(bottle.totalVolumeMl)|\(bottle.heightCM)|\(bottle.diameterCM)|\(bottle.profileHeightCM)|\(bottle.profileRadiusCM)"
    }

    private func scanIsCurrent(_ bottle: BottleProfile) -> Bool {
        activeBottle?.measurementID == bottle.measurementID
            && allBottles.contains { $0.measurementID == bottle.measurementID }
            && scanBottleSignature == bottleSignature(bottle)
    }

    private func applyScanResult(_ result: WaterScanResult, bottle: BottleProfile, capturedAt: Date, intent: ScanSaveIntent) throws {
        guard scanIsCurrent(bottle) else { throw HydrationRecordStore.RecordError.scanChanged }
        try HydrationRecordStore.recordScan(
            remaining: result.remainingML, capturedAt: capturedAt,
            heightCM: result.waterHeightCM ?? result.waterDepthCM.map { max(0, bottle.heightCM - $0) },
            outerRadius: result.outerRadiusPx, bottle: bottle, settings: currentSettings,
            expectedBaseline: baselineAtCapture, intent: intent, isApproximate: result.isApproximate, in: modelContext
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

private struct AcousticProbeMetadata: Encodable {
    let probe_version: Int
    let route: String
    let speaker_offset_cm: Double
    let microphone_offset_cm: Double
    let direct_path_cm: Double
    let neck_length_cm: Double?
    let temperature_c: Double

    init(
        probeVersion: Int,
        route: String,
        speakerOffsetCM: Double,
        microphoneOffsetCM: Double,
        directPathCM: Double,
        neckLengthCM: Double?,
        temperatureC: Double
    ) {
        self.probe_version = probeVersion
        self.route = route
        self.speaker_offset_cm = speakerOffsetCM
        self.microphone_offset_cm = microphoneOffsetCM
        self.direct_path_cm = directPathCM
        self.neck_length_cm = neckLengthCM
        self.temperature_c = temperatureC
    }
}

struct AlignmentStatusCard: View {
    let title: String
    let detail: String
    let score: Double
    let isReady: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isReady ? "checkmark.circle.fill" : "gyroscope")
                .font(.system(size: 20))
                .foregroundColor(isReady ? .green : .blue)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.fluxFont(.caption))
                    .bold()
                    .foregroundColor(.white)
                Text(detail)
                    .font(.fluxFont(.caption2))
                    .foregroundColor(.white.opacity(0.7))
            }

            Spacer()

            Text("\(Int(score * 100))%")
                .font(.fluxFont(.caption))
                .bold()
                .foregroundColor(isReady ? .green : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background((isReady ? Color.green : Color.white).opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Interactive Water Surface Review & Adjustment Sheet
struct WaterSurfaceReviewSheet: View {
    @AppStorage("flux_show_diagnostics") private var showDiagnostics = false
    let review: WaterScanReview
    let bottle: BottleProfile
    let baseSensorImage: UIImage
    let previousRemaining: Double?
    let onConfirm: (WaterScanResult, ScanSaveIntent) throws -> Void
    let onRetake: () -> Void
    let onUseManual: () -> Void

    @Environment(WaterAPIManager.self) private var apiManager

    @State private var selectedCandidateIndex: Int?
    @State private var selectedRadiusPx: Double
    @State private var waterCenterDisp: CGPoint
    @State private var isManuallyAdjusted: Bool
    @State private var zoomed = false
    @State private var adjustingCenter = false
    @State private var confirming = false
    @State private var confirmError: String?
    @State private var markAsDrink = false
    @State private var hasSelectedWaterline: Bool
    @State private var serverReportedAmbiguity = false
    @State private var selectedWaterLevelID: Double?
    @State private var enteringKnownRemaining = false

    private let transform: SensorDisplayTransform
    private let rimCenterDisp: CGPoint
    private let uprightImage: UIImage

    init(
        review: WaterScanReview,
        bottle: BottleProfile,
        baseSensorImage: UIImage,
        previousRemaining: Double?,
        onConfirm: @escaping (WaterScanResult, ScanSaveIntent) throws -> Void,
        onRetake: @escaping () -> Void,
        onUseManual: @escaping () -> Void
    ) {
        self.review = review
        self.bottle = bottle
        self.baseSensorImage = baseSensorImage
        self.previousRemaining = previousRemaining
        self.onConfirm = onConfirm
        self.onRetake = onRetake
        self.onUseManual = onUseManual

        let xform = SensorDisplayTransform(
            rawWidth: Double(review.rawImageWidth),
            rawHeight: Double(review.rawImageHeight)
        )
        self.transform = xform
        let rimDisp = xform.toDisplay(CGPoint(x: review.outerCenterX, y: review.outerCenterY))
        self.rimCenterDisp = rimDisp

        if let cg = review.reviewImage.cgImage {
            self.uprightImage = UIImage(cgImage: cg, scale: 1, orientation: .right)
        } else {
            self.uprightImage = review.reviewImage
        }

        let initialIdx = review.recommendedCandidateIndex
        if let idx = initialIdx, review.candidates.indices.contains(idx) {
            let cand = review.candidates[idx]
            _selectedCandidateIndex = State(initialValue: idx)
            _selectedRadiusPx = State(initialValue: cand.radiusPx)
            _waterCenterDisp = State(initialValue: xform.toDisplay(CGPoint(x: cand.centerX, y: cand.centerY)))
            _isManuallyAdjusted = State(initialValue: review.autoResult == nil)
            _hasSelectedWaterline = State(initialValue: !cand.likelyBase || review.autoResult != nil)
        } else {
            _selectedCandidateIndex = State(initialValue: nil)
            _selectedRadiusPx = State(initialValue: review.outerRadiusPx * 0.56)
            _waterCenterDisp = State(initialValue: rimDisp)
            _isManuallyAdjusted = State(initialValue: true)
            _hasSelectedWaterline = State(initialValue: false)
        }
    }

    private var minRadiusPx: Double { max(12.0, review.outerRadiusPx * 0.20) }
    private var maxRadiusPx: Double { max(minRadiusPx + 4.0, review.outerRadiusPx * 0.94) }

    private var liveLevel: TopDownWaterEstimate? {
        guard hasSelectedWaterline else { return nil }
        if !serverReportedAmbiguity, let idx = selectedCandidateIndex, idx < review.candidates.count {
            let cand = review.candidates[idx]
            if let ml = cand.remainingVolumeML,
               let h = cand.waterHeightCM,
               let d = cand.waterDepthCM,
               ml.isFinite, (0...max(0, bottle.totalVolumeMl)).contains(ml),
               h.isFinite, d.isFinite,
               abs(cand.radiusPx - selectedRadiusPx) < 0.5 {
                return .init(heightCM: h, depthCM: d, remainingML: ml)
            }
        }
        if !serverReportedAmbiguity, let exact = WaterCaptureGeometry.solveWaterLevel(
            profileHeightsCM: review.reconciledHeightsCM,
            profileRadiiCM: review.reconciledRadiiCM,
            bottleHeightCM: bottle.heightCM,
            capacityML: bottle.totalVolumeMl,
            distanceCM: review.phoneToRimCM,
            focalLengthPx: review.focalLengthPx,
            observedRadiusPx: selectedRadiusPx
        ), exact.remainingML.isFinite {
            return .init(heightCM: exact.heightCM, depthCM: exact.depthCM, remainingML: exact.remainingML)
        }
        let inner = transform.toRaw(waterCenterDisp)
        let offset = hypot(inner.x - review.outerCenterX, inner.y - review.outerCenterY)
        // Keep the same centred-geometry constraint as the backend; do not
        // turn a clipped/off-axis circle into an estimate.
        guard review.imuAlignmentScore >= 0.82, (3...40).contains(review.phoneToRimCM),
              offset <= review.outerRadiusPx * 0.15,
              offset + selectedRadiusPx <= review.outerRadiusPx * 1.02,
              selectedRadiusPx >= 8, selectedRadiusPx < review.outerRadiusPx * 0.98,
              inner.x - selectedRadiusPx >= 0, inner.y - selectedRadiusPx >= 0,
              inner.x + selectedRadiusPx <= Double(review.rawImageWidth),
              inner.y + selectedRadiusPx <= Double(review.rawImageHeight) else { return nil }
        return TopDownWaterEstimate.closest(
            heights: review.reconciledHeightsCM, radii: review.reconciledRadiiCM,
            bottleHeightCM: bottle.heightCM, capacityML: bottle.totalVolumeMl,
            distanceCM: review.phoneToRimCM, focalPx: review.focalLengthPx,
            observedPx: selectedRadiusPx
        )
    }

    private func suggestedDrink(for level: TopDownWaterEstimate?) -> Int? {
        guard let level, level.approximation == nil else { return nil }
        return BottleScanBaseline.suggestedDrink(previous: previousRemaining, remaining: level.remainingML, capacity: bottle.totalVolumeMl)
    }

    private var selectionModeLabel: String {
        if let idx = selectedCandidateIndex, idx < review.candidates.count {
            if idx == review.recommendedCandidateIndex && review.autoResult != nil && !isManuallyAdjusted {
                return "模型自動偵測"
            }
            if idx == review.recommendedCandidateIndex {
                return "模型建議層"
            }
            return "候選層 #\(idx + 1)"
        }
        return "手動對齊水面"
    }

    var body: some View {
        let estimate = liveLevel
        let level = estimate?.confirmable(optionID: selectedWaterLevelID)
        let drink = suggestedDrink(for: level)
        ZStack {
            FluxTheme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                HStack {
                    Button("重拍") {
                        onRetake()
                    }
                    .font(.fluxFont(.subheadline, weight: .semibold))
                    .foregroundColor(.gray)
                    .disabled(confirming)

                    Spacer()

                    VStack(spacing: 2) {
                        Text("確認水面位置")
                            .font(.fluxFont(.headline, weight: .bold))
                            .foregroundColor(.white)
                        Text(bottle.name)
                            .font(.fluxFont(.caption))
                            .foregroundColor(.gray)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            zoomed.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass")
                                .font(.system(size: 12, weight: .semibold))
                            Text(zoomed ? "1x" : "放大")
                                .font(.fluxFont(.caption, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.12), in: Capsule())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        interactiveCanvas

                        // Compact legend & center-adjust toggle
                        HStack(spacing: 10) {
                            Label("瓶口(已鎖定)", systemImage: "circle.fill")
                                .font(.fluxFont(.caption2, weight: .medium))
                                .foregroundColor(.green)
                            Label("水面", systemImage: "circle.fill")
                                .font(.fluxFont(.caption2, weight: .medium))
                                .foregroundColor(.orange)
                            Spacer()
                            Button {
                                adjustingCenter.toggle()
                            } label: {
                                Text(adjustingCenter ? "完成圓心" : "微調圓心")
                                    .font(.fluxFont(.caption2, weight: .semibold))
                                    .foregroundColor(adjustingCenter ? .black : .white.opacity(0.85))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        adjustingCenter ? Color.orange : Color.white.opacity(0.12),
                                        in: Capsule()
                                    )
                            }
                            if hypot(waterCenterDisp.x - rimCenterDisp.x, waterCenterDisp.y - rimCenterDisp.y) > 2 {
                                Button("置中") {
                                    waterCenterDisp = rimCenterDisp
                                    selectedCandidateIndex = nil
                                    isManuallyAdjusted = true
                                    markAsDrink = false
                                    serverReportedAmbiguity = false
                                    selectedWaterLevelID = nil
                                    confirmError = nil
                                }
                                .font(.fluxFont(.caption2, weight: .semibold))
                                .foregroundColor(.cyan)
                            }
                        }
                        .padding(.horizontal, 16)

                        // Model candidate quick-pick chips
                        if !review.candidates.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("請選擇與實際水面相符的橘色圓圈")
                                    .font(.fluxFont(.caption, weight: .medium))
                                    .foregroundColor(.gray)
                                    .padding(.horizontal, 16)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(Array(review.candidates.enumerated()), id: \.element.id) { idx, cand in
                                            candidateChip(index: idx, candidate: cand)
                                        }
                                    }
                                    .padding(.horizontal, 16)
                                }
                            }
                        } else {
                            HStack(spacing: 8) {
                                Image(systemName: "hand.point.up.left.fill")
                                    .foregroundColor(.orange)
                                Text("未自動辨識出單一水面，請直接點選照片上的水面邊緣或拖曳滑桿對齊橘框。")
                                    .font(.fluxFont(.caption))
                                    .foregroundColor(.white.opacity(0.85))
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                            .padding(.horizontal, 16)
                        }

                        // Precision radius slider
                        VStack(spacing: 6) {
                            HStack {
                                Text("微調水面圓框")
                                    .font(.fluxFont(.caption, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.85))
                                Spacer()
                                Text(selectionModeLabel)
                                    .font(.fluxFont(.caption))
                                    .foregroundColor(.orange)
                            }

                            HStack(spacing: 10) {
                                Button {
                                    nudgeRadius(-3)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(.white.opacity(0.75))
                                }

                                Slider(
                                    value: Binding(
                                        get: { min(maxRadiusPx, max(minRadiusPx, selectedRadiusPx)) },
                                        set: { newValue in
                                            setManualRadius(newValue)
                                        }
                                    ),
                                    in: minRadiusPx...maxRadiusPx
                                )
                                .tint(.orange)

                                Button {
                                    nudgeRadius(3)
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(.white.opacity(0.75))
                                }
                            }
                        }
                        .padding(14)
                        .fluxCard(cornerRadius: 16)
                        .padding(.horizontal, 16)

                        // Live estimated volume card
                        VStack(spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("估計剩餘水量")
                                    .font(.fluxFont(.subheadline))
                                    .foregroundColor(.gray)
                                Spacer()
                                if let level {
                                    Text("≈ \(Int(level.remainingML.rounded())) ml")
                                        .font(.fluxFont(size: 26, relativeTo: .title2, weight: .bold))
                                        .foregroundColor(FluxTheme.accent)
                                } else if estimate?.approximation?.requiresChoice == true {
                                    Text("請選擇水位")
                                        .font(.fluxFont(.subheadline, weight: .semibold))
                                        .foregroundColor(.orange)
                                } else {
                                    Text(hasSelectedWaterline ? "此圓框超出可估範圍" : "請先點選水面邊緣")
                                        .font(.fluxFont(.subheadline, weight: .semibold))
                                        .foregroundColor(.orange)
                                }
                            }

                            if let approximation = estimate?.approximation {
                                approximationNote(approximation)
                            } else if let level {
                                HStack {
                                    Text(showDiagnostics ? "水深 \(String(format: "%.1f", level.depthCM)) cm · 水位高 \(String(format: "%.1f", level.heightCM)) cm" : "請確認橘色圈貼合水面邊緣")
                                        .font(.fluxFont(.caption))
                                        .foregroundColor(.gray)
                                    Spacer()
                                    if previousRemaining == nil {
                                        Text("建立今天的水量基準")
                                            .font(.fluxFont(.caption))
                                            .foregroundColor(.gray)
                                    }
                                }
                            }
                            if let amount = drink {
                                Toggle("確認喝掉約 \(amount) mL", isOn: $markAsDrink)
                                    .font(.fluxFont(.caption, weight: .semibold))
                                    .tint(FluxTheme.accent)
                                    .disabled(confirming)
                                Text("如果是倒掉、分享或更換水瓶，請只更新瓶內水量。")
                                    .font(.fluxFont(.caption))
                                    .foregroundStyle(.secondary)
                            }

                            Button("改為手動記錄飲水", action: onUseManual)
                                .font(.fluxFont(.caption, weight: .semibold))
                                .disabled(confirming)

                            if let confirmError {
                                Text(confirmError)
                                    .font(.fluxFont(.caption))
                                    .foregroundColor(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(14)
                        .fluxCard(cornerRadius: 16)
                        .padding(.horizontal, 16)
                    }
                    .padding(.bottom, 16)
                }
                .disabled(confirming)

                // Bottom CTA bar
                HStack(spacing: 12) {
                    Button {
                        onRetake()
                    } label: {
                        Text("重拍")
                            .font(.fluxFont(.headline, weight: .semibold))
                            .foregroundColor(.white.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                    }
                    .disabled(confirming)

                    Button {
                        Task { await confirmSelection() }
                    } label: {
                        HStack(spacing: 8) {
                            if confirming {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(0.85)
                            }
                            Text(confirmButtonTitle(estimate: estimate, level: level, drink: drink))
                                .font(.fluxFont(.headline, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            (level != nil && !confirming) ? FluxTheme.accent : Color.gray.opacity(0.4),
                            in: RoundedRectangle(cornerRadius: 16)
                        )
                    }
                    .disabled(level == nil || confirming)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 18)
                .background(FluxTheme.background.opacity(0.95))
            }
        }
        .sheet(isPresented: $enteringKnownRemaining) {
            BottleStartingLevelForm(bottle: bottle, baseline: nil, title: "輸入已知剩餘水量") { amount in
                guard let amount else { return }
                try onConfirm(
                    WaterScanResult(remainingML: amount, consumedML: nil, waterDepthCM: nil, waterHeightCM: nil,
                                    confidence: 0, methodUsed: "user_entered_remaining", outerRadiusPx: nil,
                                    debugImageBase64: nil, message: "已儲存已知瓶內水量", echoSNRDB: nil,
                                    resonanceSNRDB: nil, resonanceFrequencyHz: nil, acceptedAcousticRepeats: nil),
                    .remainingOnly
                )
            }
        }
    }

    private func confirmButtonTitle(estimate: TopDownWaterEstimate?, level: TopDownWaterEstimate?, drink: Int?) -> String {
        if confirming { return "計算中…" }
        if estimate?.approximation?.requiresChoice == true, level == nil { return "先選擇水位" }
        if level?.approximation != nil { return "儲存近似剩餘量" }
        if markAsDrink, let drank = drink {
            return "記為飲水 \(drank) mL"
        }
        return "只更新瓶內水量"
    }

    private func approximationNote(_ approximation: TopDownWaterEstimate.Approximation) -> some View {
        let range = approximation.compatibleVolumeML
        return VStack(alignment: .leading, spacing: 4) {
            if range.upperBound - range.lowerBound >= 1 {
                let minML = Int(range.lowerBound.rounded(.down))
                let maxML = Int(range.upperBound.rounded(.up))
                Text("近似值 · 模型可能範圍 \(minML)–\(maxML) mL")
                Text(approximation.requiresChoice
                     ? "同一個圓框可能對應到差很多的水位，照片無法分辨。請選比較符合現況的水量。"
                     : "有多個水位符合此圓框，採模型範圍中間附近的可行值。")
            } else {
                Text(approximation.radiusErrorPx > 0 ? "近似值 · 使用與此圓框最接近的模型水位。" : "近似值 · 此圓框無法確認唯一水位。")
            }
            if approximation.requiresChoice {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(approximation.options.enumerated()), id: \.element.id) { index, option in
                            let label = index == 0 ? "較低" : (index == approximation.options.count - 1 ? "較高" : "水位 \(index + 1)")
                            let selected = selectedWaterLevelID == option.id
                            Button {
                                selectedWaterLevelID = option.id
                                confirmError = nil
                            } label: {
                                Text("\(label)・約 \(Int(option.remainingML.rounded())) mL")
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .frame(minHeight: 44)
                                    .background(.orange.opacity(selected ? 0.27 : 0.09), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                Button("輸入已知剩餘水量") { enteringKnownRemaining = true }
                    .foregroundStyle(FluxTheme.accent)
                    .padding(.vertical, 6)
            }
            Text("請先確認橘框貼合水面；近似值只更新瓶內剩餘量，不計入飲水。")
        }
        .font(.fluxFont(.caption))
        .foregroundStyle(.orange)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var interactiveCanvas: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            let rimR = max(review.outerRadiusPx, 1)
            let viewHalfSpan = rimR * (zoomed ? 1.04 : 1.24)
            let ptPerPx = side / (2 * viewHalfSpan)

            let toCanvas: (CGPoint) -> CGPoint = { disp in
                CGPoint(
                    x: side / 2 + (disp.x - rimCenterDisp.x) * ptPerPx,
                    y: side / 2 + (disp.y - rimCenterDisp.y) * ptPerPx
                )
            }
            let fromCanvas: (CGPoint) -> CGPoint = { pt in
                CGPoint(
                    x: rimCenterDisp.x + (pt.x - side / 2) / ptPerPx,
                    y: rimCenterDisp.y + (pt.y - side / 2) / ptPerPx
                )
            }

            let imageCenterCanvas = toCanvas(
                CGPoint(x: transform.displayWidth / 2, y: transform.displayHeight / 2)
            )
            let rimCanvasCenter = toCanvas(rimCenterDisp)
            let waterCanvasCenter = toCanvas(waterCenterDisp)
            let rimDisplayDiameter = rimR * 2 * ptPerPx
            let waterDisplayDiameter = selectedRadiusPx * 2 * ptPerPx

            ZStack {
                Color.black

                Image(uiImage: uprightImage)
                    .resizable()
                    .frame(
                        width: transform.displayWidth * ptPerPx,
                        height: transform.displayHeight * ptPerPx
                    )
                    .position(imageCenterCanvas)

                // Locked green bottle rim
                Circle()
                    .stroke(Color.green, lineWidth: 2.5)
                    .frame(width: rimDisplayDiameter, height: rimDisplayDiameter)
                    .position(rimCanvasCenter)

                // Secondary detected candidate rings (dashed cyan)
                ForEach(Array(review.candidates.enumerated()), id: \.element.id) { idx, cand in
                    if idx != selectedCandidateIndex {
                        let cDisp = transform.toDisplay(CGPoint(x: cand.centerX, y: cand.centerY))
                        let cCanvas = toCanvas(cDisp)
                        let cRadiusPt = cand.radiusPx * ptPerPx
                        Circle()
                            .stroke(
                                cand.likelyBase ? Color.white.opacity(0.32) : Color.cyan.opacity(0.60),
                                style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])
                            )
                            .frame(width: cRadiusPt * 2, height: cRadiusPt * 2)
                            .position(cCanvas)

                        Text("#\(idx + 1)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                cand.likelyBase ? Color.white.opacity(0.65) : Color.cyan.opacity(0.9),
                                in: Capsule()
                            )
                            .position(x: cCanvas.x, y: max(14, cCanvas.y - cRadiusPt))
                    }
                }

                // Active orange water surface ring
                Circle()
                    .stroke(Color.orange.opacity(0.30), lineWidth: 8)
                    .frame(width: waterDisplayDiameter, height: waterDisplayDiameter)
                    .position(waterCanvasCenter)
                Circle()
                    .stroke(Color.orange, lineWidth: 2.75)
                    .frame(width: waterDisplayDiameter, height: waterDisplayDiameter)
                    .position(waterCanvasCenter)

                if adjustingCenter {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.orange)
                        .position(waterCanvasCenter)
                }

                // Top status badges inside canvas
                VStack {
                    HStack {
                        if showDiagnostics && review.focusStackCount > 1 {
                            HStack(spacing: 4) {
                                Image(systemName: "camera.aperture")
                                    .font(.system(size: 10, weight: .bold))
                                if let lp = review.selectedLensPosition {
                                    Text(String(format: "銳利對焦 · 焦段 %.2f", lp))
                                        .font(.fluxFont(.caption2, weight: .semibold))
                                } else {
                                    Text("單張對焦 \(review.selectedFocusIndex + 1)/\(review.focusStackCount)")
                                        .font(.fluxFont(.caption2, weight: .semibold))
                                }
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.68), in: Capsule())
                        }
                        Spacer()
                        Text(adjustingCenter ? "拖曳移動水面圓心" : "點選或拖曳水面邊緣")
                            .font(.fluxFont(.caption2, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.65), in: Capsule())
                    }
                    .padding(10)
                    Spacer()
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let touchedDisp = fromCanvas(value.location)
                        if adjustingCenter {
                            let dx = touchedDisp.x - rimCenterDisp.x
                            let dy = touchedDisp.y - rimCenterDisp.y
                            let maxShift = rimR * 0.13
                            let dist = hypot(dx, dy)
                            let factor = dist > maxShift ? maxShift / dist : 1.0
                            waterCenterDisp = CGPoint(
                                x: rimCenterDisp.x + dx * factor,
                                y: rimCenterDisp.y + dy * factor
                            )
                            selectedCandidateIndex = nil
                            isManuallyAdjusted = true
                            markAsDrink = false
                            serverReportedAmbiguity = false
                            selectedWaterLevelID = nil
                            confirmError = nil
                        } else if hypot(value.translation.width, value.translation.height) >= 5 {
                            let distPx = hypot(touchedDisp.x - waterCenterDisp.x, touchedDisp.y - waterCenterDisp.y)
                            setManualRadius(distPx)
                        }
                    }
                    .onEnded { value in
                        guard !adjustingCenter else { return }
                        let travel = hypot(value.translation.width, value.translation.height)
                        let touchedDisp = fromCanvas(value.location)
                        if travel < 8 {
                            // Snap to a nearby candidate ring if tapped close to its edge.
                            var snapped: Int?
                            var bestDelta = 18.0 / ptPerPx
                            for (idx, cand) in review.candidates.enumerated() {
                                let cDisp = transform.toDisplay(CGPoint(x: cand.centerX, y: cand.centerY))
                                let d = hypot(touchedDisp.x - cDisp.x, touchedDisp.y - cDisp.y)
                                let delta = abs(d - cand.radiusPx)
                                if delta < bestDelta {
                                    bestDelta = delta
                                    snapped = idx
                                }
                            }
                            if let idx = snapped {
                                selectCandidate(idx)
                                return
                            }
                        }
                        let distPx = hypot(touchedDisp.x - waterCenterDisp.x, touchedDisp.y - waterCenterDisp.y)
                        setManualRadius(distPx)
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func candidateChip(index: Int, candidate: WaterSurfaceCandidate) -> some View {
        let isSelected = selectedCandidateIndex == index
        let title: String = {
            if index == review.recommendedCandidateIndex { return "★ 模型建議" }
            if candidate.likelyBase { return "較深層 #\(index + 1)" }
            return "候選 #\(index + 1)"
        }()
        let mlText = candidate.remainingVolumeML.map { "\(Int($0.rounded())) ml" } ?? "—"

        Button {
            selectCandidate(index)
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.fluxFont(.caption, weight: .semibold))
                Text(mlText)
                    .font(.fluxFont(.caption, weight: .bold))
            }
            .foregroundColor(isSelected ? .black : .white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                isSelected ? Color.orange : Color.white.opacity(0.10),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .stroke(isSelected ? Color.orange : Color.white.opacity(0.16), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func selectCandidate(_ index: Int) {
        guard !confirming, review.candidates.indices.contains(index) else { return }
        let cand = review.candidates[index]
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        selectedCandidateIndex = index
        selectedRadiusPx = cand.radiusPx
        waterCenterDisp = transform.toDisplay(CGPoint(x: cand.centerX, y: cand.centerY))
        isManuallyAdjusted = !(review.autoResult != nil && index == review.recommendedCandidateIndex)
        hasSelectedWaterline = true
        markAsDrink = false
        serverReportedAmbiguity = false
        selectedWaterLevelID = nil
        confirmError = nil
    }

    private func nudgeRadius(_ deltaPx: Double) {
        setManualRadius(selectedRadiusPx + deltaPx)
    }

    private func setManualRadius(_ radius: Double) {
        guard !confirming, radius.isFinite else { return }
        selectedRadiusPx = min(maxRadiusPx, max(minRadiusPx, radius))
        selectedCandidateIndex = nil
        isManuallyAdjusted = true
        hasSelectedWaterline = true
        markAsDrink = false
        serverReportedAmbiguity = false
        selectedWaterLevelID = nil
        confirmError = nil
    }

    @MainActor
    private func confirmSelection() async {
        guard !confirming, let level = liveLevel?.confirmable(optionID: selectedWaterLevelID) else { return }
        confirmError = nil
        if level.approximation != nil {
            // Never ask the same strict endpoint to reject a known ambiguity
            // again. Save only the exact same displayed, explicitly chosen value.
            let result = WaterScanResult(
                remainingML: level.remainingML, consumedML: nil,
                waterDepthCM: level.depthCM, waterHeightCM: level.heightCM,
                confidence: 0, methodUsed: "vision_review_approximate", outerRadiusPx: nil,
                debugImageBase64: nil, message: "已儲存近似剩餘量",
                echoSNRDB: nil, resonanceSNRDB: nil, resonanceFrequencyHz: nil,
                acceptedAcousticRepeats: nil, isApproximate: true
            )
            do { try onConfirm(result, .remainingOnly) }
            catch { confirmError = error.localizedDescription }
            return
        }
        let approvedAmount = markAsDrink ? suggestedDrink(for: level) : nil
        let intent: ScanSaveIntent = approvedAmount == nil ? .remainingOnly : .recordDrink
        func save(_ result: WaterScanResult) throws {
            if let approvedAmount {
                let verified = BottleScanBaseline.suggestedDrink(
                    previous: previousRemaining, remaining: result.remainingML, capacity: bottle.totalVolumeMl
                )
                guard verified == approvedAmount else {
                    markAsDrink = false
                    throw WaterAPIManager.APIError.serverError("實際重算的水量與預覽不同。請只更新瓶內水量，或手動記錄已知的飲水量。")
                }
            }
            try onConfirm(result, intent)
        }
        // Fast path: user confirmed the model's auto-accepted result without edits.
        if let auto = review.autoResult,
           !isManuallyAdjusted,
           selectedCandidateIndex == review.recommendedCandidateIndex {
            do { try save(auto) }
            catch { confirmError = error.localizedDescription }
            return
        }

        confirming = true
        defer { confirming = false }
        let waterRaw = transform.toRaw(waterCenterDisp)

        do {
            let result = try await apiManager.confirmManualWaterCircle(
                image: baseSensorImage,
                bottle: bottle,
                outerCenter: CGPoint(x: review.outerCenterX, y: review.outerCenterY),
                outerRadiusPx: review.outerRadiusPx,
                innerCenter: waterRaw,
                innerRadiusPx: selectedRadiusPx,
                focalLengthPx: review.focalLengthPx,
                imuAlignmentScore: review.imuAlignmentScore
            )
            try save(result)
        } catch WaterAPIManager.APIError.retake(let reason)
            where reason.localizedCaseInsensitiveContains("no unique physical water height") {
            serverReportedAmbiguity = true
            markAsDrink = false
            selectedWaterLevelID = nil
            confirmError = liveLevel == nil ? "這個圓框不在可估範圍內。請先微調同一張照片的水面邊緣。" : nil
        } catch {
            confirmError = error.localizedDescription
        }
    }
}

// MARK: - Result Confirmation Sheet
struct WaterResultSheet: View {
    @AppStorage("flux_show_diagnostics") private var showDiagnostics = false
    let result: WaterScanResult
    let bottleName: String
    let onConfirm: () -> Void
    let onDismiss: () -> Void

    @Environment(WaterAPIManager.self) private var apiManager

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 40, height: 5)
                    .padding(.top)

                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundColor(.blue)

                VStack(spacing: 6) {
                    Text("掃描完成")
                        .font(.fluxFont(.title2))
                        .bold()
                    Text(bottleName)
                        .font(.fluxFont(.subheadline))
                        .foregroundColor(.gray)
                }

                if showDiagnostics, let debugImg = apiManager.lastDebugImage {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("偵測疊圖")
                            .font(.fluxFont(.caption))
                            .bold()
                            .foregroundColor(.gray)
                        Image(uiImage: debugImg)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                        HStack(spacing: 12) {
                            Label("綠色：瓶口", systemImage: "circle")
                                .font(.fluxFont(.caption2))
                                .foregroundColor(.green)
                            Label("橘色：水面", systemImage: "circle")
                                .font(.fluxFont(.caption2))
                                .foregroundColor(.orange)
                        }
                    }
                    .padding(.horizontal)
                }

                VStack(spacing: 12) {
                    HStack {
                        Text("估計剩餘")
                            .foregroundColor(.gray)
                        Spacer()
                        Text("≈ \(Int(result.remainingML.rounded())) ml")
                            .font(.fluxFont(.title3))
                            .bold()
                            .foregroundColor(.blue)
                    }

                    HStack {
                        Text("水深")
                            .foregroundColor(.gray)
                        Spacer()
                        if let depth = result.waterDepthCM {
                            Text(String(format: "%.1f cm", depth))
                                .font(.fluxFont(.subheadline))
                                .bold()
                        } else {
                            Text("無法取得")
                                .font(.fluxFont(.subheadline))
                                .foregroundColor(.gray)
                        }
                    }

                    if showDiagnostics {
                    HStack {
                        Text("信心分數")
                            .foregroundColor(.gray)
                        Spacer()
                        Text(String(format: "%.0f%%", result.confidence * 100))
                            .font(.fluxFont(.subheadline))
                            .bold()
                    }

                    HStack {
                        Text("估算方式")
                            .foregroundColor(.gray)
                        Spacer()
                        Text(result.methodUsed)
                            .font(.fluxFont(.subheadline))
                            .bold()
                    }

                    if let repeats = result.acceptedAcousticRepeats,
                       let echoSNR = result.echoSNRDB {
                        HStack {
                            Text("聲學檢查")
                                .foregroundColor(.gray)
                            Spacer()
                            Text("\(repeats) echoes · \(echoSNR, format: .number.precision(.fractionLength(1))) dB SNR")
                                .font(.fluxFont(.caption))
                                .bold()
                        }
                    }

                    if let frequency = result.resonanceFrequencyHz {
                        HStack {
                            Text("共振")
                                .foregroundColor(.gray)
                            Spacer()
                            Text(String(format: "%.0f Hz", frequency))
                                .font(.fluxFont(.caption))
                                .bold()
                        }
                    }
                    }

                    if let consumed = result.consumedML, consumed > 0 {
                        HStack {
                            Text("本次飲用")
                                .foregroundColor(.gray)
                            Spacer()
                            Text("\(Int(consumed)) ml")
                                .font(.fluxFont(.title3))
                                .bold()
                                .foregroundColor(.green)
                        }
                    } else if result.consumedML == nil {
                        Text("首次掃描，已建立水量基準")
                            .font(.fluxFont(.caption))
                            .foregroundColor(.gray)
                    }

                    if let h = result.waterHeightCM {
                        HStack {
                            Text("水位高度")
                                .foregroundColor(.gray)
                            Spacer()
                            Text(String(format: "%.1f cm", h))
                                .font(.fluxFont(.subheadline))
                                .bold()
                        }
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.08))
                .cornerRadius(16)
                .padding(.horizontal)

                HStack(spacing: 16) {
                    Button(action: onDismiss) {
                        Text("捨棄")
                            .font(.fluxFont(.headline))
                            .foregroundColor(.gray)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(16)
                    }
                    Button(action: onConfirm) {
                        Text(result.consumedML != nil && (result.consumedML ?? 0) > 0 ? "記錄飲水" : "儲存掃描")
                            .font(.fluxFont(.headline))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .cornerRadius(16)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
    }
}

// MARK: - Bottle Selector Sheet
struct BottleSelectorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var bottles: [BottleProfile]
    @State private var showBottleProfileScanner = false

    var body: some View {
        NavigationStack {
            List {
                if bottles.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "waterbottle")
                            .font(.system(size: 40))
                            .foregroundColor(.gray)
                        Text("尚未建立水瓶")
                            .foregroundColor(.gray)
                        Text("新增水瓶後即可拍照估算水量")
                            .font(.fluxFont(.caption))
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(bottles) { bottle in
                        HStack {
                            Image(systemName: bottle.isDefault ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(bottle.isDefault ? .blue : .gray)
                            VStack(alignment: .leading) {
                                Text(bottle.name).bold()
                                Text(bottle.displaySummary)
                                    .font(.fluxFont(.caption))
                                    .foregroundColor(.gray)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            bottles.forEach { $0.isDefault = false }
                            bottle.isDefault = true
                            dismiss()
                        }
                    }
                    .onDelete { indexSet in
                        indexSet.forEach { modelContext.delete(bottles[$0]) }
                    }
                }
            }
            .navigationTitle("我的水瓶")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showBottleProfileScanner = true
                    } label: {
                        Label("新增水瓶", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("完成") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showBottleProfileScanner) {
                BottleProfileScannerView()
            }
        }
    }
}

// MARK: - Camera Picker (UIImagePickerController wrapper)
struct CameraPickerView: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .rear
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPickerView

        init(_ parent: CameraPickerView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.image = img
            }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

private extension UIImage {
    /// Make the displayed photo and the JPEG sent to the server share the
    /// same upright pixel coordinate system. Camera JPEGs can otherwise carry
    /// a portrait orientation tag while their raw pixels remain landscape,
    /// shifting manually selected circles on the backend.
    func normalizedForMeasurement() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
