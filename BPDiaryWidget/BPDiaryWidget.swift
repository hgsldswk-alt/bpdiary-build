import SwiftUI
import WidgetKit

struct DiaryEntry: TimelineEntry { var date: Date; var data: AppData? }
struct DiaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> DiaryEntry { DiaryEntry(date: Date(), data: nil) }
    func getSnapshot(in context: Context, completion: @escaping (DiaryEntry) -> Void) {
        completion(DiaryEntry(date: Date(), data: try? Store.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DiaryEntry>) -> Void) {
        let now = Date()
        let data = try? Store.load()
        var entries = [DiaryEntry(date: now, data: data)]
        let refresh = now.addingTimeInterval(900)
        if let end = data?.entitlement.trialEnd, end > now, end < refresh {
            entries.append(DiaryEntry(date: end, data: data))
        }
        completion(Timeline(entries: entries, policy: .after(refresh)))
    }
}

struct DiaryWidgetView: View {
    let entry: DiaryEntry
    @Environment(\.widgetFamily) private var family
    private var style: DiaryWidgetStyle {
        switch family {
        case .systemMedium: return .medium
        case .systemLarge: return .large
        case .accessoryRectangular: return .rectangular
        case .accessoryCircular: return .circular
        case .accessoryInline: return .inline
        default: return .small
        }
    }
    private var available: Bool { style == .small || entry.data?.entitlement.hasPro(at: entry.date) == true }
    var body: some View {
        Group {
            if available {
                DiaryWidgetContent(style: style, data: entry.data ?? AppData(), date: entry.date)
            } else if style == .circular {
                Image(systemName: "lock.fill").accessibilityLabel(L.t("解锁高级版"))
            } else {
                Label(L.t("解锁高级版"), systemImage: "lock.fill").font(.caption)
            }
        }
        .privacySensitive()
        .containerBackground(for: .widget) { Color(red: 0.95, green: 0.96, blue: 0.94) }
        .widgetURL(URL(string: available ? "bpdiary://entry" : "bpdiary://widgets/" + style.rawValue))
    }
}

@main struct BPDiaryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BPDiaryWidget", provider: DiaryProvider()) { DiaryWidgetView(entry: $0) }
            .configurationDisplayName(L.t("血压记录本")).description(L.t("本机主人的最近记录与早晚状态"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
