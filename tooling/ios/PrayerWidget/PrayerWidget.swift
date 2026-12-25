import SwiftUI
import WidgetKit

let appGroup = "group.com.faresaltaifi.muathalsuraihi.widgets"

struct Prayer: Decodable {
    let name: String
    let adhan: Double
    let iqama: Double

    /// It ends the time of fajr, and has no adhan or iqama.
    var isSunrise: Bool { name == "الشروق" }
    var label: String { isSunrise ? "نهاية وقت الفجر" : "الأذان" }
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
    /// Set only while a new entry follows each minute, or each ten minutes, so
    /// that words never grow old; otherwise the running timer is shown.
    var minutes: Int? = nil
    var hours: Int? = nil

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
    /// For widgets that write the minutes left in words.
    var words = false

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
            completion(PrayerEntry(date: .now, prayer: next, target: target, isIqama: false, following: after, hours: 1))
            return
        }
        completion(entry(at: .now, prayers: prayers, minutesEnd: .distantFuture, stepsEnd: .distantFuture))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let prayers = load()
        let now = Date()
        // Every ten minutes for the star, and every minute near a prayer for the
        // words. The timeline reloads long before either of them ends.
        let stepsEnd = now.addingTimeInterval(43200)
        let minutesEnd = now.addingTimeInterval(14400)
        var dates: [Date] = []
        for prayer in prayers {
            let adhan = Date(timeIntervalSince1970: prayer.adhan)
            let iqama = Date(timeIntervalSince1970: prayer.iqama)
            dates += [adhan, iqama].filter { $0 > now }
        }
        dates = Array(dates.sorted().prefix(24))
        dates += (0...72).map { now.addingTimeInterval(Double($0) * 600) }
        if words {
            dates.append(minutesEnd)
            for prayer in prayers {
                dates += minutes(to: prayer.adhan, from: prayer.adhan - 3600).filter { $0 > now && $0 < minutesEnd }
                dates += minutes(to: prayer.iqama, from: prayer.adhan).filter { $0 > now && $0 < minutesEnd }
            }
        }
        let entries = Set(dates).sorted().map {
            entry(at: $0, prayers: prayers, minutesEnd: words ? minutesEnd : now, stepsEnd: stepsEnd)
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(words ? 7200 : 21600))))
    }

    /// The moments when one minute less is left, within the last hour.
    private func minutes(to target: Double, from start: Double) -> [Date] {
        (1...60).map { target - Double($0) * 60 }.filter { $0 >= start }.map { Date(timeIntervalSince1970: $0) }
    }

    private func load() -> [Prayer] {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: "prayer_widget_snapshot"),
              let snapshot = try? JSONDecoder().decode(PrayerSnapshot.self, from: data) else { return [] }
        return snapshot.prayers.sorted { $0.adhan < $1.adhan }
    }

    private func entry(at date: Date, prayers: [Prayer], minutesEnd: Date, stepsEnd: Date) -> PrayerEntry {
        for (index, prayer) in prayers.enumerated() {
            let isIqama = date.timeIntervalSince1970 >= prayer.adhan
            let end = isIqama ? prayer.iqama : prayer.adhan
            let left = end - date.timeIntervalSince1970
            if left <= 0 { continue }
            return PrayerEntry(
                date: date, prayer: prayer, target: Date(timeIntervalSince1970: end), isIqama: isIqama,
                previous: !isIqama && index > 0 ? prayers[index - 1] : nil,
                following: index + 1 < prayers.count ? prayers[index + 1] : nil,
                // Rounded up, so that it agrees with the clock above it.
                minutes: left <= 3600 && date < minutesEnd ? Int((left / 60).rounded(.up)) : nil,
                hours: date < stepsEnd ? max(1, Int((left / 3600).rounded())) : nil)
        }
        return PrayerEntry(date: date, prayer: nil, target: nil, isIqama: false)
    }
}

private struct PrayerWidgetView: View {
    let entry: PrayerEntry

