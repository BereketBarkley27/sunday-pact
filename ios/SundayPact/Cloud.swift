import CloudKit
import Foundation

/// Which group I'm in, and which of its members is me.
struct Place: Codable, Equatable {
    var zone: String
    var owner: String  // the iCloud user who holds the group's space; CKCurrentUserDefaultName when that is me
    var me: String
}

/// Where a group is kept. The app uses iCloud; pictures and tests use a made-up group in memory.
@MainActor protocol Cloud: AnyObject {
    /// The group this iCloud account is already in, for a new phone.
    func find() async throws -> Place?
    func start(key: String, group: GroupRecord, name: String, now: Date) async throws -> Place
    /// The group behind an invite link, before joining it. `me` is empty unless I am already in.
    func look(_ link: URL) async throws -> (Place, Pact)
    func join(_ place: Place, name: String, now: Date) async throws -> Place
    func load(_ place: Place) async throws -> Pact
    /// Saves these people's records. Throws `Conflict` if someone else changed one since it was loaded.
    func save(_ ids: Set<String>, of pact: Pact, in place: Place) async throws
    /// Lets go of the group's space, once my words are erased.
    func leave(_ place: Place, last: Bool) async throws
    func report(_ words: String, reason: String) async throws
    /// Whether the app's owner has removed me for breaking the rules.
    func banned(_ me: String) async -> Bool
}

struct Conflict: Error {}

/// Each group is one zone in the iCloud of whoever started it, shared with everyone who opens the invite link.
/// The app's owner can't read it. Reports are the one thing kept in the app's public database; ios/schema.ckdb says who can read those.
@MainActor final class ICloud: Cloud {
    private let container = CKContainer(identifier: "iCloud.app.sundaypact.ios")
    private var records: [CKRecord.ID: CKRecord] = [:]
    private var token: CKServerChangeToken?
    private var loaded: CKRecordZone.ID?

    private static let prefix = "pact-", field = "data"
    private static let groupName = "group"

    private func zone(_ place: Place) -> CKRecordZone.ID { .init(zoneName: place.zone, ownerName: place.owner) }
    private func database(_ zone: CKRecordZone.ID) -> CKDatabase {
        zone.ownerName == CKCurrentUserDefaultName ? container.privateCloudDatabase : container.sharedCloudDatabase
    }

    /// Stays the same on every phone this person signs in to, so asking twice never makes a second member.
    private func myID() async throws -> String {
        guard try await container.accountStatus() == .available else {
            throw PactError("Sunday Pact shares through iCloud. Sign in to iCloud in Settings, then try again.")
        }
        return "m" + (try await container.userRecordID().recordName)
    }

    private func mine(_ pact: Pact, _ id: String) -> MemberRecord? {
        pact.crew.first { $0.id == id || $0.id.hasPrefix(id + ".") }
    }

    func find() async throws -> Place? {
        let id = try await myID()
        for database in [container.privateCloudDatabase, container.sharedCloudDatabase] {
            for zone in try await database.allRecordZones().map(\.zoneID) where zone.zoneName.hasPrefix(Self.prefix) {
                let place = Place(zone: zone.zoneName, owner: zone.ownerName, me: "")
                guard let pact = try? await load(place) else { continue }
                if let me = mine(pact, id) { return Place(zone: place.zone, owner: place.owner, me: me.id) }
            }
        }
        return nil
    }

