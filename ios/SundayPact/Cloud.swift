import CloudKit
import Foundation
import Security

/// Which group I'm in, and which of its members is me.
struct Place: Codable, Equatable {
    var key: GroupKey
    var me: String
}

/// Where a group is kept. The app uses iCloud; pictures and tests use a made-up group in memory.
@MainActor protocol Cloud: AnyObject {
    /// The group this person is already in, for a new phone.
    func find() async throws -> Place?
    func start(_ key: GroupKey, group: GroupRecord, name: String, now: Date) async throws -> Place
    /// The group behind an invite link, before joining it. `me` is empty unless I am already in.
    func look(_ key: GroupKey) async throws -> (Place, Pact)
    func join(_ place: Place, name: String, now: Date) async throws -> Place
    func load(_ place: Place) async throws -> Pact
    /// Saves my own record. Throws `Conflict` if my other phone changed it since it was loaded.
    func save(_ pact: Pact, in place: Place) async throws
    /// Forgets the group, and leaves none of my words behind.
    func leave(_ place: Place, last: Bool) async throws
    func report(_ words: String, reason: String) async throws
    /// Whether the app's owner has removed me for breaking the rules.
    func banned(_ me: String) async -> Bool
}

struct Conflict: Error {}

/// Groups are kept in the app's own iCloud storage, so they use nobody's iCloud plan. Anyone signed in to iCloud could ask
/// for these records, so each one is scrambled with the group's key first. Apple lets only the person who made a record change it.
/// A group is one record for itself, and a numbered one for each person. ios/schema.ckdb says who may do what.
@MainActor final class ICloud: Cloud {
    private let container = CKContainer(identifier: "iCloud.app.sundaypact.ios")
    private var database: CKDatabase { container.publicCloudDatabase }
    private var records: [CKRecord.ID: CKRecord] = [:]  // as they were last loaded
    private var seats: [String: CKRecord.ID] = [:]  // which record is whose

    private static let field = "data", mostEver = 40  // people, counting those who left

    /// Stays the same on every phone this person signs in to, so asking twice never makes a second member.
    private func myID() async throws -> String {
        guard try await container.accountStatus() == .available else {
            throw PactError("New Year, New Me shares through iCloud. Sign in to iCloud in Settings, then try again.")
        }
        return "m" + (try await container.userRecordID().recordName)
    }

    private func mine(_ pact: Pact, _ id: String) -> MemberRecord? {
        pact.crew.first { Pact.person($0.id) == id }
    }

    private func groupID(_ key: GroupKey) -> CKRecord.ID { .init(recordName: key.place) }
    private func seatIDs(_ key: GroupKey) -> [CKRecord.ID] {
        let place = key.place
        return (1...Self.mostEver).map { .init(recordName: "\(place)-\($0)") }
    }

    func find() async throws -> Place? {
        guard let key = Keychain.key else { return nil }
        let id = try await myID()
        guard let me = mine(try await load(Place(key: key, me: id)), id) else { return nil }
        return Place(key: key, me: me.id)
    }

    func start(_ key: GroupKey, group: GroupRecord, name: String, now: Date) async throws -> Place {
        let id = try await myID()
        guard !(await banned(id)) else { throw PactError("This account can’t join groups on New Year, New Me.") }
        // The key comes from the draft, so trying again after a lost connection finishes the same group.
        try await fetch(key)
        var pact = Pact(group: group, members: [])
        try pact.join(id: id, name: name, now: now)
        try await write([record(groupID(key), "Group", group, key), record(seatIDs(key)[0], "Member", pact.members[0], key)])
        Keychain.key = key
        return Place(key: key, me: id)
    }

    func look(_ key: GroupKey) async throws -> (Place, Pact) {
        let id = try await myID()
        try await fetch(key)
        guard records[groupID(key)] != nil else { throw PactError("This invite link doesn’t work. Ask your friend for a new one.", .badInvite) }
        let pact = try read(key, myID: id), me = mine(pact, id)?.id ?? ""
        if !me.isEmpty { Keychain.key = key }
        return (Place(key: key, me: me), pact)
    }

    func join(_ place: Place, name: String, now: Date) async throws -> Place {
        let id = try await myID(), key = place.key
        guard !(await banned(id)) else { throw PactError("This account can’t join groups on New Year, New Me.") }
        var tries = 0
        while true {
            var pact = try await load(place)
            if let me = mine(pact, id) {
                Keychain.key = key
                return Place(key: key, me: me.id)
            }
            let before = pact.members.filter { Pact.person($0.id) == id }.count  // came back after leaving
            let me = before == 0 ? id : "\(id).\(before + 1)"
            try pact.join(id: me, name: name, now: now)
            guard let seat = seatIDs(key).first(where: { records[$0] == nil }), let member = pact.member(me) else {
                throw PactError("This group has no room for new people.")
            }
            do {
                try await write([record(seat, "Member", member, key)])
                Keychain.key = key
                return Place(key: key, me: me)
            } catch is Conflict where tries < 5 { tries += 1 }  // a friend took that number first
        }
    }

