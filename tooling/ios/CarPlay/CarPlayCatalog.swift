import Foundation

// Data-only contract: the existing Dart player remains the sole playback owner.
struct CarPlayTrack: Codable, Equatable {
    let id: String
    let title: String
    let durationSeconds: Int
}

enum CarPlayCollection: String, Codable {
    case surahs, special, downloads, favorites, recent, adhkar
}

struct CarPlaySnapshot: Codable, Equatable {
    let version: Int
    let tracks: [CarPlayTrack]
    let surahs: [String]
    let special: [String]
    let downloads: [String]
    let favorites: [String]
    let recent: [String]
    let resumeId: String?
    let resumePositionSeconds: Int
    let currentId: String?
    let kahfId: String?
    let playing: Bool
    let shuffle: Bool
    /// Absent from a snapshot saved by an earlier version.
    var adhkar: [String]? = nil

    func ids(for collection: CarPlayCollection) -> [String] {
        switch collection {
        case .surahs: return surahs
        case .special: return special
        case .downloads: return downloads
        case .favorites: return favorites
        case .recent: return recent
        case .adhkar: return adhkar ?? []
        }
    }

    func track(_ id: String?) -> CarPlayTrack? {
        guard let id = id else { return nil }
        return tracks.first { $0.id == id }
    }

    var valid: Bool {
        guard version == 1, resumePositionSeconds >= 0 else { return false }
        let ids = Set(tracks.map { $0.id })
        guard ids.count == tracks.count else { return false }
        guard tracks.allSatisfy({ !$0.id.isEmpty && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.durationSeconds >= 0 && !Self.hasYear($0.title) }) else { return false }
        for list in [surahs, special, downloads, favorites, recent, adhkar ?? []] {
            guard Set(list).count == list.count, list.allSatisfy({ ids.contains($0) }) else { return false }
        }
        return [resumeId, currentId, kahfId].compactMap { $0 }.allSatisfy { ids.contains($0) }
    }

    private static func hasYear(_ title: String) -> Bool {
        title.range(of: #"[1١۱][4٤۴][0-9٠-٩۰-۹]{2}|[2٢۲][0٠۰][0-9٠-٩۰-۹]{2}"#, options: .regularExpression) != nil
    }
}

struct CarPlayCommand: Codable, Equatable {
    let action: String
    let id: String?
    let collection: CarPlayCollection?
    var enabled: Bool? = nil
    var offline: Bool? = nil

    static let resume = CarPlayCommand(action: "resume", id: nil, collection: nil)
    static func play(_ id: String, in collection: CarPlayCollection) -> CarPlayCommand {
        CarPlayCommand(action: "play", id: id, collection: collection)
    }
    /// Offline, the app picks only recitations that are saved on the device.
    static func shufflePlay(in collection: CarPlayCollection, offline: Bool) -> CarPlayCommand {
        CarPlayCommand(action: "shufflePlay", id: nil, collection: collection, offline: offline)
    }
    /// Sends the wanted state, not a toggle, so a repeated request is harmless.
    static func shuffle(_ enabled: Bool) -> CarPlayCommand {
        CarPlayCommand(action: "shuffle", id: nil, collection: nil, enabled: enabled)
    }
}

// Keep each level within the vehicle-reported limit. Never silently truncate.
// The returned ranges can be used recursively for unusually small limits.
enum CarPlayPagination {
    static func ranges(count: Int, limit: Int) -> [Range<Int>] {
        guard count > 0, limit > 0 else { return [] }
        guard count > limit, limit > 1 else { return [0..<count] }
        let chunk = max(limit, (count + limit - 1) / limit)
        return stride(from: 0, to: count, by: chunk).map { $0..<min($0 + chunk, count) }
    }
}
