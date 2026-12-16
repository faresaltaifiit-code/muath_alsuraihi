import CarPlay
import MediaPlayer
import UIKit
import Network

@MainActor
final class CarPlayPlaybackBridge {
    static let shared = CarPlayPlaybackBridge()
    typealias Sender = (CarPlayCommand, @escaping (Bool) -> Void) -> Void
    private(set) var snapshot: CarPlaySnapshot?
    var onChange: (() -> Void)?
    var sender: Sender?
    var requestRefresh: (() -> Void)?
    var cancelPending: (() -> Void)?
    private var inFlight = false

    @discardableResult
    func accept(_ snapshot: CarPlaySnapshot) -> Bool {
        guard snapshot.valid else { return false }
        guard self.snapshot != snapshot else { return true }
        self.snapshot = snapshot
        onChange?()
        return true
    }

    func send(_ command: CarPlayCommand, completion: @escaping (Bool) -> Void) {
        guard let sender = sender, !inFlight else { completion(false); return }
        inFlight = true
        var finished = false
        let finish: (Bool) -> Void = { [weak self] success in
            guard !finished else { return }
            finished = true
            self?.inFlight = false
            completion(success)
        }
        // The integration must acknowledge only completed, current requests.
        // Timeout is UI-only; Stage C must separately cancel/reject stale commands.
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard !finished else { return }
            self?.cancelPending?()
            finish(false)
        }
        sender(command) { success in DispatchQueue.main.async { finish(success) } }
    }
}

