import SwiftUI

struct WidgetOptionsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var preview: DiaryWidgetStyle?

    var body: some View {
        SheetFrame(title: L.t("小组件")) {
            List {
                Section {
                    Text(L.t("从 iPhone 的主屏幕或锁屏添加小组件。"))
                }
                ForEach(DiaryWidgetStyle.allCases, id: \.self) { style in
                    Button { open(style) } label: {
                        HStack {
                            Text(style.title)
                            Spacer()
                            Image(systemName: model.premium || style == .small ? "chevron.right" : "lock")
                                .foregroundStyle(Palette.sub).accessibilityHidden(true)
                        }
                    }.accessibilityIdentifier("widget-" + style.rawValue)
                }
            }
        }
        .onAppear { openDeepLink() }
        .onChange(of: model.widgetDeepLink) { _, _ in openDeepLink() }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            if let preview {
                SheetFrame(title: preview.title) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            DiaryWidgetContent(style: preview, data: model.data, date: Date()).modifier(PremiumCardSurface())
                            if preview != .small && !model.premium {
                                Text(L.t("这是样式预览。解锁高级版后可将该样式添加到系统界面。"))
                                    .font(.subheadline).foregroundStyle(Palette.sub)
                            }
                        }.padding(20)
                    }
                }
            }
        }
    }

    private func openDeepLink() {
        guard let style = model.widgetDeepLink else { return }
        model.widgetDeepLink = nil
        open(style)
    }

    private func open(_ style: DiaryWidgetStyle) {
        let feature: PremiumFeature
        switch style {
        case .small: preview = style; return
        case .medium: feature = .mediumWidget
        case .large: feature = .largeWidget
        case .rectangular: feature = .rectangularWidget
        case .circular: feature = .circularWidget
        case .inline: feature = .inlineWidget
        }
        model.requestPremium(feature) { preview = style; return true }
    }
}
