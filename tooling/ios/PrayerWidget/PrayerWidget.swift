import SwiftUI
import WidgetKit

let appGroup = "group.com.faresaltaifi.muathalsuraihi.widgets"

struct Prayer: Decodable {
    let name: String
    let adhan: Double
    let iqama: Double
}

private struct PrayerSnapshot: Decodable {
    let prayers: [Prayer]
}

struct PrayerEntry: TimelineEntry {
    let date: Date
    let prayer: Prayer?
    let target: Date?
    let isIqama: Bool
    var previous: Prayer? = nil
    var following: Prayer? = nil

    /// How much of the wait has passed, from the previous prayer or the adhan.
    var progress: Double {
        guard let prayer = prayer, let target = target else { return 0 }
        let end = target.timeIntervalSince1970
        let start = isIqama ? prayer.adhan : previous?.adhan ?? end - 8 * 3600
        return end > start ? (date.timeIntervalSince1970 - start) / (end - start) : 0
    }
}

/// 12-hour clock with western digits, as in the app.
func clockTime(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
    let hour = (parts.hour ?? 0) % 12
    return String(format: "%d:%02d", locale: Locale(identifier: "en_US_POSIX"), hour == 0 ? 12 : hour, parts.minute ?? 0)
}

struct PrayerProvider: TimelineProvider {
    /// The star needs more entries, because its outline is drawn in each of them.
    var fine = false

    func placeholder(in context: Context) -> PrayerEntry {
        PrayerEntry(date: .now, prayer: nil, target: nil, isIqama: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        let prayers = load()
        if context.isPreview && prayers.isEmpty {
            // The gallery shows an example before the app has saved any times.
            let target = Date().addingTimeInterval(5040)
            let next = Prayer(name: "العصر", adhan: target.timeIntervalSince1970, iqama: target.timeIntervalSince1970 + 1200)
            let after = Prayer(name: "المغرب", adhan: next.adhan + 8460, iqama: next.adhan + 9060)
            completion(PrayerEntry(date: .now, prayer: next, target: target, isIqama: false, following: after))
            return
        }
        completion(entry(at: .now, prayers: prayers))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let prayers = load()
        let now = Date()
        var dates = [now]
        for prayer in prayers {
            let adhan = Date(timeIntervalSince1970: prayer.adhan)
            let iqama = Date(timeIntervalSince1970: prayer.iqama)
            if adhan > now { dates.append(adhan) }
            if iqama > now { dates.append(iqama) }
        }
        if fine {
            // Ten-minute steps for twelve hours, on top of the prayers themselves.
            let end = now.addingTimeInterval(43200)
            dates = dates.filter { $0 < end } + (1..<72).map { now.addingTimeInterval(Double($0) * 600) }
            let entries = dates.sorted().map { entry(at: $0, prayers: prayers) }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(21600))))
            return
        }
        // The snapshot holds a week; the timeline reloads hourly, so two days suffice.
        let entries = dates.sorted().prefix(24).map { entry(at: $0, prayers: prayers) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }

    private func load() -> [Prayer] {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: "prayer_widget_snapshot"),
              let snapshot = try? JSONDecoder().decode(PrayerSnapshot.self, from: data) else { return [] }
        return snapshot.prayers.sorted { $0.adhan < $1.adhan }
    }

    private func entry(at date: Date, prayers: [Prayer]) -> PrayerEntry {
        for (index, prayer) in prayers.enumerated() {
            let adhan = Date(timeIntervalSince1970: prayer.adhan)
            let iqama = Date(timeIntervalSince1970: prayer.iqama)
            let following = index + 1 < prayers.count ? prayers[index + 1] : nil
            if date < adhan { return PrayerEntry(date: date, prayer: prayer, target: adhan, isIqama: false, previous: index > 0 ? prayers[index - 1] : nil, following: following) }
            if date < iqama { return PrayerEntry(date: date, prayer: prayer, target: iqama, isIqama: true, following: following) }
        }
        return PrayerEntry(date: date, prayer: nil, target: nil, isIqama: false)
    }
}

private struct PrayerWidgetView: View {
    let entry: PrayerEntry

    private func symbol(for name: String) -> String {
        switch name {
        case "الفجر": return "sunrise.fill"
        case "الظهر": return "sun.max.fill"
        case "العصر": return "sun.haze.fill"
        case "المغرب": return "sunset.fill"
        case "العشاء": return "moon.stars.fill"
        default: return "clock"
        }
    }