    private func symbol(for name: String) -> String {
        switch name {
        case "الفجر", "الشروق": return "sunrise.fill"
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
                    AmiriLine(text: entry.isIqama ? "إقامة \(prayer.name)" : prayer.name, size: 18)
                    Text(entry.isIqama ? "الساعة" : prayer.label).font(Face.medium(11)).opacity(0.85)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(clockTime(target)).font(Face.bold(24)).lineLimit(1).minimumScaleFactor(0.6)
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
        VStack(spacing: 2) {
            AmiriLine(text: "مواقيت الصلاة", size: 19)
            SourceLine(text: "افتح التطبيق لتحديثها")
        }
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityElement(children: .combine)
    }
}

/// Runs by itself, with western digits.
private func timer(_ entry: PrayerEntry, _ target: Date) -> Text {
    Text(timerInterval: entry.date...target, countsDown: true, showsHours: true)
}

private struct PrayerCountdownView: View {
    let entry: PrayerEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let prayer = entry.prayer, let target = entry.target, target > entry.date {
            if family == .accessoryCircular {
                star(name: entry.isIqama ? "الإقامة" : prayer.name, target: target)
            } else {
                VStack(spacing: 0) {
                    AmiriLine(text: "باقي على \(entry.isIqama ? "إقامة " : "")\(prayer.name)", size: 16)
                    Group {
                        if let minutes = entry.minutes { Text(Count.minutes(minutes)) } else { timer(entry, target) }
                    }
                    .font(Face.bold(25)).lineLimit(1).minimumScaleFactor(0.55)
                    .multilineTextAlignment(.center)
                    StarBar(progress: entry.progress).padding(.horizontal, 8)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                .accessibilityElement(children: .combine)
            }
        } else if family == .accessoryCircular {
            StarRing(progress: 0, color: .primary, width: 3.5)
                .overlay(Image(systemName: "clock").font(.system(size: 20)))
        } else {
            OpenAppView()
        }
    }

    @ViewBuilder private func star(name: String, target: Date) -> some View {
        if let minutes = entry.minutes {
            StarValue(title: name, value: Count.value(minutes, Count.minute), unit: Count.unit(minutes, Count.minute), progress: entry.progress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("باقي على \(name) \(Count.minutes(minutes))")
        } else if let hours = entry.hours {
            StarValue(title: name, value: Count.value(hours, Count.hour), unit: Count.unit(hours, Count.hour), progress: entry.progress)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("باقي على \(name) \(Count.hours(hours))")
        } else {
            ZStack {
                StarRing(progress: entry.progress, color: .primary, width: 3.5)
                VStack(spacing: 0) {
                    Text("باقي").font(Face.bold(11))
                    timer(entry, target).font(Face.bold(13)).lineLimit(1).minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center)
                }
                .frame(width: 42)
            }
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .accessibilityElement(children: .combine)
        }
    }
}

private struct DuaEntry: TimelineEntry {
    let date: Date
    let text: String
    let source: String
}

/// A verse, a supplication or a dhikr above its source.
private struct WordsView: View {
    let entry: DuaEntry
    var quran = false

    var body: some View {
        VStack(spacing: 1) {
            AmiriBlock(text: quran ? "﴿\u{00A0}\(entry.text)\u{00A0}﴾" : entry.text, lead: quran ? 1.6 : 1.4, most: quran ? 1 : 4)
            SourceLine(text: entry.source)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.text). \(entry.source)")
    }
}

/// The day and the month that the app worked out, which follow the announced
/// months. Without them the widget keeps to the printed calendar.
private struct HijriSnapshot: Decodable {
    let dates: [String: [Int]]?

