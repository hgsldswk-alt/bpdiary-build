import SwiftUI
import StoreKit
import WidgetKit
import LocalAuthentication

enum SheetRoute: String, Identifiable { case entry, glucose, weight, persons, trend, report, settings, reminders, paywall, importCode, milestone, widgets; var id: String { rawValue } }
enum PremiumFeature: String {
    case trends, history, csv, reportImage, pdf, printing, familyShare, streakShare, theme, faceLock
    case mediumWidget, largeWidget, rectangularWidget, circularWidget, inlineWidget, advancedReminders, advanceAlert
}

@MainActor final class AppModel: ObservableObject {
    @Published var data = AppData()
    @Published var sheet: SheetRoute?
    @Published var message: String?
    @Published var importPayload: ShareCode.Payload?
    @Published var editingBP: BPReading?
    @Published var editingGlucose: GlucoseReading?
    @Published var editingWeight: WeightReading?
    @Published var products: [Product] = []
    @Published var purchasing = false
    @Published var storeStatus: String?
    @Published private(set) var checkingIntro = false
    @Published var showingIntro = false
    @Published var showingUpsell = false
    @Published var showingSampleOffer = false
    @Published var showingHistorySample = false
    @Published var widgetDeepLink: DiaryWidgetStyle?
    @Published var locked = false
    @Published var healthStatus = ""
    @Published var milestone: String?
    @Published private(set) var pasteHint = PasteHintState(changeCount: UIPasteboard.general.changeCount)
    var canWrite = true
    let isolated: Bool
    private var transactions: Task<Void, Never>?
    private var entitlementRefresh: Task<Void, Never>?
    private var reminderTask: Task<Void, Never>?
    private var healthSyncing = false
    private var starting = false
    private var loadingProducts = false
    private var pendingSample: (features: [PremiumFeature], action: () -> Bool)?
    private var acceptedSample = false
    var person: Person { data.selectedPerson }
    var rows: [BPReading] { data.readings.filter { $0.personID == person.id }.sorted { $0.date > $1.date } }
    var premium: Bool { data.entitlement.hasPro(at: Date()) }
    var proID: String { Bundle.main.object(forInfoDictionaryKey: "BPDiaryProProductID") as? String ?? "com.hgsldswk.bpdiary.pro" }
    private var legacyTrialID: String { Bundle.main.object(forInfoDictionaryKey: "BPDiaryTrialProductID") as? String ?? "com.hgsldswk.bpdiary.trial" }
    init() {
        let args = ProcessInfo.processInfo.arguments
        #if DEBUG
        isolated = args.contains("-demo") || args.contains("-ui-testing")
        #else
        isolated = false
        #endif
        if isolated { if args.contains("-demo") { data = Self.demo() } }
        else { do { data = try Store.load() } catch { canWrite = false; message = L.t("本地文件无法读取，已停止写入以保护原始记录。") } }
        data.launchCount += 1
        if isolated && args.contains("-legacy-ended") {
            data.entitlement = Entitlement(firstOpen: Date().addingTimeInterval(-31 * 86400), trialDays: 30)
            data.entitlement.proStartedAt = data.entitlement.firstOpen
        }
        if !Launch.isFree && data.entitlement.trialDays > 0 && data.entitlement.proStartedAt == nil { data.entitlement.proStartedAt = Date() }
        if isolated {
            for route in [SheetRoute.entry, .trend, .report, .persons, .settings, .paywall] where args.contains("-" + route.rawValue) { sheet = route }
            if args.contains("-import"), let code = ShareCode.encode(Self.demo(), person: Self.demoPerson) { importPayload = ShareCode.decode(code); sheet = .importCode }
            if args.contains("-ui-pro") { data.entitlement.purchasedPro = true }
            if args.contains("-free-data") { data.entitlement = Entitlement() }
            if args.contains("-free-quota") {
                for _ in 0..<Entitlement.freeReadingLimit {
                    data.readings.append(BPReading(personID: person.id, date: Date(), systolic: 128, diastolic: 82))
                }
            }
        }
        if data.entitlement.purchasedPro { data.introPaywallShown = true }
        let allowsIntro = !args.contains("-skip-intro-paywall") && (!isolated || args.contains("-intro-paywall"))
        checkingIntro = allowsIntro && canWrite && !Launch.isFree && !data.introPaywallShown && !data.entitlement.purchasedPro
        locked = !isolated && data.settings.faceLock
        persist()
    }
    func persist(coreAction: Bool = false) {
        guard canWrite, !isolated else { return }
        let previousProgress = data.coreReviewProgress
        if coreAction { data.coreReviewProgress = .recording(previousProgress) }
        do {
            try Store.save(data)
            if coreAction { CoreReview.shared.record(data.coreReviewProgress) }
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            data.coreReviewProgress = previousProgress
            message = L.t("保存失败，请稍后重试。")
        }
        let previous = reminderTask
        reminderTask = Task { await previous?.value; await ReminderScheduler.reschedule(data: self.data, now: Date()) }
    }
    func select(_ p: Person) {
        if data.selectedPersonID != p.id { milestone = nil; showingHistorySample = false }
        data.selectedPersonID = p.id
        persist()
    }
    func open(_ route: SheetRoute) {
        if route == .paywall { storeStatus = nil; showingUpsell = true }
        else { sheet = route }
    }
    func newReadingAllowed(_ metric: Metric) -> Bool {
        guard !person.readOnly else { return false }
        guard data.entitlement.canAddReading(count: data.readingCount(metric, personID: person.id), at: Date()) else {
            open(.paywall)
            return false
        }
        return true
    }
    func startReading(_ metric: Metric) {
        guard newReadingAllowed(metric) else { return }
        editingBP = nil; editingGlucose = nil; editingWeight = nil
        open(metric == .bp ? .entry : metric == .glucose ? .glucose : .weight)
    }
    func canShowReading(id: UUID, date: Date, now: Date) -> Bool {
        data.entitlement.hasPro(at: now) || showingHistorySample || data.grandfatheredReadingIDs.contains(id) ||
            date >= HealthCore.rangeStart(days: Entitlement.freeHistoryDays, now: now)
    }
    func requestPremium(_ feature: PremiumFeature, action: @escaping () -> Bool) {
        requestPremium([feature], action: action)
    }
    func requestPremium(_ features: [PremiumFeature], action: @escaping () -> Bool) {
        if premium || features.isEmpty { _ = action() }
        else if features.contains(where: { data.usedPremiumSamples.contains($0.rawValue) }) { open(.paywall) }
        else {
            pendingSample = (features, action)
            acceptedSample = false
            showingSampleOffer = true
        }
    }
    func acceptSample() { acceptedSample = true; showingSampleOffer = false }
    func completeSample() {
        let pending = pendingSample
        let accepted = acceptedSample
        pendingSample = nil
        acceptedSample = false
        guard accepted, let pending else { return }
        if pending.action(), !premium {
            data.usedPremiumSamples.formUnion(pending.features.map(\.rawValue))
            persist()
        }
    }
    func cancelSample() { pendingSample = nil; acceptedSample = false; showingSampleOffer = false }