    var body: some View {
        if let prayer = entry.prayer, let target = entry.target {
            HStack(spacing: 10) {
                StarRing(progress: entry.progress, color: .primary, width: 3.5)
                    .overlay(Image(systemName: symbol(for: prayer.name)).font(.system(size: 20)))
                    .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.isIqama ? "إقامة \(prayer.name)" : prayer.name)
                        .font(.system(size: 20, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(clockTime(target))
                        .font(.system(size: 28, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
            }
            .environment(\.layoutDirection, .rightToLeft)
            .accessibilityElement(children: .combine)
        } else {
            OpenAppView()
        }
    }
}

/// Shown until the app saves the prayer times.
private struct OpenAppView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("مواقيت الصلاة").font(.system(size: 17, weight: .bold))
            Text("افتح التطبيق لتحديثها").font(.system(size: 14))
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

private struct PrayerCountdownView: View {
    let entry: PrayerEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let prayer = entry.prayer, let target = entry.target, target > entry.date {
            let name = entry.isIqama ? "إقامة \(prayer.name)" : prayer.name
            if family == .accessoryCircular {
                VStack(spacing: 0) {
                    Text(name).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(timerInterval: entry.date...target, countsDown: true, showsHours: true)
                        .monospacedDigit().font(.system(size: 16, weight: .bold)).lineLimit(1).minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .leftToRight)
                        .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                }
                .padding(.horizontal, 4)
            } else {
                VStack(spacing: 0) {
                    Text("باقي على \(name)")
                        .font(.system(size: 18, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        .environment(\.layoutDirection, .rightToLeft)
                    Text(timerInterval: entry.date...target, countsDown: true, showsHours: true)
                        .monospacedDigit().font(.system(size: 32, weight: .bold)).lineLimit(1).minimumScaleFactor(0.55)
                        .multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .leftToRight)
                        .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
        } else {
            OpenAppView()
        }
    }
}

private struct DuaEntry: TimelineEntry {
    let date: Date
    let text: String
    let source: String
}

private struct DuaProvider: TimelineProvider {
    // Quranic excerpts, verified against quran.ksu.edu.sa.
    private let duas = [
        ("رَبِّ زِدْنِي عِلْمًا", "طه: 114 • مقتطف"),
        ("رَبِّ اشْرَحْ لِي صَدْرِي", "طه: 25 • مقتطف"),
        ("رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ", "نوح: 28 • مقتطف"),
        ("رَبَّنَا تَقَبَّلْ مِنَّا", "البقرة: 127 • مقتطف"),
        ("رَبِّ اغْفِرْ وَارْحَمْ", "المؤمنون: 118 • مقتطف"),
        ("رَبَّنَا لَا تُزِغْ قُلُوبَنَا", "آل عمران: 8 • مقتطف"),
        ("رَبِّ لَا تَذَرْنِي فَرْدًا", "الأنبياء: 89 • مقتطف"),
        ("وَاجْعَلْنَا لِلْمُتَّقِينَ إِمَامًا", "الفرقان: 74 • مقتطف"),
    ]
    private func makeEntry(_ date: Date) -> DuaEntry {
        let hour = Int(date.timeIntervalSince1970 / 3600)
        let index = ((hour % duas.count) + duas.count) % duas.count
        return DuaEntry(date: date, text: duas[index].0, source: duas[index].1)
    }
    func placeholder(in context: Context) -> DuaEntry { makeEntry(.now) }
    func getSnapshot(in context: Context, completion: @escaping (DuaEntry) -> Void) {
        completion(makeEntry(.now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DuaEntry>) -> Void) {
        let now = Date()
        let nextHour = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 3600) + 1) * 3600)
        let entries = [makeEntry(now)] + (0..<24).map { makeEntry(nextHour.addingTimeInterval(Double($0) * 3600)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

private struct DuaWidgetView: View {
    let entry: DuaEntry
    var body: some View {
        VStack(alignment: .center, spacing: 2) {
            Text(entry.text).font(.system(size: 20, weight: .semibold))
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.65)
            Text(entry.source).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

private struct HijriEntry: TimelineEntry { let date: Date }
private struct HijriProvider: TimelineProvider {
    func placeholder(in context: Context) -> HijriEntry { HijriEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (HijriEntry) -> Void) { completion(HijriEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HijriEntry>) -> Void) {
        let now = Date()
        let next = Calendar.current.startOfDay(for: now).addingTimeInterval(86400)
        completion(Timeline(entries: [HijriEntry(date: now)], policy: .after(next)))
    }
}

private struct HijriWidgetView: View {
    let entry: HijriEntry
    @Environment(\.widgetFamily) private var family
    private var day: String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = Locale(identifier: "ar_SA@numbers=latn"); f.dateFormat = "d"
        return f.string(from: entry.date)
    }
    private var month: String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = Locale(identifier: "ar_SA@numbers=latn"); f.dateFormat = "MMM"
        return f.string(from: entry.date)
    }
    var body: some View {
        if family == .accessoryInline {
            Text("\(day) \(month)")
        } else {
            VStack(spacing: 0) {
                Text(day).font(.system(size: 25, weight: .bold))
                Text(month).font(.system(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.5)
            }
        }
    }
}

struct PrayerWidget: Widget {
    let kind = "PrayerWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider(fine: true)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                PrayerWidgetView(entry: entry).widgetURL(prayerPage).containerBackground(.fill.tertiary, for: .widget)
            } else { PrayerWidgetView(entry: entry).widgetURL(prayerPage) }
        }.configurationDisplayName("الصلاة القادمة").description("وقت الأذان والإقامة")
            .supportedFamilies([.accessoryRectangular])
    }
}

struct HijriWidget: Widget {
    let kind = "HijriWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HijriProvider()) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                HijriWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { HijriWidgetView(entry: entry) }
        }.configurationDisplayName("التاريخ الهجري").description("تاريخ أم القرى")
            .supportedFamilies([.accessoryCircular, .accessoryInline])
    }
}

struct PrayerCountdownWidget: Widget {
    let kind = "PrayerCountdownWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider()) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                PrayerCountdownView(entry: entry).widgetURL(prayerPage).containerBackground(.fill.tertiary, for: .widget)
            } else { PrayerCountdownView(entry: entry).widgetURL(prayerPage) }
        }.configurationDisplayName("الصلاة القادمة - الوقت الكبير")
            .description("الوقت المتبقي للأذان أو الإقامة")
            .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    }
}