    static func parts(of date: Date) -> (day: Int, month: Int) {
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = .current
        let on = civil.dateComponents([.year, .month, .day], from: date)
        let key = String(format: "%04d-%02d-%02d", locale: Locale(identifier: "en_US_POSIX"),
                         on.year ?? 0, on.month ?? 0, on.day ?? 0)
        if let data = UserDefaults(suiteName: appGroup)?.data(forKey: "prayer_widget_snapshot"),
           let saved = (try? JSONDecoder().decode(HijriSnapshot.self, from: data))?.dates?[key],
           saved.count == 2, (1...30).contains(saved[0]), (1...12).contains(saved[1]) {
            return (saved[0], saved[1])
        }
        let printed = Calendar(identifier: .islamicUmmAlQura).dateComponents([.month, .day], from: date)
        return (printed.day ?? 1, printed.month ?? 1)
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
    private var parts: (day: Int, month: Int) { HijriSnapshot.parts(of: entry.date) }
    private var day: String { String(parts.day) }
    private var month: String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = Locale(identifier: "ar_SA@numbers=latn")
        let names = f.shortMonthSymbols ?? []
        return names.indices.contains(parts.month - 1) ? names[parts.month - 1] : ""
    }
    var body: some View {
        if family == .accessoryInline {
            Text("\(day) \(month)")
        } else {
            ZStack {
                StarRing(progress: 1, color: .primary, width: 3.5)
                VStack(spacing: 0) {
                    Text(day).font(Face.bold(22))
                    // «جمادى الأولى» takes a line for each word.
                    Text(month.replacingOccurrences(of: " ", with: "\n"))
                        .font(Face.bold(month.contains(" ") ? 9.5 : 12))
                        .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
                }
                .frame(width: 42)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(day) \(month)")
        }
    }
}

struct PrayerWidget: Widget {
    let kind = "PrayerWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider()) { entry in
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
        StaticConfiguration(kind: kind, provider: PrayerProvider(words: true)) { entry in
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
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .quranSupplications)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                WordsView(entry: entry, quran: true).containerBackground(.fill.tertiary, for: .widget)
            } else { WordsView(entry: entry, quran: true) }
        }.configurationDisplayName("دعاء متجدد").description("أدعية قصيرة من القرآن الكريم")
            .supportedFamilies([.accessoryRectangular])
    }
}

// The complete wording is kept in each entry, including longer selections.
// Verses are copied from the Mushaf text of the app; a test compares them.
private enum RotatingContent {
    case quranSupplications, supplications, remembrance, verses

