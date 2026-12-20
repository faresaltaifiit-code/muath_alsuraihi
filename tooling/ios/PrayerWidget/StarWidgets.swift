import SwiftUI
import UIKit
import WidgetKit

// The app's star. Its outline fills as the next prayer approaches, or as the
// day's Khatma portion is read. Each tap opens its own page in the app.

private enum Tint {
    static let forest = Color(red: 0x14 / 255, green: 0x50 / 255, blue: 0x3F / 255)
    static let emerald = Color(red: 0x2F / 255, green: 0x8F / 255, blue: 0x78 / 255)
    static let gold = Color(red: 0xB9 / 255, green: 0x8A / 255, blue: 0x2E / 255)
    static let darkGold = Color(red: 0x7A / 255, green: 0x5B / 255, blue: 0x1C / 255)
    static let muted = Color(red: 0x4D / 255, green: 0x5E / 255, blue: 0x57 / 255)
    static let cream = LinearGradient(
        colors: [Color(red: 1, green: 0xFD / 255, blue: 0xF8 / 255), Color(red: 0xF2 / 255, green: 0xE8 / 255, blue: 0xD2 / 255)],
        startPoint: .topTrailing, endPoint: .bottomLeading)
}

enum Face {
    static func amiri(_ size: CGFloat) -> Font { .custom("Amiri-Bold", fixedSize: size) }
    static func bold(_ size: CGFloat) -> Font { .custom("Tajawal-Bold", fixedSize: size) }
    static func medium(_ size: CGFloat) -> Font { .custom("Tajawal-Medium", fixedSize: size) }
}

let prayerPage = URL(string: "moeen-widget://prayer")
let khatmaPage = URL(string: "moeen-widget://khatma")

struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let outer = min(rect.width, rect.height) / 2
        var path = Path()
        for index in 0..<16 {
            let angle = -Double.pi / 2 + Double(index) * Double.pi / 8
            let length = Double(outer) * (index % 2 == 0 ? 1 : 0.765)
            let point = CGPoint(x: Double(rect.midX) + cos(angle) * length, y: Double(rect.midY) + sin(angle) * length)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct StarRing: View {
    let progress: Double
    let color: Color
    let width: CGFloat

    var body: some View {
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        ZStack {
            StarShape().stroke(color.opacity(0.28), style: style)
            StarShape().trim(from: 0, to: CGFloat(min(max(progress, 0), 1))).stroke(color, style: style)
        }
        .padding(width / 2)
        // The outline always fills clockwise.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: The lock screen

/// How much is left, in words: «7:23» was read as an hour of the day.
enum Count {
    typealias Forms = (one: String, two: String, twoAfter: String, few: String)
    static let minute: Forms = ("دقيقة", "دقيقتان", "دقيقتين", "دقائق")
    static let hour: Forms = ("ساعة", "ساعتان", "ساعتين", "ساعات")

    /// One and two are words of their own, without a number.
    static func value(_ count: Int, _ forms: Forms) -> String {
        count == 1 ? forms.one : count == 2 ? forms.two : "\(count)"
    }

    static func unit(_ count: Int, _ forms: Forms) -> String? {
        count < 3 ? nil : count <= 10 ? forms.few : forms.one
    }

    private static func phrase(_ count: Int, _ forms: Forms, after: Bool) -> String {
        guard let noun = unit(count, forms) else { return after && count == 2 ? forms.twoAfter : value(count, forms) }
        return "\(count) \(noun)"
    }

    /// `after` is for what follows «بعد».
    static func minutes(_ count: Int, after: Bool = false) -> String { phrase(count, minute, after: after) }
    static func hours(_ count: Int) -> String { phrase(count, hour, after: false) }
}

/// One line of Amiri, without the tall room the font keeps above and below.
struct AmiriLine: View {
    let text: String
    let size: CGFloat

    var body: some View {
        Text(text).font(Face.amiri(size)).lineLimit(1).minimumScaleFactor(0.6).padding(.vertical, -size * 0.15)
    }
}

/// Amiri as large as its space allows, in lines of about the same width.
struct AmiriBlock: View {
    let text: String
    /// The height of a line, for each point of the font.
    let lead: CGFloat
    /// The most lines it may take.
    let most: Int

    var body: some View {
        GeometryReader { area in
            let fit = AmiriBlock.fit(text, in: area.size, lead: lead, most: most)
            VStack(spacing: 0) {
                ForEach(fit.lines.indices, id: \.self) { index in
                    Text(fit.lines[index]).font(Face.amiri(fit.size)).lineLimit(1).fixedSize()
                        .frame(height: fit.size * lead)
                }
            }
            .frame(width: area.size.width, height: area.size.height)
        }
    }

    private static func fit(_ text: String, in space: CGSize, lead: CGFloat, most: Int) -> (lines: [String], size: CGFloat) {
        let font = UIFont(name: "Amiri-Bold", size: 100) ?? UIFont.boldSystemFont(ofSize: 100)
        func width(_ line: String) -> CGFloat {
            max((line as NSString).size(withAttributes: [.font: font]).width / 100, 0.01)
        }
        let words = text.split(separator: " ").map(String.init)
        let whole = width(text)
        var best: (lines: [String], size: CGFloat) = ([text], 1)
        for count in 1...most {
            // The narrowest width that holds the words in this many lines.
            var limit = whole / CGFloat(count)
            var lines = wrap(words, limit, width)
            while lines.count > count {
                limit *= 1.03
                lines = wrap(words, limit, width)
            }
            let widest = lines.map(width).max() ?? whole
            let size = min(22, space.width * 0.98 / widest, space.height / (CGFloat(lines.count) * lead))
            if size > best.size * 1.04 { best = (lines, size) }
        }
        return best
    }

    private static func wrap(_ words: [String], _ limit: CGFloat, _ width: (String) -> CGFloat) -> [String] {
        var lines: [String] = []
        for word in words {
            if let last = lines.last, width(last + " " + word) <= limit {
                lines[lines.count - 1] = last + " " + word
            } else {
                lines.append(word)
            }
        }
        return lines
    }
}

/// The source of a text between two stars.
struct SourceLine: View {
    let text: String

    private func row(star: Bool, dash: Bool) -> some View {
        HStack(spacing: 4) {
            if dash { Capsule().frame(width: 14, height: 1) }
            if star { StarShape().stroke(lineWidth: 1.2).frame(width: 8, height: 8) }
            Text(text).font(Face.medium(11)).lineLimit(1)
            if star { StarShape().stroke(lineWidth: 1.2).frame(width: 8, height: 8) }
            if dash { Capsule().frame(width: 14, height: 1) }
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(star: true, dash: true)
            row(star: true, dash: false)
            row(star: false, dash: false).minimumScaleFactor(0.6)
        }
        .opacity(0.85)
    }
}

/// The star walks along the line, from the right, to the time of the prayer.
struct StarBar: View {
    let progress: Double
    private let star: CGFloat = 12

    var body: some View {
        GeometryReader { area in
            let room = max(area.size.width - star - 2, 0)
            let done = room * CGFloat(min(max(progress, 0), 1))
            HStack(spacing: 1) {
                Capsule().fill(Color.primary).frame(width: done, height: 3.5)
                StarShape().stroke(Color.primary, lineWidth: 1.5).frame(width: star, height: star)
                Capsule().fill(Color.primary.opacity(0.28)).frame(width: room - done, height: 3.5)
            }
            .frame(width: area.size.width, height: star)
        }
        .frame(height: star)
        .accessibilityHidden(true)
    }
}

/// The star with a title, a number and its unit, for the lock screen circle.
struct StarValue: View {
    let title: String
    let value: String
    let unit: String?
    let progress: Double

    var body: some View {
        ZStack {
            StarRing(progress: progress, color: .primary, width: 3.5)
            VStack(spacing: -1) {
                Text(title).font(Face.bold(10.5))
                Text(value).font(Face.bold(unit == nil ? 13 : 20))
                if let unit = unit { Text(unit).font(Face.bold(10.5)) }
            }
            .lineLimit(1).minimumScaleFactor(0.6).frame(width: 40)
        }
    }
}

// MARK: Prayer

/// The star with a title and a value inside it, for the small square.
private struct StarCard: View {
    let title: String
    let value: String
    let valueSize: CGFloat
    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { area in
            let unit = min(area.size.width, area.size.height) / 165
            ZStack {
                StarRing(progress: progress, color: color, width: 6.4 * unit).frame(width: 148 * unit, height: 148 * unit)
                Text(title).font(Face.amiri(29 * unit)).foregroundColor(Tint.forest)
                    .lineLimit(1).minimumScaleFactor(0.5).frame(width: 92 * unit).offset(y: -21 * unit)
                Text(value).font(Face.bold(valueSize * unit)).foregroundColor(Tint.forest)
                    .lineLimit(1).minimumScaleFactor(0.5).frame(width: 94 * unit).offset(y: 20 * unit)
            }
            .frame(width: area.size.width, height: area.size.height)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .accessibilityElement(children: .combine)
    }
}

private struct PrayerStarView: View {
    let entry: PrayerEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let prayer = entry.prayer, let target = entry.target {
            let name = entry.isIqama ? "إقامة \(prayer.name)" : prayer.name
            switch family {
            case .accessoryCircular:
                ZStack {
                    StarRing(progress: entry.progress, color: .primary, width: 3.5)
                    VStack(spacing: -1) {
                        if entry.isIqama { Text("إقامة").font(Face.bold(10.5)) }
                        Text(prayer.name).font(Face.bold(entry.isIqama ? 10.5 : 13))
                        Text(clockTime(target)).font(Face.bold(17))
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).frame(width: 40)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name) \(clockTime(target))")
            case .systemMedium:
                wide(name: name, target: target)
            default:
                StarCard(title: name, value: clockTime(target), valueSize: 37, progress: entry.progress, color: Tint.gold)
            }
        } else if family == .accessoryCircular {
            StarRing(progress: 0, color: .primary, width: 3.5)
                .overlay(Image(systemName: "clock").font(.system(size: 20)))
        } else {
            StarCard(title: "مواقيت الصلاة", value: "افتح التطبيق", valueSize: 18, progress: 0, color: Tint.gold)
        }
    }

    private func wide(name: String, target: Date) -> some View {
        GeometryReader { area in
            let unit = min(area.size.width / 345, area.size.height / 165)
            HStack(spacing: 16 * unit) {
                ZStack {
                    StarRing(progress: entry.progress, color: Tint.gold, width: 6 * unit)
                    Text(clockTime(target)).font(Face.bold(37 * unit)).foregroundColor(Tint.forest)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(width: 92 * unit).offset(y: 2 * unit)
                }
                .frame(width: 138 * unit, height: 138 * unit)
                VStack(alignment: .trailing, spacing: 2 * unit) {
                    Text(name).font(Face.amiri(48 * unit)).foregroundColor(Tint.forest)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(height: 72 * unit)
                    HStack(spacing: 6 * unit) {
                        Text(timerInterval: entry.date...max(target, entry.date), countsDown: true, showsHours: true)
                            .font(.system(size: 24 * unit, weight: .bold)).monospacedDigit()
                            .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.6)
                            .environment(\.locale, Locale(identifier: "en_US_POSIX"))
                        Text("باقي").font(Face.bold(22 * unit)).fixedSize()
                    }
                    .foregroundColor(Tint.darkGold)
                    if let after = entry.following {
                        Text("ثم \(after.name) \(clockTime(Date(timeIntervalSince1970: after.adhan)))")
                            .font(Face.medium(20 * unit)).foregroundColor(Tint.muted)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .environment(\.layoutDirection, .rightToLeft)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.leading, 16 * unit).padding(.trailing, 22 * unit)
            .frame(width: area.size.width, height: area.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: Khatma

private struct KhatmaDay: Decodable {
    let start: Double
    let read: Int
    let target: Int
}

private struct KhatmaSnapshot: Decodable { let days: [KhatmaDay] }

private struct KhatmaEntry: TimelineEntry {
    let date: Date
    /// False until the app has been opened once with this version.
    let known: Bool
    let day: KhatmaDay?

    var progress: Double {
        guard let day = day, day.target > 0 else { return 0 }
        return Double(day.read) / Double(day.target)
    }
}

private struct KhatmaProvider: TimelineProvider {
    private func load() -> [KhatmaDay]? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: "khatma_widget_snapshot") else { return nil }
        return (try? JSONDecoder().decode(KhatmaSnapshot.self, from: data))?.days
    }

    private func entry(_ date: Date, _ days: [KhatmaDay]?) -> KhatmaEntry {
        KhatmaEntry(date: date, known: days != nil, day: days?.last { $0.start <= date.timeIntervalSince1970 })
    }

    func placeholder(in context: Context) -> KhatmaEntry { sample }

    private var sample: KhatmaEntry { KhatmaEntry(date: .now, known: true, day: KhatmaDay(start: 0, read: 12, target: 21)) }

    func getSnapshot(in context: Context, completion: @escaping (KhatmaEntry) -> Void) {
        let current = entry(.now, load())
        completion(context.isPreview && current.day == nil ? sample : current)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<KhatmaEntry>) -> Void) {
        let days = load()
        let now = Date()
        let later = (days ?? []).map { Date(timeIntervalSince1970: $0.start) }.filter { $0 > now }
        completion(Timeline(entries: ([now] + later).map { entry($0, days) }, policy: .never))
    }
}

private struct KhatmaStarView: View {
    let entry: KhatmaEntry
    @Environment(\.widgetFamily) private var family

    private var label: String {
        guard let day = entry.day else { return "ختمتك" }
        return "وردك \(day.read) من \(day.target)"
    }

    var body: some View {
        if family == .accessoryCircular {
            Group {
                if let day = entry.day {
                    StarValue(title: "وردك", value: "\(day.read)", unit: "من \(day.target)", progress: entry.progress)
                } else {
                    StarRing(progress: 0, color: .primary, width: 3.5)
                        .overlay(Image(systemName: "book.fill").font(.system(size: 20)))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
        } else if let day = entry.day {
            StarCard(title: "وردك", value: "\(day.read) من \(day.target)", valueSize: 23, progress: entry.progress, color: Tint.emerald)
        } else {
            StarCard(title: "ختمتك", value: entry.known ? "ابدأ الآن" : "افتح التطبيق", valueSize: 19, progress: 0, color: Tint.emerald)
        }
    }
}

// MARK: Widgets

private struct StarBackground: ViewModifier {
    @Environment(\.widgetFamily) private var family

    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) {
                if family == .accessoryCircular { Color.clear } else { Tint.cream }
            }
        } else if family == .accessoryCircular {
            content
        } else {
            content.background(Tint.cream)
        }
    }
}

private extension WidgetConfiguration {
    /// The star is drawn to the card's edge; iOS 17 would shrink it.
    func fullCard() -> some WidgetConfiguration {
        if #available(iOSApplicationExtension 17.0, *) { return contentMarginsDisabled() } else { return self }
    }
}

struct PrayerStarWidget: Widget {
    let kind = "PrayerStarWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PrayerProvider()) { entry in
            PrayerStarView(entry: entry).modifier(StarBackground()).widgetURL(prayerPage)
        }
        .configurationDisplayName("الصلاة القادمة")
        .description("وقت الصلاة القادمة، وتمتلئ النجمة كلما اقتربت")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
        .fullCard()
    }
}

struct KhatmaStarWidget: Widget {
    let kind = "KhatmaStarWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: KhatmaProvider()) { entry in
            KhatmaStarView(entry: entry).modifier(StarBackground()).widgetURL(khatmaPage)
        }
        .configurationDisplayName("ورد الختمة")
        .description("ما قرأته من ورد اليوم")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .fullCard()
    }
}

struct StarWidgets: WidgetBundle {
    var body: some Widget {
        PrayerStarWidget()
        KhatmaStarWidget()
    }
}