    func start(key: String, group: GroupRecord, name: String, now: Date) async throws -> Place {
        let id = try await myID()
        var pact = Pact(group: group, members: [])
        try pact.join(id: id, name: name, now: now)
        // The key comes from the draft, so trying again after a lost connection finishes the same group.
        let place = Place(zone: Self.prefix + key, owner: CKCurrentUserDefaultName, me: id), zone = zone(place)
        let made = try await container.privateCloudDatabase.modifyRecordZones(saving: [CKRecordZone(zoneID: zone)], deleting: [])
        for result in made.saveResults.values { _ = try result.get() }
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zone)
        let shared = (try? await container.privateCloudDatabase.record(for: shareID)) != nil
        var saving = [try record(Self.groupName, "Group", group, zone), try record(id, "Member", pact.members[0], zone)]
        if !shared {
            let share = CKShare(recordZoneID: zone)
            share[CKShare.SystemFieldKey.title] = group.name
            share.publicPermission = .readWrite  // anyone with the invite link can join
            saving.append(share)
        }
        do { try await write(saving, zone, policy: .allKeys) } catch let error as CKError where error.isFull {
            throw PactError("Your iCloud storage is full, so there’s no room for a new group. Free up a little space, or ask a friend to start the group and send you the invite. Joining doesn’t use your storage.")
        }
        return place
    }

    func look(_ link: URL) async throws -> (Place, Pact) {
        let id = try await myID()
        let metadata: CKShare.Metadata
        do { metadata = try await container.shareMetadata(for: link) } catch let error as CKError where error.code == .unknownItem || error.code == .invalidArguments {
            throw PactError("This invite link doesn’t work. Ask your friend for a new one.", .badInvite)
        }
        guard metadata.share.recordID.recordName == CKRecordNameZoneWideShare else { throw PactError("This invite link doesn’t work.", .badInvite) }
        if metadata.participantRole != .owner && metadata.participantStatus != .accepted { _ = try await container.accept(metadata) }
        let zone = metadata.share.recordID.zoneID
        var place = Place(zone: zone.zoneName, owner: metadata.participantRole == .owner ? CKCurrentUserDefaultName : zone.ownerName, me: "")
        let pact = try await load(place)
        place.me = mine(pact, id)?.id ?? ""
        return (place, pact)
    }

    func join(_ place: Place, name: String, now: Date) async throws -> Place {
        let id = try await myID()
        guard !(await banned(id)) else { throw PactError("This account can’t join groups on Sunday Pact.") }
        var pact = try await load(place), place = place
        if let me = mine(pact, id) {
            place.me = me.id
            return place
        }
        let before = pact.members.filter { $0.id == id || $0.id.hasPrefix(id + ".") }.count  // came back after leaving
        place.me = before == 0 ? id : "\(id).\(before + 1)"
        try pact.join(id: place.me, name: name, now: now)
        try await save([place.me], of: pact, in: place)
        return place
    }

    func load(_ place: Place) async throws -> Pact {
        let zone = zone(place)
        if loaded != zone { (records, token, loaded) = ([:], nil, zone) }
        do {
            var more = true
            while more {
                let changes = try await database(zone).recordZoneChanges(inZoneWith: zone, since: token)
                for (id, result) in changes.modificationResultsByID { records[id] = try result.get().record }
                for gone in changes.deletions { records[gone.recordID] = nil }
                (token, more) = (changes.changeToken, changes.moreComing)
            }
        } catch let error as CKError where error.code == .changeTokenExpired && token != nil {
            loaded = nil
            return try await load(place)
        } catch let error as CKError where [.zoneNotFound, .userDeletedZone].contains(error.code) {
            throw PactError("This group has ended.", .signedOut)
        }
        guard let group: GroupRecord = records[.init(recordName: Self.groupName, zoneID: zone)].flatMap(read) else { throw PactError("This group isn’t ready yet. Try again in a moment.") }
        let share = records.values.lazy.compactMap { $0 as? CKShare }.first
        return Pact(group: group, members: records.values.filter { $0.recordType == "Member" }.compactMap(read), invite: share?.url?.absoluteString)
    }

    func save(_ ids: Set<String>, of pact: Pact, in place: Place) async throws {
        let zone = zone(place)
        let saving = try pact.members.filter { ids.contains($0.id) }.map { try record($0.id, "Member", $0, zone) }
        try await write(saving, zone, policy: .ifServerRecordUnchanged)
    }

    func leave(_ place: Place, last: Bool) async throws {
        let zone = zone(place)
        // Whoever holds the space keeps it for the friends who stay. Everyone else just lets go of it.
        if place.owner != CKCurrentUserDefaultName || last { _ = try await database(zone).deleteRecordZone(withID: zone) }
        (records, token, loaded) = ([:], nil, nil)
    }

    func report(_ words: String, reason: String) async throws {
        let report = CKRecord(recordType: "Report")
        report["reason"] = reason
        report["seen"] = words
        _ = try await container.publicCloudDatabase.save(report)
    }

    func banned(_ me: String) async -> Bool {
        let person = me.components(separatedBy: ".")[0]
        return (try? await container.publicCloudDatabase.record(for: .init(recordName: "ban-" + person))) != nil
    }

    // Records

    /// Changes the copy we loaded, so iCloud can tell if someone else got there first.
    private func record(_ name: String, _ type: String, _ value: some Encodable, _ zone: CKRecordZone.ID) throws -> CKRecord {
        let id = CKRecord.ID(recordName: name, zoneID: zone)
        let record = (records[id]?.copy() as? CKRecord) ?? CKRecord(recordType: type, recordID: id)
        record[Self.field] = try JSONEncoder().encode(value)
        return record
    }

    private func read<T: Decodable>(_ record: CKRecord) -> T? {
        (record[Self.field] as? Data).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func write(_ saving: [CKRecord], _ zone: CKRecordZone.ID, policy: CKModifyRecordsOperation.RecordSavePolicy) async throws {
        do {
            let done = try await database(zone).modifyRecords(saving: saving, deleting: [], savePolicy: policy)
            for result in done.saveResults.values {
                let saved = try result.get()
                records[saved.recordID] = saved
            }
        } catch let error as CKError where error.code == .serverRecordChanged
            || error.partialErrorsByItemID?.values.contains(where: { ($0 as? CKError)?.code == .serverRecordChanged }) == true {
            throw Conflict()
        }
    }
}

private extension CKError {
    var isFull: Bool { code == .quotaExceeded || partialErrorsByItemID?.values.contains { ($0 as? CKError)?.code == .quotaExceeded } == true }
}

/// What to tell someone when iCloud says no.
func explain(_ error: Error) -> String {
    if let error = error as? PactError { return error.message }
    if (error as? CKError)?.isFull == true { return "The iCloud storage of whoever started this group is full. Once they free up some space, try again." }
    switch (error as? CKError)?.code {
    case .notAuthenticated, .accountTemporarilyUnavailable: return "Sign in to iCloud in Settings, then try again."
    case .networkUnavailable, .networkFailure: return "Check your connection and try again."
    case .permissionFailure, .participantMayNeedVerification: return "iCloud didn’t let you into this group. Open the invite link again."
    case .requestRateLimited, .serviceUnavailable, .zoneBusy: return "iCloud is busy. Try again in a minute."
    default: return error is Conflict ? "Someone changed this at the same moment. Try again." : "Check your connection and try again."
    }
}
