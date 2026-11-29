import SwiftUI

enum DiaryWidgetStyle: String, CaseIterable {
    case small, medium, large, rectangular, circular, inline

    var title: String {
        switch self {
        case .small: return L.t("桌面小号")
        case .medium: return L.t("桌面中号")
        case .large: return L.t("桌面大号")
        case .rectangular: return L.t("锁屏矩形")
        case .circular: return L.t("锁屏圆形")
        case .inline: return L.t("锁屏行内")
        }
    }
}

struct DiaryWidgetContent: View {
    let style: DiaryWidgetStyle
    let data: AppData
    let date: Date
    private var owner: Person? { data.persons.first { $0.isOwner } }
    private var rows: [BPReading] {
        let cutoff = HealthCore.rangeStart(days: Entitlement.freeHistoryDays, now: date)
        return data.readings.filter {
            $0.personID == owner?.id && $0.date <= date &&
                (data.entitlement.hasPro(at: date) || $0.date >= cutoff || data.grandfatheredReadingIDs.contains($0.id))
        }
    }

    var body: some View {
        let readings = rows
        let recent = HealthCore.sessions(readings).last
        let pressure = recent.map { "\($0.systolic)/\($0.diastolic)" } ?? "—"
        switch style {
        case .inline:
            Text(L.t("血压") + " " + pressure)
        case .circular:
            VStack(spacing: 2) {
                Image(systemName: "heart.fill").font(.caption2)
                Text(pressure).font(.system(.caption2, design: .rounded).bold()).minimumScaleFactor(0.65).lineLimit(1)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .rectangular, .small, .medium, .large:
            VStack(alignment: .leading, spacing: 6) {
                Label(owner?.name ?? L.t("血压记录本"), systemImage: "heart").font(.subheadline).lineLimit(1)
                Text(pressure).font(.system(.title, design: .rounded).bold()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                if style == .medium || style == .large {
                    ForEach([TimeBand.morning, .evening], id: \.self) { band in
                        let recorded = readings.contains { Calendar.current.isDate($0.date, inSameDayAs: date) && HealthCore.band($0.date) == band }
                        Text(L.band(band) + " · " + L.t(recorded ? "已记录" : "未记录")).font(.caption)
                    }
                }
                if style == .large {
                    let average = HealthCore.statistics(readings, from: HealthCore.rangeStart(days: 7, now: date), guideline: data.settings.guideline).average
                    Text(L.t("近 7 天") + " · " + L.pair(average)).font(.caption)
                    ForEach(Array(readings.sorted { $0.date > $1.date }.prefix(3))) { row in
                        Text(L.day(row.date) + " · " + "\(row.systolic)/\(row.diastolic)").font(.caption).lineLimit(1)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
