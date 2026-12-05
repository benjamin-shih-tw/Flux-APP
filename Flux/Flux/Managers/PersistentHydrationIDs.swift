import Foundation

/// Stores event IDs across process restarts. Access from the main actor so an
/// async completion always merges into the latest set instead of overwriting it.
@MainActor
struct PersistentHydrationIDs {
    let key: String
    var defaults: UserDefaults = .standard

    var values: Set<String> { Set(defaults.stringArray(forKey: key) ?? []) }

    func contains(_ id: String) -> Bool { values.contains(id) }

    func insert(_ id: String) { defaults.set(values.union([id]).sorted(), forKey: key) }

    func remove(_ id: String) { defaults.set(values.subtracting([id]).sorted(), forKey: key) }
}

@MainActor
struct HealthWaterDeletionQueue {
    private let pending: PersistentHydrationIDs
    private let deleted: PersistentHydrationIDs

    init(defaults: UserDefaults = .standard) {
        pending = PersistentHydrationIDs(key: "flux_health_pending_water_deletions", defaults: defaults)
        deleted = PersistentHydrationIDs(key: "flux_health_deleted_water_ids", defaults: defaults)
    }

    var pendingIDs: Set<String> { pending.values }
    var deletedIDs: Set<String> { deleted.values.union(pending.values) }

    func enqueue(_ id: String) {
        deleted.insert(id)
        pending.insert(id)
    }

    /// Both a failed callback and an unavailable HealthKit leave the item
    /// pending. A completed item still suppresses stale export snapshots.
    func acknowledge(_ id: String, success: Bool) {
        guard success else { return }
        deleted.insert(id)
        pending.remove(id)
    }
}