    var items: [(String, String)] {
        switch self {
        case .quranSupplications:
            return [
                ("رَبِّ زِدْنِى عِلْمًا", "طه: 114 • مقتطف"),
                ("رَبِّ ٱشْرَحْ لِى صَدْرِى", "طه: 25 • مقتطف"),
                ("رَبِّ ٱغْفِرْ لِى وَلِوَٰلِدَىَّ", "نوح: 28 • مقتطف"),
                ("رَبَّنَا تَقَبَّلْ مِنَّآ", "البقرة: 127 • مقتطف"),
                ("رَبِّ ٱغْفِرْ وَٱرْحَمْ", "المؤمنون: 118 • مقتطف"),
                ("رَبَّنَا لَا تُزِغْ قُلُوبَنَا", "آل عمران: 8 • مقتطف"),
                ("رَبِّ لَا تَذَرْنِى فَرْدًا", "الأنبياء: 89 • مقتطف"),
                ("وَٱجْعَلْنَا لِلْمُتَّقِينَ إِمَامًا", "الفرقان: 74 • مقتطف"),
                ("رَبَّنَآ ءَاتِنَا فِى ٱلدُّنْيَا حَسَنَةً وَفِى ٱلْـَٔاخِرَةِ حَسَنَةً وَقِنَا عَذَابَ ٱلنَّارِ", "البقرة: 201 • مقتطف"),
                ("رَبَّنَآ إِنَّنَآ ءَامَنَّا فَٱغْفِرْ لَنَا ذُنُوبَنَا", "آل عمران: 16 • مقتطف"),
                ("رَبَّنَا ٱغْفِرْ لَنَا ذُنُوبَنَا وَإِسْرَافَنَا فِىٓ أَمْرِنَا", "آل عمران: 147 • مقتطف"),
                ("رَبَّنَا لَا تُؤَاخِذْنَآ إِن نَّسِينَآ أَوْ أَخْطَأْنَا", "البقرة: 286 • مقتطف"),
                ("رَبَّنَآ أَفْرِغْ عَلَيْنَا صَبْرًا", "البقرة: 250 • مقتطف"),
                ("وَٱعْفُ عَنَّا وَٱغْفِرْ لَنَا وَٱرْحَمْنَآ", "البقرة: 286 • مقتطف"),
                ("رَبِّ هَبْ لِى مِن لَّدُنكَ ذُرِّيَّةً طَيِّبَةً", "آل عمران: 38 • مقتطف"),
                ("رَبِّ ٱجْعَلْنِى مُقِيمَ ٱلصَّلَوٰةِ وَمِن ذُرِّيَّتِى", "إبراهيم: 40 • مقتطف"),
                ("رَبَّنَا ٱغْفِرْ لِى وَلِوَٰلِدَىَّ وَلِلْمُؤْمِنِينَ", "إبراهيم: 41 • مقتطف"),
                ("رَبِّ ٱرْحَمْهُمَا كَمَا رَبَّيَانِى صَغِيرًا", "الإسراء: 24 • مقتطف"),
                ("رَبَّنَآ ءَاتِنَا مِن لَّدُنكَ رَحْمَةً وَهَيِّئْ لَنَا مِنْ أَمْرِنَا رَشَدًا", "الكهف: 10 • مقتطف"),
                ("وَيَسِّرْ لِىٓ أَمْرِى", "طه: 26"),
                ("لَآ إِلَـٰهَ إِلَّآ أَنتَ سُبْحَـٰنَكَ إِنِّى كُنتُ مِنَ ٱلظَّـٰلِمِينَ", "الأنبياء: 87 • مقتطف"),
                ("رَبَّنَآ ءَامَنَّا فَٱغْفِرْ لَنَا وَٱرْحَمْنَا", "المؤمنون: 109 • مقتطف"),
                ("رَبَّنَا ٱصْرِفْ عَنَّا عَذَابَ جَهَنَّمَ", "الفرقان: 65 • مقتطف"),
                ("رَبَّنَا هَبْ لَنَا مِنْ أَزْوَٰجِنَا وَذُرِّيَّـٰتِنَا قُرَّةَ أَعْيُنٍ", "الفرقان: 74 • مقتطف"),
                ("رَبِّ هَبْ لِى حُكْمًا وَأَلْحِقْنِى بِٱلصَّـٰلِحِينَ", "الشعراء: 83"),
                ("رَبِّ أَوْزِعْنِىٓ أَنْ أَشْكُرَ نِعْمَتَكَ", "النمل: 19 • مقتطف"),
                ("رَبِّ إِنِّى ظَلَمْتُ نَفْسِى فَٱغْفِرْ لِى", "القصص: 16 • مقتطف"),
                ("رَبِّ إِنِّى لِمَآ أَنزَلْتَ إِلَىَّ مِنْ خَيْرٍ فَقِيرٌ", "القصص: 24 • مقتطف"),
                ("رَبَّنَا عَلَيْكَ تَوَكَّلْنَا وَإِلَيْكَ أَنَبْنَا", "الممتحنة: 4 • مقتطف"),
                ("رَبَّنَآ أَتْمِمْ لَنَا نُورَنَا وَٱغْفِرْ لَنَآ", "التحريم: 8 • مقتطف")
            ]
        case .supplications:
            return [
                ("اللهم اغفر لي، وارحمني، واهدني، وعافني، وارزقني", "صحيح مسلم"),
                ("اللهم إني أسألك الهدى، والتقى، والعفاف، والغنى", "صحيح مسلم"),
                ("يا مقلب القلوب، ثبت قلبي على دينك", "الترمذي"),
                ("اللهم إنك عفو تحب العفو، فاعف عني", "الترمذي"),
                ("اللهم أعني على ذكرك، وشكرك، وحسن عبادتك", "أبو داود والنسائي"),
                ("اللهم إني أسألك العفو والعافية في الدنيا والآخرة", "أبو داود وابن ماجه • جزء من دعاء"),
                ("اللهم إني أعوذ بك من الهم والحزن، والعجز والكسل، والجبن والبخل، وضَلَع الدَّين وغَلَبة الرجال", "صحيح البخاري"),
                ("اللهم إني أسألك علمًا نافعًا، ورزقًا طيبًا، وعملًا متقبلًا", "ابن ماجه"),
                ("اللهم أصلح لي ديني الذي هو عصمة أمري", "صحيح مسلم • جزء من دعاء"),
                ("اللهم إني أعوذ بك من زوال نعمتك، وتحوّل عافيتك", "صحيح مسلم • جزء من دعاء"),
                ("اللهم اغفر لي ذنبي كله، دِقّه وجِلّه، وأوله وآخره", "صحيح مسلم • جزء من دعاء"),
                ("يا حي يا قيوم برحمتك أستغيث", "الترمذي"),
                ("اللهم مصرّف القلوب، صرّف قلوبنا على طاعتك", "صحيح مسلم"),
                ("اللهم إني أعوذ بك من علم لا ينفع، ومن قلب لا يخشع", "صحيح مسلم • جزء من دعاء"),
                ("اللهم اهدني وسددني", "صحيح مسلم"),
                ("اللهم آتِ نفسي تقواها، وزكّها أنت خير من زكّاها", "صحيح مسلم • جزء من دعاء"),
                ("اللهم إني ظلمت نفسي ظلمًا كثيرًا، ولا يغفر الذنوب إلا أنت", "متفق عليه • جزء من دعاء"),
                ("اللهم اكفني بحلالك عن حرامك، وأغنني بفضلك عمن سواك", "الترمذي"),
                ("لا إله إلا الله العظيم الحليم", "متفق عليه • جزء من دعاء"),
                ("اللهم لا سهل إلا ما جعلته سهلًا", "ابن حبان • جزء من دعاء"),
                ("اللهم رحمتك أرجو، فلا تكلني إلى نفسي طرفة عين", "أبو داود • جزء من دعاء"),
                ("اللهم انفعني بما علمتني، وعلمني ما ينفعني", "الترمذي وابن ماجه • جزء من دعاء"),
                ("اللهم إني أسألك الجنة، وأعوذ بك من النار", "أبو داود"),
                ("اللهم إني أسألك من الخير كله، عاجله وآجله", "ابن ماجه • جزء من دعاء"),
                ("اللهم عافني في بدني، اللهم عافني في سمعي", "أبو داود • جزء من دعاء"),
                ("اللهم أحسن عاقبتنا في الأمور كلها", "أحمد • جزء من دعاء"),
                ("اللهم حاسبني حسابًا يسيرًا", "أحمد"),
                ("اللهم إني أعوذ برضاك من سخطك", "صحيح مسلم • جزء من دعاء"),
                ("رب اغفر لي وتب عليّ، إنك أنت التواب الرحيم", "أبو داود"),
                ("اللهم حبّب إلينا الإيمان، وزيّنه في قلوبنا", "أحمد • جزء من دعاء")
            ]
        case .remembrance:
            return [
                ("سبحان الله وبحمده", "متفق عليه"),
                ("سبحان الله العظيم", "متفق عليه"),
                ("لا حول ولا قوة إلا بالله", "متفق عليه"),
                ("أستغفر الله وأتوب إليه", "صحيح البخاري"),
                ("اللهم صلِّ على محمد", "الصلاة على النبي ﷺ"),
                ("سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر", "صحيح مسلم"),
                ("لا إله إلا الله وحده لا شريك له", "متفق عليه • جزء من ذكر"),
                ("سبحان الله وبحمده، عدد خلقه، ورضا نفسه، وزنة عرشه، ومداد كلماته", "صحيح مسلم"),
                ("الحمد لله حمدًا كثيرًا طيبًا مباركًا فيه", "صحيح البخاري • جزء من ذكر"),
                ("رضيت بالله ربًّا، وبمحمد رسولًا، وبالإسلام دينًا", "صحيح مسلم"),
                ("سبوح قدوس، رب الملائكة والروح", "صحيح مسلم"),
                ("الله أكبر كبيرًا، والحمد لله كثيرًا", "صحيح مسلم • جزء من ذكر"),
                ("لا إله إلا الله", "متفق عليه"),
                ("اللهم صلِّ وسلم على نبينا محمد", "الصلاة على النبي ﷺ"),
                ("سبحان الله وبحمده، سبحان الله العظيم", "متفق عليه")
            ]
        case .verses:
            return [
                ("إِنَّ مَعَ ٱلْعُسْرِ يُسْرًا", "الشرح: 6"),
                ("وَٱللَّهُ خَيْرُ ٱلرَّٰزِقِينَ", "الجمعة: 11 • مقتطف"),
                ("وَهُوَ مَعَكُمْ أَيْنَ مَا كُنتُمْ", "الحديد: 4 • مقتطف"),
                ("وَكَانَ ٱللَّهُ غَفُورًا رَّحِيمًا", "النساء: 96 • مقتطف"),
                ("فَإِنَّ مَعَ ٱلْعُسْرِ يُسْرًا", "الشرح: 5"),
                ("فَٱذْكُرُونِىٓ أَذْكُرْكُمْ", "البقرة: 152 • مقتطف"),
                ("أَلَا بِذِكْرِ ٱللَّهِ تَطْمَئِنُّ ٱلْقُلُوبُ", "الرعد: 28 • مقتطف"),
                ("وَمَن يَتَوَكَّلْ عَلَى ٱللَّهِ فَهُوَ حَسْبُهُۥٓ", "الطلاق: 3 • مقتطف"),
                ("وَمَن يَتَّقِ ٱللَّهَ يَجْعَل لَّهُۥ مَخْرَجًا", "الطلاق: 2 • مقتطف"),
                ("لَا يُكَلِّفُ ٱللَّهُ نَفْسًا إِلَّا وُسْعَهَا", "البقرة: 286 • مقتطف"),
                ("لَا تَقْنَطُوا۟ مِن رَّحْمَةِ ٱللَّهِ", "الزمر: 53 • مقتطف"),
                ("ٱدْعُونِىٓ أَسْتَجِبْ لَكُمْ", "غافر: 60 • مقتطف"),
                ("وَنَحْنُ أَقْرَبُ إِلَيْهِ مِنْ حَبْلِ ٱلْوَرِيدِ", "ق: 16 • مقتطف"),
                ("لَئِن شَكَرْتُمْ لَأَزِيدَنَّكُمْ", "إبراهيم: 7 • مقتطف"),
                ("إِنَّ ٱللَّهَ مَعَ ٱلصَّـٰبِرِينَ", "البقرة: 153 • مقتطف"),
                ("إِنَّ ٱللَّهَ يُحِبُّ ٱلْمُتَوَكِّلِينَ", "آل عمران: 159 • مقتطف"),
                ("وَلَسَوْفَ يُعْطِيكَ رَبُّكَ فَتَرْضَىٰٓ", "الضحى: 5"),
                ("وَأَمَّا بِنِعْمَةِ رَبِّكَ فَحَدِّثْ", "الضحى: 11"),
                ("لَا تَحْزَنْ إِنَّ ٱللَّهَ مَعَنَا", "التوبة: 40 • مقتطف"),
                ("وَلَا تَا۟يْـَٔسُوا۟ مِن رَّوْحِ ٱللَّهِ", "يوسف: 87 • مقتطف"),
                ("وَمَا تَوْفِيقِىٓ إِلَّا بِٱللَّهِ", "هود: 88 • مقتطف"),
                ("وَٱصْبِرْ فَإِنَّ ٱللَّهَ لَا يُضِيعُ أَجْرَ ٱلْمُحْسِنِينَ", "هود: 115"),
                ("حَسْبُنَا ٱللَّهُ وَنِعْمَ ٱلْوَكِيلُ", "آل عمران: 173 • مقتطف"),
                ("وَمَن يُؤْمِنۢ بِٱللَّهِ يَهْدِ قَلْبَهُۥ", "التغابن: 11 • مقتطف"),
                ("وَأَقِمِ ٱلصَّلَوٰةَ لِذِكْرِىٓ", "طه: 14 • مقتطف"),
                ("وَأَحْسِنُوٓا۟ إِنَّ ٱللَّهَ يُحِبُّ ٱلْمُحْسِنِينَ", "البقرة: 195 • مقتطف"),
                ("وَإِن تَعُدُّوا۟ نِعْمَةَ ٱللَّهِ لَا تُحْصُوهَآ", "النحل: 18 • مقتطف"),
                ("هَلْ جَزَآءُ ٱلْإِحْسَـٰنِ إِلَّا ٱلْإِحْسَـٰنُ", "الرحمن: 60"),
                ("ٱللَّهُ لَطِيفٌۢ بِعِبَادِهِۦ", "الشورى: 19 • مقتطف"),
                ("وَرَحْمَتِى وَسِعَتْ كُلَّ شَىْءٍ", "الأعراف: 156 • مقتطف"),
                ("أَلَيْسَ ٱللَّهُ بِكَافٍ عَبْدَهُۥ", "الزمر: 36 • مقتطف"),
                ("فَٱصْبِرْ صَبْرًا جَمِيلًا", "المعارج: 5"),
                ("سَيَجْعَلُ ٱللَّهُ بَعْدَ عُسْرٍ يُسْرًا", "الطلاق: 7 • مقتطف"),
                ("فَمَن يَعْمَلْ مِثْقَالَ ذَرَّةٍ خَيْرًا يَرَهُۥ", "الزلزلة: 7"),
                ("وَمَا تُقَدِّمُوا۟ لِأَنفُسِكُم مِّنْ خَيْرٍ تَجِدُوهُ عِندَ ٱللَّهِ", "البقرة: 110 • مقتطف"),
                ("إِنَّ أَكْرَمَكُمْ عِندَ ٱللَّهِ أَتْقَىٰكُمْ", "الحجرات: 13 • مقتطف"),
                ("وَإِنَّ ٱللَّهَ لَمَعَ ٱلْمُحْسِنِينَ", "العنكبوت: 69 • مقتطف"),
                ("قَدْ أَفْلَحَ مَن تَزَكَّىٰ", "الأعلى: 14"),
                ("فَٱللَّهُ خَيْرٌ حَـٰفِظًا وَهُوَ أَرْحَمُ ٱلرَّٰحِمِينَ", "يوسف: 64 • مقتطف"),
                ("ٱذْكُرُوا۟ ٱللَّهَ ذِكْرًا كَثِيرًا", "الأحزاب: 41 • مقتطف")
            ]
        }
    }

