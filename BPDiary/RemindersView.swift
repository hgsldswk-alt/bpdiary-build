import SwiftUI
import UserNotifications
struct RemindersView: View {
    @EnvironmentObject private var model: AppModel
    @State private var medication = false
    @State private var name = ""
    @State private var dose = ""
    @State private var time = Date()
    @State private var intervalDays = 1
    @State private var weekdays: Set<Int> = []
    @State private var leadMinutes = 0
    @State private var editingID: UUID?
    var body: some View {
        SheetFrame(title: L.t("提醒")) {
            Form {
                ForEach(model.data.reminders.filter { $0.personID == model.person.id }) { r in
                    Button { medication = r.medication; name = r.name; dose = r.dose; intervalDays = r.intervalDays; weekdays = r.weekdays; leadMinutes = r.leadMinutes; editingID = r.id; time = Calendar.current.date(bySettingHour: r.minute / 60, minute: r.minute % 60, second: 0, of: Date())! } label: {
                        Text((r.medication ? r.name : L.t("记录提醒")) + " · " + String(format: "%02d:%02d", r.minute / 60, r.minute % 60))
                    }.disabled(model.person.readOnly).accessibilityIdentifier("reminder-" + r.id.uuidString)
                        .swipeActions { Button(L.t("删除"), role: .destructive) { model.data.reminders.removeAll { $0.id == r.id }; model.persist() } }
                }
                if editingID != nil {
                    Button(L.t("新增提醒")) {
                        guard model.premium || model.data.reminders.isEmpty else { model.open(.paywall); return }
                        reset()
                    }.accessibilityIdentifier("newReminder")
                }
                Section(L.t("提醒设置")) {
                    Toggle(L.t("吃药提醒"), isOn: $medication)
                    if medication { TextField(L.t("药名"), text: $name).accessibilityIdentifier("medicationName"); TextField(L.t("剂量"), text: $dose) }
                    DatePicker(L.t("提醒时间"), selection: $time, displayedComponents: .hourAndMinute)
                    Picker(L.t("频率"), selection: $intervalDays) { Text(L.t("每天")).tag(1); Text(L.t("隔天")).tag(2) }
                    Picker(L.t("提前提醒"), selection: $leadMinutes) {
                        Text(L.t("关闭")).tag(0)
                        ForEach([5, 15, 30, 60], id: \.self) { minutes in
                            Text(L.f("提前 %@ 分钟", String(minutes))).tag(minutes)
                        }
                    }.accessibilityIdentifier("leadReminder")
                    ForEach(1...7, id: \.self) { day in Toggle(Calendar.current.weekdaySymbols[day - 1], isOn: Binding(get: { weekdays.contains(day) }, set: { if $0 { weekdays.insert(day) } else { weekdays.remove(day) } })) }
                    Button(L.t("保存提醒")) { Task { await save() } }
                        .buttonStyle(LargeButton(primary: true)).accessibilityIdentifier("saveReminder")
                }.disabled(model.person.readOnly)
                Text(L.t("通知不含读数。打开 App 会更新待发提醒。"))
            }
        }
    }
    private func reset() {
        editingID = nil; name = ""; dose = ""; medication = false
        time = Date(); intervalDays = 1; weekdays = []; leadMinutes = 0
    }
    private func save() async {
        let personID = model.person.id
        let old = model.data.reminders.first { $0.id == editingID && $0.personID == personID }
        guard old != nil || model.premium || model.data.reminders.isEmpty else { model.open(.paywall); return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        let draft = Reminder(id: old?.id ?? UUID(), personID: personID, medication: medication, name: name, dose: dose,
                             minute: (c.hour ?? 7) * 60 + (c.minute ?? 0), enabled: old?.enabled ?? true, intervalDays: intervalDays,
                             weekdays: weekdays, start: old?.start ?? Date(), leadMinutes: leadMinutes)
        var features: [PremiumFeature] = []
        if (intervalDays > 1 && intervalDays != old?.intervalDays) || (!weekdays.isEmpty && weekdays != old?.weekdays) {
            features.append(.advancedReminders)
        }
        if leadMinutes > 0 && leadMinutes != old?.leadMinutes { features.append(.advanceAlert) }
        let permitted = model.isolated ? true : ((try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false)
        guard permitted else { model.message = L.t("通知未开启，请到系统设置允许通知。"); return }
        let commit = {
            guard model.sheet == .reminders, model.person.id == personID else { return false }
            if let old {
                guard let index = model.data.reminders.firstIndex(where: { $0.id == old.id }) else { return false }
                model.data.reminders[index] = draft
            } else {
                guard !model.data.reminders.contains(where: { $0.id == draft.id }) else { return false }
                guard model.premium || model.data.reminders.isEmpty else { model.open(.paywall); return false }
                model.data.reminders.append(draft)
            }
            model.persist()
            reset()
            return true
        }
        model.requestPremium(features, action: commit)
    }
}