struct DuaWidget: Widget {
    let kind = "DuaWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DuaProvider()) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                DuaWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { DuaWidgetView(entry: entry) }
        }.configurationDisplayName("دعاء متجدد").description("أدعية قصيرة من القرآن الكريم")
            .supportedFamilies([.accessoryRectangular])
    }
}

// The complete wording is kept in each entry, including longer selections.
private enum RotatingContent {
    case supplications, remembrance, verses

    var items: [(String, String)] {
        switch self {
        case .supplications:
            return [
                ("اللهم اغفر لي، وارحمني، واهدني، وعافني، وارزقني", "صحيح مسلم"),
                ("اللهم إني أسألك الهدى، والتقى، والعفاف، والغنى", "صحيح مسلم"),
                ("يا مقلب القلوب، ثبت قلبي على دينك", "الترمذي"),
                ("اللهم إنك عفو تحب العفو، فاعف عني", "الترمذي"),
                ("اللهم أعني على ذكرك، وشكرك، وحسن عبادتك", "أبو داود والنسائي"),
                ("اللهم إني أسألك العفو والعافية في الدنيا والآخرة", "أبو داود وابن ماجه • جزء من دعاء"),
                ("اللهم إني أعوذ بك من الهم والحزن، والعجز والكسل، والجبن والبخل، وضَلَع الدَّين وغَلَبة الرجال", "صحيح البخاري")
            ]
        case .remembrance:
            return [
                ("سبحان الله وبحمده", "متفق عليه"),
                ("سبحان الله العظيم", "متفق عليه"),
                ("لا حول ولا قوة إلا بالله", "متفق عليه"),
                ("أستغفر الله وأتوب إليه", "صحيح البخاري"),
                ("اللهم صلِّ على محمد", "الصلاة على النبي ﷺ")
            ]
        case .verses:
            return [
                ("إِنَّ مَعَ الْعُسْرِ يُسْرًا", "الشرح: 6"),
                ("وَاللَّهُ خَيْرُ الرَّازِقِينَ", "الجمعة: 11 • مقتطف"),
                ("وَهُوَ مَعَكُمْ أَيْنَ مَا كُنْتُمْ", "الحديد: 4 • مقتطف"),
                ("وَكَانَ اللَّهُ غَفُورًا رَحِيمًا", "النساء: 96 • مقتطف")
            ]
        }
    }
}

private struct SelectedContentProvider: TimelineProvider {
    let content: RotatingContent
    private func entry(_ date: Date) -> DuaEntry {
        let items = content.items
        let hour = Int(date.timeIntervalSince1970 / 3600)
        let item = items[((hour % items.count) + items.count) % items.count]
        return DuaEntry(date: date, text: item.0, source: item.1)
    }
    func placeholder(in context: Context) -> DuaEntry { entry(.now) }
    func getSnapshot(in context: Context, completion: @escaping (DuaEntry) -> Void) {
        completion(entry(.now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DuaEntry>) -> Void) {
        let now = Date()
        let nextHour = Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 3600) + 1) * 3600)
        let entries = [entry(now)] + (0..<24).map { entry(nextHour.addingTimeInterval(Double($0) * 3600)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

private struct SelectedContentView: View {
    let entry: DuaEntry
    var body: some View {
        VStack(spacing: 1) {
            Text(entry.text)
                .font(.system(size: entry.text.count > 55 ? 15 : 19, weight: .semibold))
                .multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.55)
            Text(entry.source).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.7)
        }.environment(\.layoutDirection, .rightToLeft)
    }
}