    /// Another text every hour in a random order, and none comes back before
    /// the whole list has been shown.
    func item(at date: Date) -> (String, String) {
        let items = self.items
        let hour = max(0, Int(date.timeIntervalSince1970 / 3600))
        let round = hour / items.count
        var order = Self.order(items.count, round: round)
        // The last text of a round does not open the next one.
        if round > 0, order[0] == Self.order(items.count, round: round - 1)[items.count - 1] {
            order.swapAt(0, 1)
        }
        return items[order[hour % items.count]]
    }

    /// The same round always gives the same order, so a reload changes nothing.
    private static func order(_ count: Int, round: Int) -> [Int] {
        var state = UInt64(round) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(count)
        var order = Array(0..<count)
        for index in stride(from: count - 1, to: 0, by: -1) {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            mixed ^= mixed >> 31
            order.swapAt(index, Int(mixed % UInt64(index + 1)))
        }
        return order
    }
}

private struct SelectedContentProvider: TimelineProvider {
    let content: RotatingContent
    private func entry(_ date: Date) -> DuaEntry {
        let item = content.item(at: date)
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

struct SelectedDuaWidget: Widget {
    let kind = "SelectedDuaWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .supplications)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                WordsView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { WordsView(entry: entry) }
        }.configurationDisplayName("أدعية مختارة").description("أدعية نبوية متجددة")
            .supportedFamilies([.accessoryRectangular])
    }
}