    func start() async {
        guard !starting else { return }
        starting = true; defer { starting = false }
        if !isolated && transactions == nil {
            transactions = Task { [weak self] in
                for await result in Transaction.updates {
                    guard let self, !Task.isCancelled else { return }
                    if case .verified(let t) = result, [self.proID, self.legacyTrialID].contains(t.productID) { await self.refreshEntitlements(); await t.finish() }
                }
            }
        }
        if !isolated { await refreshEntitlements() }
        if checkingIntro {
            data.introPaywallShown = true
            persist()
            showingIntro = !premium
            checkingIntro = false
        }
        if data.settings.healthEnabled { await syncHealth() }
        if locked { await unlock() }
    }
    func unlock() async {
        let context = LAContext()
        do { let success = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: L.t("解锁健康记录")); locked = !success } catch { locked = true }
    }
    func receive(_ text: String) {
        dismissPasteHint()
        guard let payload = ShareCode.decode(text) else { message = L.t("口令不完整或格式不正确，请重新复制。") ; return }
        guard payload.device != data.deviceID else { message = L.t("这是您自己的口令，无需导入。") ; return }
        importPayload = payload; sheet = .importCode
    }
    func confirmImport() {
        guard let payload = importPayload else { return }
        do {
            var updated = data
            try ShareCode.apply(payload, to: &updated)
            guard data.canImport(updated, at: Date()) else { open(.paywall); return }
            data = updated; persist(); sheet = nil
        } catch { message = L.t("无法导入自己的口令或较旧的更新。") }
    }
    func importCSV(_ bytes: Data) throws {
        var updated = data
        try CSV.importData(bytes, to: &updated)
        guard data.canImport(updated, at: Date()) else { open(.paywall); return }
        data = updated
        persist()
        message = L.t("导入完成，重复记录已跳过。")
    }
    func toggleMed(_ r: Reminder, date: Date = Date()) {
        if let i = data.medLogs.firstIndex(where: { $0.reminderID == r.id && Calendar.current.isDate($0.date, inSameDayAs: date) }) { data.medLogs.remove(at: i) }
        else { data.medLogs.append(MedLog(reminderID: r.id, personID: r.personID, date: date)) }; persist()
    }
    func clipboardBecameActive() {
        guard !isolated else { return }
        pasteHint.becameActive(changeCount: UIPasteboard.general.changeCount)
    }
    func dismissPasteHint() { pasteHint.dismiss() }
    func dismissMilestone() {
        if let milestone { data.seenMilestones.insert(person.id.uuidString + milestone) }
        milestone = nil
        persist()
    }
    func markMedicationTaken(_ r: Reminder, date: Date) {
        var updated = data
        guard updated.markMedicationTaken(r, date: date) else { return }
        data = updated
        persist()
    }
    func afterSave(_ r: BPReading) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let now = Date()
        for card in Milestones.cards(rows.filter { canShowReading(id: $0.id, date: $0.date, now: now) }, now: now) {
            let identity = person.id.uuidString + card
            let key = identity + Date().formatted(.dateTime.year().month())
            if !data.seenMilestones.contains(key) && !data.seenMilestones.contains(identity) {
                milestone = card
                data.seenMilestones.insert(key)
                break
            }
        }
        persist()
    }
    var reviewVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1" }

    var reviewScene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    func requestRecordReview() -> Bool {
        guard let scene = reviewScene else { return false }
        SKStoreReviewController.requestReview(in: scene)
        data.reviewedVersion = reviewVersion
        persist()
        return true
    }

    func syncHealth() async {
        guard !isolated, data.settings.healthEnabled, !healthSyncing else { return }
        healthSyncing = true; defer { healthSyncing = false }
        let owner = data.persons.first { $0.isOwner && !$0.readOnly }?.id
        do {
            let imported = try await HealthKitSync.sync(data)
            if let owner, data.settings.healthEnabled && data.persons.first(where: { $0.isOwner && !$0.readOnly })?.id == owner {
                let now = Date()
                var capped = false
                func canImport(_ metric: Metric) -> Bool {
                    let allowed = data.entitlement.canAddReading(count: data.readingCount(metric, personID: owner), at: now)
                    if !allowed { capped = true }
                    return allowed
                }
                for r in imported.readings.sorted(by: { $0.date > $1.date }) where r.source == .healthKit && !data.readings.contains(where: { $0.healthKitUUID == r.healthKitUUID }) {
                    if canImport(.bp) { data.readings.append(r) }
                }
                for r in imported.glucose.sorted(by: { $0.date > $1.date }) where r.source == .healthKit && !data.glucose.contains(where: { $0.healthKitUUID == r.healthKitUUID }) {
                    if canImport(.glucose) { data.glucose.append(r) }
                }
                for r in imported.weights.sorted(by: { $0.date > $1.date }) where r.source == .healthKit && !data.weights.contains(where: { $0.healthKitUUID == r.healthKitUUID }) {
                    if canImport(.weight) { data.weights.append(r) }
                }
                healthStatus = L.t(capped ? "部分健康记录超过免费版上限。" : "健康同步已完成；读取权限由系统保护。")
            }
            persist()
        }
        catch { healthStatus = L.t("健康未授权或同步失败。去 设置 > 健康 > 数据访问 打开；本地记录不受影响。") }
    }
    func loadProducts() async {
        guard !isolated, !loadingProducts else { return }
        loadingProducts = true; defer { loadingProducts = false }
        storeStatus = nil
        do { products = try await Product.products(for: [proID]); if products.isEmpty { storeStatus = L.t("商品暂不可用，请稍后重试。") } }
        catch { storeStatus = L.t("商品暂不可用，请稍后重试。") }
    }
    func purchasePro() async {
        guard !isolated, !purchasing, let product = products.first(where: { $0.id == proID }) else { return }
        purchasing = true; defer { purchasing = false }
        storeStatus = nil
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let t) = verification else { storeStatus = L.t("无法验证购买，请尝试恢复购买。") ; return }
                await refreshEntitlements()
                await t.finish()
                if data.entitlement.purchasedPro { showingIntro = false; showingUpsell = false; if sheet == .paywall { sheet = nil } }
            case .pending: storeStatus = L.t("购买正在等待批准，批准后会自动解锁。")
            case .userCancelled: break
            @unknown default: break
            }
        } catch { storeStatus = L.t("购买未完成，请检查网络后重试。") }
    }
    func restore() async {
        guard !isolated, !purchasing else { return }
        purchasing = true; defer { purchasing = false }
        storeStatus = nil
        do { try await AppStore.sync(); await refreshEntitlements(); storeStatus = L.t("已检查购买记录。") }
        catch { storeStatus = L.t("恢复购买失败，请稍后重试。") }
    }
    func refreshEntitlements() async {
        let previous = entitlementRefresh
        let next = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await self.readStoreEntitlements()
        }
        entitlementRefresh = next
        await next.value
    }
    private func readStoreEntitlements() async {
        var pro = false
        for await verification in Transaction.currentEntitlements {
            guard case .verified(let t) = verification, t.revocationDate == nil else { continue }
            if t.productID == proID { pro = true }
            if t.productID == legacyTrialID { data.entitlement.trialClaimedAt = min(data.entitlement.trialClaimedAt ?? t.originalPurchaseDate, t.originalPurchaseDate) }
        }
        data.entitlement.purchasedPro = pro
        if pro { showingIntro = false; data.introPaywallShown = true }
        persist()
    }
    static let demoPerson = Person(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, name: L.t("妈"), avatar: L.t("妈"))
    static func demo() -> AppData {
        var d = AppData(); let p = demoPerson; d.persons.append(p)
        d.entitlement.purchasedPro = true
        for day in 0..<60 {
            for hour in [7, 19] {
                let date = Calendar.current.date(bySettingHour: hour, minute: 35, second: 0, of: Calendar.current.date(byAdding: .day, value: -day, to: Date())!)!
                for person in d.persons { d.readings.append(BPReading(personID: person.id, date: date, systolic: 124 + day % 16, diastolic: 78 + day % 9, pulse: 70 + day % 6)) }
            }
            if day % 7 == 0 { d.glucose.append(GlucoseReading(personID: d.persons[0].id, date: Date().addingTimeInterval(Double(-day * 86400)), tenths: 55, period: .fasting)); d.weights.append(WeightReading(personID: d.persons[0].id, date: Date().addingTimeInterval(Double(-day * 86400)), grams: 65000 + day * 20)) }
        }
        d.reminders.append(Reminder(personID: d.persons[0].id, medication: true, name: L.t("降压药"), minute: 480))
        return d
    }
}
