import SwiftUI
import SwiftData

/// Value snapshot: another device may delete a record while a sheet is open.
struct HydrationRecordDraft: Identifiable {
    let id: UUID
    let amountML: Int
    let timestamp: Date

    init(_ record: WaterRecord) {
        id = record.id
        amountML = record.amountML
        timestamp = record.timestamp
    }
}

struct WaterRecordForm: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let footer: String
    let allowsDateEdit: Bool
    var onSave: (Int, Date) throws -> Void
    @State private var text: String
    @State private var date: Date
    @State private var showingError = false
    @State private var errorMessage = ""

    init(title: String, footer: String = "請輸入 1–5,000 mL。", amount: Int? = nil,
         timestamp: Date? = nil, onSave: @escaping (Int, Date) throws -> Void) {
        self.title = title
        self.footer = footer
        self.onSave = onSave
        allowsDateEdit = timestamp != nil
        _text = State(initialValue: amount.map(String.init) ?? "")
        _date = State(initialValue: min(timestamp ?? Date(), Date()))
    }

    private var amount: Int? {
        Int(text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { (1...5000).contains($0) ? $0 : nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("飲水量（mL）", text: $text).keyboardType(.numberPad)
                    if allowsDateEdit {
                        DatePicker("飲水時間", selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    }
                } footer: { Text(footer) }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        guard let amount else { return }
                        do {
                            try onSave(amount, allowsDateEdit ? date : Date())
                            dismiss()
                        } catch {
                            errorMessage = error.localizedDescription
                            showingError = true
                        }
                    }
                    .disabled(amount == nil || (allowsDateEdit && date > Date()))
                }
            }
            .alert("未能儲存紀錄", isPresented: $showingError) {
                Button("知道了", role: .cancel) {}
            } message: { Text(errorMessage) }
        }
    }
}

struct HydrationHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(HealthKitManager.self) private var healthManager
    @Environment(WatchConnectivityManager.self) private var watchManager
    @Query(sort: \WaterRecord.timestamp, order: .reverse) private var records: [WaterRecord]
    @State private var editing: HydrationRecordDraft?
    @State private var deleting: HydrationRecordDraft?
    @State private var showsDelete = false
    @State private var showsError = false

    var body: some View {
        NavigationStack {
            List(records) { record in
                Button {
                    editing = HydrationRecordDraft(record)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(record.amountML.formatted()) mL").font(.headline)
                            Text(record.timestamp.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "square.and.pencil").accessibilityHidden(true)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("編輯這筆飲水紀錄")
                .swipeActions(allowsFullSwipe: false) {
                    Button("刪除", systemImage: "trash", role: .destructive) {
                        deleting = HydrationRecordDraft(record)
                        showsDelete = true
                    }
                }
            }
            .overlay { if records.isEmpty { ContentUnavailableView("沒有飲水紀錄", systemImage: "drop") } }
            .navigationTitle("飲水紀錄")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: csv) { Label("匯出 CSV", systemImage: "square.and.arrow.up") }
                }
            }
            .sheet(item: $editing) { item in
                WaterRecordForm(
                    title: "編輯飲水紀錄",
                    footer: HealthKitManager.isImportedRecord(item.id)
                        ? "這筆由其他 App 匯入；在 Flux 的更正不會改寫 Apple 健康中的原始紀錄。"
                        : "可更正飲水量和時間；不會改動水瓶基準。",
                    amount: item.amountML, timestamp: item.timestamp
                ) { amount, date in
                    try HydrationRecordStore.update(id: item.id, amount: amount, date: date, in: modelContext)
                }
            }
            .confirmationDialog("刪除選取的飲水紀錄？", isPresented: $showsDelete, titleVisibility: .visible) {
                Button("刪除這一筆", role: .destructive) {
                    guard let item = deleting else { return }
                    let id = item.id
                    deleting = nil
                    do { try delete(id) }
                    catch { showsError = true }
                }
                Button("取消", role: .cancel) { deleting = nil }
            }
            .alert("未能刪除紀錄", isPresented: $showsError) { Button("知道了") {} }
        }
    }

    private var csv: String {
        let formatter = ISO8601DateFormatter()
        let rows = records.reversed().map { "\(formatter.string(from: $0.timestamp)),\($0.amountML)" }
        return (["timestamp,amount_ml"] + rows).joined(separator: "\n")
    }

    private func delete(_ id: UUID) throws {
        try HydrationRecordStore.delete(id: id, in: modelContext)
        watchManager.rememberLocalDeletion(id)
        Task { await healthManager.deleteWaterRecord(id: id) }
    }
}

struct BottleStartingLevelForm: View {
    @Environment(\.dismiss) private var dismiss
    let bottle: BottleProfile
    let baseline: BottleScanBaseline?
    let title: String
    let onSave: (Double?) throws -> Void
    @State private var input: String
    @State private var confirmingClear = false
    @State private var showingError = false

    init(bottle: BottleProfile, baseline: BottleScanBaseline?, title: String = "設定起始水量",
         onSave: @escaping (Double?) throws -> Void) {
        self.bottle = bottle
        self.baseline = baseline
        self.title = title
        self.onSave = onSave
        _input = State(initialValue: baseline.flatMap { $0.isApproximate == true ? nil : String($0.remainingML) } ?? "")
    }

    private var amount: Double? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value.isFinite, bottle.totalVolumeMl.isFinite,
              bottle.totalVolumeMl > 0, (0...bottle.totalVolumeMl).contains(value) else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(bottle.name)
                    TextField("目前瓶內剩餘量（mL）", text: $input).keyboardType(.decimalPad)
                } footer: {
                    Text("範圍：0–\(bottle.totalVolumeMl.formatted()) mL。這只會更新本瓶的基準，不會新增飲水紀錄。")
                }
                if baseline != nil {
                    Button("清除本瓶的掃描基準", role: .destructive) { confirmingClear = true }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") { if let amount { save(amount) } }.disabled(amount == nil)
                }
            }
            .confirmationDialog("清除本瓶的掃描基準？", isPresented: $confirmingClear, titleVisibility: .visible) {
                Button("清除基準", role: .destructive) { save(nil) }
            }
            .alert("未能更新本瓶基準", isPresented: $showingError) { Button("知道了") {} }
        }
    }

    private func save(_ amount: Double?) {
        do { try onSave(amount); dismiss() }
        catch { showingError = true }
    }
}