struct DhikrWidget: Widget {
    let kind = "DhikrWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .remembrance)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                WordsView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
            } else { WordsView(entry: entry) }
        }.configurationDisplayName("أذكار قصيرة").description("أذكار مختارة متجددة")
            .supportedFamilies([.accessoryRectangular])
    }
}

struct VerseWidget: Widget {
    let kind = "VerseWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SelectedContentProvider(content: .verses)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                WordsView(entry: entry, quran: true).containerBackground(.fill.tertiary, for: .widget)
            } else { WordsView(entry: entry, quran: true) }
        }.configurationDisplayName("آيات قرآنية").description("آيات ومقتطفات قرآنية مختارة")
            .supportedFamilies([.accessoryRectangular])
    }
}

private struct PrayerProgressView: View {
    let entry: PrayerEntry

    private func left(_ target: Date) -> Text {
        if let minutes = entry.minutes { return Text("بعد \(Count.minutes(minutes, after: true))") }
        return Text("باقي ") + timer(entry, target)
    }

    var body: some View {
        if let prayer = entry.prayer, let target = entry.target, target > entry.date {
            VStack(spacing: 2) {
                HStack(spacing: 4) {
                    AmiriLine(text: entry.isIqama ? "إقامة \(prayer.name)" : prayer.name, size: 19)
                    Spacer(minLength: 2)
                    Text("\(entry.isIqama ? "الساعة" : prayer.label) \(clockTime(target))")
                        .font(Face.medium(12.5)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.7)
                }
                StarBar(progress: entry.progress)
                left(target).font(Face.bold(17)).lineLimit(1).minimumScaleFactor(0.65)
                    .multilineTextAlignment(.center)
            }
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
            .accessibilityElement(children: .combine)
        } else { OpenAppView() }
    }
}

