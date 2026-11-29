import StoreKit
import SwiftUI

struct PremiumPrompts: ViewModifier {
    @EnvironmentObject private var model: AppModel
    let route: SheetRoute?
    private var active: Bool { model.sheet == route }

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { active && model.showingSampleOffer },
            set: { if active && !$0 { model.showingSampleOffer = false } }
        ), onDismiss: { model.completeSample() }) {
            SheetFrame(title: L.t("高级功能可免费体验 1 次"), close: { model.cancelSample() }, compactClose: true) {
                ScrollView {
                    VStack(spacing: 16) {
                        IconTile(icon: "sparkles", tint: Palette.teal)
                        Button(L.t("体验这项功能")) { model.acceptSample() }
                            .buttonStyle(LargeButton(primary: true, height: 52)).accessibilityIdentifier("confirmPremiumSample")
                        Button(L.t("取消"), role: .cancel) { model.cancelSample() }.frame(minHeight: 44)
                    }.padding(20)
                }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(
            get: { active && model.showingUpsell },
            set: { if active && !$0 { model.showingUpsell = false } }
        )) { PaywallView() }
    }
}

struct PaywallView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.diaryTheme) private var theme
    var closeIntro: (() -> Void)? = nil

    private var product: Product? { model.products.first { $0.id == model.proID } }
    private var purchased: Bool { model.data.entitlement.purchasedPro }
    private let mint = Palette.adaptive(0x266955, 0xA6E1C7)
    private let amber = Palette.adaptive(0x855924, 0xEAC385)
    private let blue = Palette.adaptive(0x425C8A, 0xBCD1F4)

    var body: some View {
        SheetFrame(title: L.t("解锁高级版"), close: closeIntro, compactClose: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    if !purchased {
                        let remaining = model.data.entitlement.remainingDays(at: Date())
                        if remaining > 0 {
                            Label(L.f("高级功能还剩 %@ 天", String(remaining)), systemImage: "clock")
                                .font(.subheadline).modifier(PremiumCardSurface()).accessibilityIdentifier("trialRemaining")
                        }
                    }
                    features
                    comparison
                }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 20)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { purchasePanel }
        }.task { if !purchased { await model.loadProducts() } }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "heart.fill").font(.title3).foregroundStyle(Color(red: 1, green: 0.8, blue: 0.68))
                Image(systemName: "waveform.path.ecg").font(.system(size: 38, weight: .medium))
                Image(systemName: "plus.circle.fill").font(.callout).foregroundStyle(Color(red: 0.73, green: 0.95, blue: 0.87))
            }.accessibilityHidden(true)
            Text(L.t("全家的健康记录，长期留存")).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            Text(L.t(purchased ? "高级功能已买断，感谢您的支持。" : "看懂变化，整理报表，照顾全家。"))
                .font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Palette.selected, Color(red: 0.14, green: 0.43, blue: 0.42)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
    }

    private var features: some View {
        VStack(spacing: 13) {
            feature("chart.xyaxis.line", mint, L.t("完整历史与趋势"), detail: L.t("不限记录数量，图表对比早晚和长期变化。"))
            feature("doc.text", amber, L.t("报表与导出"), detail: L.t("把记录整理成 PDF、长图或 CSV。"))
            feature("person.2.fill", blue, L.t("家人与进阶提醒"), detail: L.t("给不同家人建档，设置多个提醒和提前通知。"))
            feature("rectangle.on.rectangle", mint, L.t("桌面与锁屏小组件"), detail: L.t("选更多尺寸和样式，抬手就能看记录。"))
            feature("paintpalette.fill", amber, L.t("主题与面容锁"), detail: L.t("换喜欢的颜色，用面容 ID 保护记录。"))
        }.modifier(PremiumCardSurface())
    }

    private func feature(_ icon: String, _ tint: Color, _ title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(icon: icon, tint: tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(Palette.sub)
            }.fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }

    private var comparison: some View {
        VStack(spacing: 10) {
            if !typeSize.isAccessibilitySize {
                comparisonLine(L.t("功能"), L.t("免费版"), L.t("高级版")).font(.subheadline.bold())
                Divider()
            }
            comparisonLine(L.t("记录"), L.t("每项 5 条"), L.t("不限数量"))
            Divider()
            comparisonLine(L.t("历史"), L.t("近期记录"), L.t("全部"))
            Divider()
            comparisonLine(L.t("提醒"), L.t("一个基础提醒"), L.t("多个与提前"))
            Divider()
            comparisonLine(L.t("小组件"), L.t("默认小号"), L.t("所有样式"))
        }.modifier(PremiumCardSurface())
    }

    private func comparisonLine(_ label: String, _ free: String, _ pro: String) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).bold()
                    Text(L.t("免费版") + " · " + free).foregroundStyle(Palette.sub)
                    Text(L.t("高级版") + " · " + pro).foregroundStyle(theme.accent)
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    Text(label).frame(maxWidth: .infinity, alignment: .leading)
                    Text(free).foregroundStyle(Palette.sub).frame(maxWidth: .infinity, alignment: .leading)
                    Text(pro).foregroundStyle(theme.accent).frame(maxWidth: .infinity, alignment: .leading)
                }.accessibilityLabel(label + " · " + L.t("免费版") + " " + free + " · " + L.t("高级版") + " " + pro)
            }
        }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
    }

    private var purchasePanel: some View {
        VStack(spacing: 8) {
            if !purchased {
                Button { Task { await model.purchasePro() } } label: {
                    VStack(spacing: 2) {
                        Label(product.map { L.f("一次买断 %@", $0.displayPrice) } ?? L.t("一次买断"), systemImage: "lock.open.fill").font(.headline)
                        Text(L.t("一次买断 · 永久使用")).font(.footnote)
                    }.multilineTextAlignment(.center).padding(.vertical, 6).padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 52).foregroundStyle(theme.background)
                        .background(theme.accent, in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain).disabled(model.purchasing || product == nil)
                    .opacity(model.purchasing || product == nil ? 0.65 : 1).accessibilityIdentifier("buyPro")
            }
            Text(L.t("无订阅、无广告")).font(.footnote).foregroundStyle(Palette.sub)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { purchaseLinks }
                VStack(spacing: 2) { purchaseLinks }
            }
            if let status = model.storeStatus { Text(status).font(.footnote).foregroundStyle(Palette.sub).multilineTextAlignment(.center) }
        }.padding(.horizontal, 18).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Palette.card.shadow(.drop(color: .black.opacity(0.07), radius: 12, y: -4)))
    }

    @ViewBuilder private var purchaseLinks: some View {
        if let closeIntro {
            Button(L.t("继续用免费版"), action: closeIntro).frame(minHeight: 44)
                .accessibilityIdentifier("continueFree")
        }
        Button(L.t("恢复购买")) { Task { await model.restore() } }.frame(minHeight: 44)
            .disabled(model.purchasing).accessibilityIdentifier("restorePurchases")
        if product == nil && !purchased && model.storeStatus != nil {
            Button(L.t("重新加载商品")) { Task { await model.loadProducts() } }.frame(minHeight: 44)
                .accessibilityIdentifier("reloadProducts")
        }
    }
}