@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var controller: CPInterfaceController?
    private let bridge = CarPlayPlaybackBridge.shared
    private var tabs: [CPListTemplate] = []
    private var connection = UUID()
    private var networkMonitor: NWPathMonitor?
    private var networkAvailable = false
    private var shownShuffle: Bool?

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController) {
        connection = UUID()
        controller = interfaceController
        let monitor = NWPathMonitor()
        networkMonitor = monitor
        let token = connection
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self = self, self.connection == token else { return }
                self.networkAvailable = path.status == .satisfied
            }
        }
        monitor.start(queue: DispatchQueue(label: "muath.carplay.network"))
        tabs = [tab("الرئيسية", "house"), tab("التلاوات", "book"),
                tab("التنزيلات", "arrow.down.circle"), tab("المفضلة", "heart")]
        installShuffleButton()
        bridge.onChange = { [weak self] in self?.refresh() }
        refresh()
        bridge.requestRefresh?()
        if CPTabBarTemplate.maximumTabCount >= tabs.count {
            interfaceController.setRootTemplate(CPTabBarTemplate(templates: tabs), animated: false, completion: nil)
        } else {
            // Unusual vehicles with fewer tabs get a native list of all sections.
            let menu = tabs.map { template in
                navigationRow(template.title ?? "", detail: nil) { [weak self] in
                    self?.controller?.pushTemplate(template, animated: true, completion: nil)
                }
            }
            interfaceController.setRootTemplate(list("مُعين المسلم", menu), animated: false, completion: nil)
        }
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        guard controller === interfaceController else { return }
        connection = UUID()
        bridge.onChange = nil
        networkMonitor?.cancel()
        networkMonitor = nil
        networkAvailable = false
        bridge.cancelPending?()
        controller = nil
        shownShuffle = nil
        tabs = []
        // Do not stop audio on disconnect. The phone owns the player.
    }

    /// Apple's own shuffle button. It shows on/off from the current shuffle type.
    private func installShuffleButton() {
        let button = CPNowPlayingShuffleButton { [weak self] _ in
            guard let self = self, let snapshot = self.bridge.snapshot else { return }
            self.bridge.send(.shuffle(!snapshot.shuffle)) { _ in }
        }
        CPNowPlayingTemplate.shared.updateNowPlayingButtons([button])
    }

    private func showShuffleState(_ enabled: Bool) {
        guard shownShuffle != enabled else { return }
        shownShuffle = enabled
        MPRemoteCommandCenter.shared().changeShuffleModeCommand.currentShuffleType = enabled ? .items : .off
    }

    private func tab(_ title: String, _ symbol: String) -> CPListTemplate {
        let template = list(title, [status("جارٍ تحميل التلاوات")])
        template.tabTitle = title
        template.tabImage = UIImage(systemName: symbol)
        return template
    }

    private func list(_ title: String, _ rows: [CPListItem]) -> CPListTemplate {
        CPListTemplate(title: title, sections: [CPListSection(items: rows)])
    }

    private func status(_ title: String) -> CPListItem {
        let row = CPListItem(text: title, detailText: nil)
        row.isEnabled = false
        return row
    }

    private func navigationRow(_ title: String, detail: String?, action: @escaping () -> Void) -> CPListItem {
        let row = CPListItem(text: title, detailText: detail)
        row.accessoryType = .disclosureIndicator
        row.handler = { _, done in action(); done() }
        return row
    }

    private func duration(_ seconds: Int) -> String? {
        guard seconds > 0 else { return nil }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func playbackRow(_ title: String, detail: String?, command: CarPlayCommand) -> CPListItem {
        playbackRow(title, detail: detail, makeCommand: { command })
    }

    private func playbackRow(_ title: String, detail: String?, makeCommand: @escaping () -> CarPlayCommand) -> CPListItem {
        let row = CPListItem(text: title, detailText: detail)
        row.handler = { [weak self, weak row] _, done in
            guard let self = self else { done(); return }
            let token = self.connection
            self.bridge.send(makeCommand()) { [weak self, weak row] success in
                done()
                guard let self = self, self.connection == token else { return }
                if success {
                    self.controller?.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
                } else {
                    row?.setDetailText("تعذر التشغيل، حاول مرة أخرى")
                }
            }
        }
        return row
    }

    private func trackRow(_ track: CarPlayTrack, collection: CarPlayCollection) -> CPListItem {
        playbackRow(track.title, detail: duration(track.durationSeconds), command: .play(track.id, in: collection))
    }

    private func shuffleRow(_ collection: CarPlayCollection) -> CPListItem {
        let row = playbackRow("تشغيل عشوائي", detail: nil, makeCommand: { [weak self] in
            .shufflePlay(in: collection, offline: self?.networkAvailable != true)
        })
        row.setImage(UIImage(systemName: "shuffle"))
        return row
    }

    /// A complete collection, starting with one-tap shuffle.
    private func collectionRows(_ items: [CarPlayTrack], collection: CarPlayCollection, title: String) -> [CPListItem] {
        guard collection != .recent, collection != .adhkar, items.count > 1, CPListTemplate.maximumItemCount > 2 else {
            return catalogRows(items, collection: collection, title: title)
        }
        return [shuffleRow(collection)] + catalogRows(items, collection: collection, title: title, reserved: 1)
    }

    private func catalogRows(_ items: [CarPlayTrack], collection: CarPlayCollection, title: String, reserved: Int = 0) -> [CPListItem] {
        guard !items.isEmpty else { return [status("لا توجد تلاوات هنا حاليًا")] }
        let limit = CPListTemplate.maximumItemCount - reserved
        guard limit > 1 || items.count <= limit else { return [status("الشاشة لا تدعم عرض هذه القائمة")] }
        if items.count <= limit { return items.map { trackRow($0, collection: collection) } }
        return CarPlayPagination.ranges(count: items.count, limit: limit).map { range in
            let subset = Array(items[range])
            return navigationRow("\(range.lowerBound + 1)–\(range.upperBound)", detail: "\(subset.first!.title) – \(subset.last!.title)") { [weak self] in
                guard let self = self else { return }
                self.controller?.pushTemplate(self.list(title, self.catalogRows(subset, collection: collection, title: title)), animated: true, completion: nil)
            }
        }
    }

    private func collectionRow(_ title: String, _ collection: CarPlayCollection) -> CPListItem {
        navigationRow(title, detail: nil) { [weak self] in
            guard let self = self, let snapshot = self.bridge.snapshot else { return }
            let items = snapshot.ids(for: collection).compactMap { snapshot.track($0) }
            self.controller?.pushTemplate(self.list(title, self.collectionRows(items, collection: collection, title: title)), animated: true, completion: nil)
        }
    }


    private func journeyRow() -> CPListItem {
        navigationRow("مدة المشوار", detail: nil) { [weak self] in
            guard let self = self else { return }
            let choices = [10, 20, 30, 45, 60].map { minutes in
                self.navigationRow("\(minutes) دقيقة", detail: nil) { [weak self] in
                    guard let self = self, let snapshot = self.bridge.snapshot else { return }
                    let availableIds = self.networkAvailable
                        ? snapshot.surahs + snapshot.special + snapshot.downloads
                        : snapshot.downloads
                    var seen = Set<String>()
                    let items = availableIds.filter { seen.insert($0).inserted }
                        .compactMap { snapshot.track($0) }
                        .filter { $0.durationSeconds > 0 }
                        .sorted { abs($0.durationSeconds - minutes * 60) < abs($1.durationSeconds - minutes * 60) }
                    let rows = Array(items.prefix(5)).map { track in
                        let collection: CarPlayCollection = snapshot.downloads.contains(track.id)
                            ? .downloads : snapshot.special.contains(track.id) ? .special : .surahs
                        return self.trackRow(track, collection: collection)
                    }
                    self.controller?.pushTemplate(self.list("مدة المشوار", rows.isEmpty ? [self.status("لا توجد تلاوات متاحة بمدة معروفة")] : rows), animated: true, completion: nil)
                }
            }
            self.controller?.pushTemplate(self.list("مدة المشوار", self.pagedRows(choices, title: "مدة المشوار")), animated: true, completion: nil)
        }
    }

    private func pagedRows(_ rows: [CPListItem], title: String) -> [CPListItem] {
        let limit = CPListTemplate.maximumItemCount
        guard limit > 1, rows.count > limit else { return rows }
        return CarPlayPagination.ranges(count: rows.count, limit: limit).map { range in
            self.navigationRow("\(range.lowerBound + 1)–\(range.upperBound)", detail: nil) { [weak self] in
                guard let self = self else { return }
                self.controller?.pushTemplate(self.list(title, self.pagedRows(Array(rows[range]), title: title)), animated: true, completion: nil)
            }
        }
    }

    private func refresh() {
        guard tabs.count == 4, let snapshot = bridge.snapshot else { return }
        showShuffleState(snapshot.shuffle)
        var home: [CPListItem] = []
        if let track = snapshot.track(snapshot.currentId ?? snapshot.resumeId) {
            home.append(playbackRow("تابع الاستماع", detail: track.title, command: .resume))
        }
        home.append(collectionRow("آخر استماع", .recent))
        if let track = snapshot.track(snapshot.kahfId) {
            home.append(playbackRow("سورة الكهف", detail: duration(track.durationSeconds), command: .play(track.id, in: .surahs)))
        }
        if !snapshot.ids(for: .adhkar).isEmpty {
            home.append(collectionRow("استمع إلى أذكارك", .adhkar))
        }
        home.append(journeyRow())
        home.append(collectionRow("استمع دون إنترنت", .downloads))
        home.append(collectionRow("المصحف المرتل", .surahs))
        home.append(collectionRow("التلاوات المختارة", .special))
        let library = [collectionRow("المصحف المرتل", .surahs), collectionRow("التلاوات المختارة", .special)]
        let downloads = snapshot.downloads.compactMap { snapshot.track($0) }
        let favorites = snapshot.favorites.compactMap { snapshot.track($0) }
        tabs[0].updateSections([CPListSection(items: pagedRows(home, title: "الرئيسية"))])
        tabs[1].updateSections([CPListSection(items: library)])
        tabs[2].updateSections([CPListSection(items: collectionRows(downloads, collection: .downloads, title: "التنزيلات"))])
        tabs[3].updateSections([CPListSection(items: collectionRows(favorites, collection: .favorites, title: "المفضلة"))])
    }
}