struct PrayerProgressWidget: Widget {
    let kind = "PrayerProgressWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider(words: true)) { entry in
            if #available(iOSApplicationExtension 17.0, *) {
                PrayerProgressView(entry: entry).widgetURL(prayerPage).containerBackground(.fill.tertiary, for: .widget)
            } else { PrayerProgressView(entry: entry).widgetURL(prayerPage) }
        }.configurationDisplayName("الصلاة السابقة والقادمة").description("شريط للوقت المتبقي والأذان والإقامة")
            .supportedFamilies([.accessoryRectangular])
    }
}

private struct PrayerTimesView: View {
    let entry: PrayerEntry

    private func time(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 1) {
            Text(label).font(Face.medium(12)).opacity(0.85)
            Text(clockTime(Date(timeIntervalSince1970: value))).font(Face.bold(21))
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        if let prayer = entry.prayer {
            HStack(spacing: 2) {
                time(prayer.isSunrise ? "نهاية الفجر" : "الأذان", prayer.adhan)
                ZStack {
                    StarRing(progress: 1, color: .primary, width: 3)
                    AmiriLine(text: prayer.name, size: 17).frame(width: prayer.isSunrise ? 35 : 40)
                }
                .frame(width: 62, height: 62)
                // The sunrise has no iqama, so the next adhan takes its place.
                if !prayer.isSunrise {
                    time("الإقامة", prayer.iqama)
                } else if let next = entry.following {
                    time("أذان \(next.name)", next.adhan)
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .accessibilityElement(children: .combine)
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
