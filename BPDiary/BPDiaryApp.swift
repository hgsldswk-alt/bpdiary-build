import SwiftUI

@main struct BPDiaryApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    @UIApplicationDelegateAdaptor(NotificationDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup {
            Group {
                if model.checkingIntro { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.background) }
                else if model.showingIntro { PaywallView(closeIntro: { model.showingIntro = false }) }
                else if model.locked { Button(L.t("解锁健康记录")) { Task { await model.unlock() } }.buttonStyle(LargeButton(primary: true)).padding() }
                else { HomeView() }
            }.environmentObject(model).environment(\.diaryTheme, model.data.settings.theme).tint(model.data.settings.theme.accent)
                .dynamicTypeSize(model.isolated && ProcessInfo.processInfo.arguments.contains("-bigtext") ? .accessibility5 : model.data.settings.fontSize == 2 ? .accessibility5 : model.data.settings.fontSize == 1 ? .accessibility2 : .xLarge)
                .task { delegate.model = model; delegate.drain(); await model.start() }
                .onChange(of: phase) { _, p in
                    if p == .background {
                        model.showingHistorySample = false
                        model.cancelSample()
                        if model.data.settings.faceLock { model.locked = true }
                    }
                    if p == .active { model.clipboardBecameActive(); Task { await model.start() } }
                }
                .onOpenURL { url in
                    guard url.scheme == "bpdiary" else { return }
                    if url.host == "entry" { model.startReading(.bp) }
                    if url.host == "widgets" {
                        model.widgetDeepLink = DiaryWidgetStyle(rawValue: url.lastPathComponent)
                        model.open(.widgets)
                    }
                }
                .alert(L.t("提示"), isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) { Button(L.t("知道了")) { model.message = nil }.accessibilityIdentifier("dismissMessage") } message: { Text(model.message ?? "") }
        }
    }
}