    func load(_ place: Place) async throws -> Pact {
        try await fetch(place.key)
        return try read(place.key, myID: Pact.person(place.me))
    }

    func save(_ pact: Pact, in place: Place) async throws {
        guard let seat = seats[place.me], let member = pact.member(place.me) else { throw Conflict() }
        try await write([record(seat, "Member", member, place.key)])
    }

    func leave(_ place: Place, last: Bool) async throws {
        Keychain.key = nil
        try await fetch(place.key)
        _ = try read(place.key, myID: Pact.person(place.me))
        if last {
            let made = records.values.filter { $0.creatorUserRecordID?.recordName == CKCurrentUserDefaultName || "m" + ($0.creatorUserRecordID?.recordName ?? "") == Pact.person(place.me) }
            _ = try await database.modifyRecords(saving: [], deleting: made.map(\.recordID))
        } else if let seat = seats[place.me], var me: MemberRecord = open(seat, place.key), me.left == nil {  // someone removed me
            me.erase(at: Clock.now)
            try await write([record(seat, "Member", me, place.key)])
        }
        (records, seats) = ([:], [:])
    }

    func report(_ words: String, reason: String) async throws {
        let report = CKRecord(recordType: "Report")
        report["reason"] = reason
        report["seen"] = words
        _ = try await database.save(report)
    }

    func banned(_ me: String) async -> Bool {
        (try? await database.record(for: .init(recordName: "ban-" + Pact.person(me)))) != nil
    }

    // Records

    /// Asks for every record the group can have. The ones that don't exist yet are simply left out.
    private func fetch(_ key: GroupKey) async throws {
        var fresh: [CKRecord.ID: CKRecord] = [:]
        for (id, result) in try await database.records(for: [groupID(key)] + seatIDs(key)) {
            do { fresh[id] = try result.get() } catch let error as CKError where error.code == .unknownItem {}
        }
        records = fresh
    }

    private func read(_ key: GroupKey, myID: String) throws -> Pact {
        guard let group: GroupRecord = open(groupID(key), key) else { throw PactError("This group isn’t ready yet. Try again in a moment.") }
        var members: [MemberRecord] = []
        seats = [:]
        for seat in seatIDs(key) {
            guard let member: MemberRecord = open(seat, key), seats[member.id] == nil, let maker = records[seat]?.creatorUserRecordID?.recordName,
                  Pact.person(member.id) == (maker == CKCurrentUserDefaultName ? myID : "m" + maker) else { continue }  // nobody can pose as someone else
            seats[member.id] = seat
            members.append(member)
        }
        var pact = Pact(group: group, members: members, invite: key.link)
        pact.settle()
        return pact
    }

    private func open<T: Decodable>(_ id: CKRecord.ID, _ key: GroupKey) -> T? {
        (records[id]?[Self.field] as? Data).flatMap { key.open($0, as: id.recordName) }
    }

    /// Changes the copy we loaded, so iCloud can tell if someone else got there first.
    private func record(_ id: CKRecord.ID, _ type: String, _ value: some Encodable, _ key: GroupKey) throws -> CKRecord {
        let record = (records[id]?.copy() as? CKRecord) ?? CKRecord(recordType: type, recordID: id)
        record[Self.field] = try key.seal(value, as: id.recordName)
        return record
    }

    private func write(_ saving: [CKRecord]) async throws {
        do {
            let done = try await database.modifyRecords(saving: saving, deleting: [], savePolicy: .ifServerRecordUnchanged)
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

/// The group's key, passed to this person's other iPhones by iCloud Keychain, which takes no iCloud storage.
private enum Keychain {
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "app.sundaypact.group", kSecAttrAccount: "key", kSecAttrSynchronizable: true]

    static var key: GroupKey? {
        get {
            var found: CFTypeRef?
            guard SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
            return GroupKey(String(decoding: data, as: UTF8.self))
        }
        set {
            guard newValue != key else { return }
            SecItemDelete(item as CFDictionary)
            guard let newValue else { return }
            SecItemAdd(item.merging([kSecValueData: Data(newValue.text.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 } as CFDictionary, nil)
        }
    }
}

/// What to tell someone when iCloud says no.
func explain(_ error: Error) -> String {
    if let error = error as? PactError { return error.message }
    var code = (error as? CKError)?.code
    if code == .partialFailure { code = ((error as? CKError)?.partialErrorsByItemID?.values.first as? CKError)?.code }
    switch code {
    case .notAuthenticated, .accountTemporarilyUnavailable, .permissionFailure: return "Sign in to iCloud in Settings, then try again."
    case .networkUnavailable, .networkFailure: return "Check your connection and try again."
    case .requestRateLimited, .serviceUnavailable, .zoneBusy, .quotaExceeded: return "iCloud is busy. Try again in a minute."
    default: return error is Conflict ? "Someone changed this at the same moment. Try again." : "Check your connection and try again."
    }
}
