import Foundation

@main
struct CarPlayCatalogTests {
    static func main() throws {
        var count = 0
        func check(_ test: Bool, _ label: String) {
            guard test else { fatalError("FAIL: \(label)") }
            count += 1
            print("PASS: \(label)")
        }
        let fatiha = CarPlayTrack(id: "fatiha", title: "الفاتحة", durationSeconds: 45)
        let kahf = CarPlayTrack(id: "kahf", title: "الكهف", durationSeconds: 1600)
        func sample(tracks: [CarPlayTrack] = [fatiha, kahf], downloads: [String] = ["fatiha"], recent: [String] = ["kahf"], version: Int = 1, position: Int = 50, resume: String? = "kahf") -> CarPlaySnapshot {
            CarPlaySnapshot(version: version, tracks: tracks, surahs: ["fatiha", "kahf"], special: [], downloads: downloads, favorites: ["kahf"], recent: recent, resumeId: resume, resumePositionSeconds: position, currentId: nil, kahfId: "kahf", playing: false, shuffle: true)
        }
        let valid = sample()
        check(valid.valid, "valid snapshot")
        check(valid.track("kahf") == kahf, "resolve by stable identifier")
        check(valid.track(nil) == nil && valid.track("unknown") == nil, "unknown identifiers")
        check(valid.ids(for: .downloads) == ["fatiha"], "offline collection isolation")
        check(valid.ids(for: .favorites) == ["kahf"], "favorites collection isolation")
        check(valid.ids(for: .recent) == ["kahf"], "recent collection isolation")
        check(valid.ids(for: .adhkar).isEmpty, "snapshot of an earlier version has no adhkar")
        var withAdhkar = sample()
        withAdhkar.adhkar = ["fatiha"]
        check(withAdhkar.valid && withAdhkar.ids(for: .adhkar) == ["fatiha"], "adhkar collection")
        withAdhkar.adhkar = ["missing"]
        check(!withAdhkar.valid, "reject dangling adhkar")
        check(!sample(downloads: ["missing"]).valid, "reject dangling download")
        check(!sample(recent: ["kahf", "kahf"]).valid, "reject duplicate history")
        check(!sample(tracks: [fatiha, kahf, kahf]).valid, "reject duplicate track")
        check(!sample(version: 2).valid, "reject unknown schema")
        check(!sample(position: -1).valid, "reject negative resume")
        check(!sample(resume: "missing").valid, "reject missing resume target")
        for title in ["الكهف 1447", "الكهف ١٤٤٧", "الكهف ۱۴۴۷", "الكهف 2026"] {
            check(!sample(tracks: [fatiha, CarPlayTrack(id: "kahf", title: title, durationSeconds: 1)]).valid, "reject year \(title)")
        }
        check(!sample(tracks: [fatiha, CarPlayTrack(id: "kahf", title: "", durationSeconds: 1)]).valid, "reject blank title")
        check(!sample(tracks: [fatiha, CarPlayTrack(id: "kahf", title: "الكهف", durationSeconds: -1)]).valid, "reject negative duration")
        let encoded = try JSONEncoder().encode(valid)
        let decoded = try JSONDecoder().decode(CarPlaySnapshot.self, from: encoded)
        check(decoded == valid, "snapshot JSON round trip")
        let command = CarPlayCommand.play("kahf", in: .favorites)
        let encodedCommand = try JSONEncoder().encode(command)
        let decodedCommand = try JSONDecoder().decode(CarPlayCommand.self, from: encodedCommand)
        check(decodedCommand == command && command.collection == .favorites, "play command preserves collection")
        check(CarPlayCommand.resume.action == "resume", "resume command")
        let shufflePlay = CarPlayCommand.shufflePlay(in: .downloads, offline: true)
        let shufflePlayJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(shufflePlay)) as? [String: Any]
        check(shufflePlayJSON?["action"] as? String == "shufflePlay" && shufflePlayJSON?["collection"] as? String == "downloads" && shufflePlayJSON?["offline"] as? Bool == true, "shuffle play command")
        check(CarPlayCommand.shuffle(false).enabled == false && CarPlayCommand.shuffle(true).enabled == true, "shuffle state command")
        func verifyPages(_ size: Int, _ limit: Int) -> Bool {
            if size <= limit { return true }
            let ranges = CarPlayPagination.ranges(count: size, limit: limit)
            guard ranges.count <= limit, ranges.flatMap({ Array($0) }) == Array(0..<size) else { return false }
            return ranges.allSatisfy { $0.count < size && verifyPages($0.count, limit) }
        }
        for limit in [2, 3, 5, 10, 12, 25, 100, 114, 200] {
            check(verifyPages(114, limit), "114 surahs without truncation, limit \(limit)")
        }
        check(CarPlayPagination.ranges(count: 0, limit: 12).isEmpty, "empty list")
        print("PASS: \(count) CarPlay data-contract tests")
    }
}