struct SelectedDuaWidget: Widget {
    let kind = "SelectedDuaWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .supplications)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                SelectedContentView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { SelectedContentView(entry: entry) }
        }.configurationDisplayName("أدعية مختارة").description("أدعية نبوية متجددة")
            .supportedFamilies([.accessoryRectangular])
    }
}

struct DhikrWidget: Widget {
    let kind = "DhikrWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .remembrance)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                SelectedContentView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { SelectedContentView(entry: entry) }
        }.configurationDisplayName("أذكار قصيرة").description("أذكار مختارة متجددة")
            .supportedFamilies([.accessoryRectangular])
    }
}

struct VerseWidget: Widget {
    let kind = "VerseWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .verses)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                SelectedContentView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { SelectedContentView(entry: entry) }
        }.configurationDisplayName("آيات قرآنية").description("آيات ومقتطفات قرآنية مختارة")
            .supportedFamilies([.accessoryRectangular])
    }
}

private struct PrayerProgressView: View {
    let entry: PrayerEntry
    var body: some View {
        if let prayer = entry.prayer, let target = entry.target, target > entry.date {
            VStack(spacing: 1) {
                HStack(spacing: 3) {
                    Text(prayer.name).font(.system(size: 19, weight: .bold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(timerInterval: entry.date...target, countsDown: true, showsHours: true)
                        .monospacedDigit().font(.system(size: 21, weight: .bold))
                        .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.65)
                        .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                        .environment(\.layoutDirection, .leftToRight)
                }
                if entry.isIqama {
                    ProgressView(timerInterval: Date(timeIntervalSince1970: prayer.adhan)...target, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                } else {
                    if let previous = entry.previous, previous.adhan < target.timeIntervalSince1970 {
                        ProgressView(timerInterval: Date(timeIntervalSince1970: previous.adhan)...target, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    }
                }
                Text("\(entry.isIqama ? "الإقامة" : "الأذان") \(clockTime(target))")
                    .font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }.environment(\.layoutDirection, .rightToLeft)
        } else { OpenAppView() }
    }
}

struct PrayerProgressWidget: Widget {
    let kind = "PrayerProgressWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider()) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                PrayerProgressView(entry: entry).widgetURL(prayerPage).containerBackground(.fill.tertiary, for: .widget)
            } else { PrayerProgressView(entry: entry).widgetURL(prayerPage) }
        }.configurationDisplayName("الصلاة السابقة والقادمة").description("شريط للوقت المتبقي والأذان والإقامة")
            .supportedFamilies([.accessoryRectangular])
    }
}

private struct PrayerTimesView: View {
    let entry: PrayerEntry
    var body: some View {
        if let prayer = entry.prayer {
            VStack(spacing: 1) {
                Text(prayer.name).font(.system(size: 17, weight: .bold)).lineLimit(1)
                HStack {
                    VStack {
                        Text("الأذان").font(.system(size: 13))
                        Text(clockTime(Date(timeIntervalSince1970: prayer.adhan)))
                            .font(.system(size: 22, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    Spacer(minLength: 2)
                    VStack {
                        Text("الإقامة").font(.system(size: 13))
                        Text(clockTime(Date(timeIntervalSince1970: prayer.iqama)))
                            .font(.system(size: 22, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            }.environment(\.layoutDirection, .rightToLeft)
        } else { OpenAppView() }
    }
}

struct PrayerTimesWidget: Widget {
    let kind = "PrayerTimesWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider()) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                PrayerTimesView(entry: entry).widgetURL(prayerPage).containerBackground(.fill.tertiary, for: .widget)
            } else { PrayerTimesView(entry: entry).widgetURL(prayerPage) }
        }.configurationDisplayName("الأذان والإقامة").description("وقت الأذان والإقامة التقريبي")
            .supportedFamilies([.accessoryRectangular])
    }
}

struct LockScreenWidgets: WidgetBundle {
    var body: some Widget {
        PrayerWidget(); HijriWidget(); PrayerCountdownWidget(); DuaWidget()
        SelectedDuaWidget(); DhikrWidget(); VerseWidget(); PrayerProgressWidget(); PrayerTimesWidget()
    }
}

// One bundle takes ten widgets at most.
@main struct PrayerWidgets: WidgetBundle {
    var body: some Widget {
        StarWidgets().body
        LockScreenWidgets().body
    }
}
