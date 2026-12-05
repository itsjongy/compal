//
//  FriendsStore.swift
//  Compal
//
//  Loads the signed-in user's friends, friend requests (sent and received) and invite
//  code from Supabase, and keeps locations and friendships live with Realtime.
//  Also redeems invite codes (which send a friend request) and accepts,
//  declines, cancels or removes friendships.
//
//  Row Level Security does the filtering: the friendships query returns only
//  rows the user is part of, and the locations table only returns rows for the
//  user and their accepted friends (Realtime applies the same rule).
//

import Foundation
import Combine
import CoreLocation
import Supabase

/// A friend as the compass shows them: profile plus last known location.
struct Friend: Identifiable, Equatable {
    let id: UUID
    let friendshipID: UUID
    var name: String
    var color: String
    var location: FriendLocation?

    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

nonisolated struct FriendLocation: Codable, Equatable, Sendable {
    let userID: UUID
    var latitude: Double
    var longitude: Double
    var heading: Double?
    var updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case latitude, longitude, heading
        case updatedAt = "updated_at"
    }

    var clLocation: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
}

/// A pending friend request: one sent to the user (incoming) or by the user (outgoing).
struct FriendRequest: Identifiable, Equatable {
    let id: UUID            // friendship id
    let personID: UUID      // the other person
    var name: String
    var color: String

    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

/// What happened when the user entered an invite code.
struct RedeemResult: Equatable {
    enum Outcome: String {
        /// A new friend request was sent; they still have to accept it.
        case requestSent = "request_sent"
        /// A request to them was already pending.
        case alreadyRequested = "already_requested"
        /// You were already friends.
        case alreadyFriends = "already_friends"
        /// They had already sent you a request, so now you're friends.
        case accepted
    }

    let friendID: UUID
    let friendName: String
    let outcome: Outcome
}

enum InviteCodeError: LocalizedError {
    case invalid
    case ownCode
    case other(String)

    var errorDescription: String? {
        switch self {
        case .invalid: "That code didn't match anyone. Check it and try again."
        case .ownCode: "That's your own code. Send it to a friend instead."
        case .other(let message): message
        }
    }
}

/// Formats a stored code like "K7QX2MPA" as "K7QX-2MPA".
func formatInviteCode(_ code: String) -> String {
    guard code.count == 8 else { return code }
    return "\(code.prefix(4))-\(code.suffix(4))"
}

private nonisolated struct FriendshipRow: Decodable, Sendable {
    let id: UUID
    let requesterID: UUID
    let addresseeID: UUID
    let status: String

    enum CodingKeys: String, CodingKey {
        case id, status
        case requesterID = "requester_id"
        case addresseeID = "addressee_id"
    }
}

private nonisolated struct RedeemRow: Decodable, Sendable {
    let friendID: UUID
    let friendName: String
    let alreadyFriends: Bool
    let outcome: String?

    enum CodingKeys: String, CodingKey {
        case friendID = "friend_id"
        case friendName = "friend_name"
        case alreadyFriends = "already_friends"
        case outcome
    }
}

private nonisolated struct ProfileRow: Decodable, Sendable {
    let id: UUID
    let displayName: String
    let color: String

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case color
    }
}

@MainActor
final class FriendsStore: ObservableObject {
    @Published private(set) var friends: [Friend] = []
    @Published private(set) var incomingRequests: [FriendRequest] = []
    @Published private(set) var outgoingRequests: [FriendRequest] = []
    @Published private(set) var inviteCode: String?
    @Published private(set) var hasLoaded = false
    @Published private(set) var errorMessage: String?

    private var myID: UUID?
    private var channel: RealtimeChannelV2?
    private var listenTasks: [Task<Void, Never>] = []

    /// Loads everything, then starts listening for live changes.
    func start(myID: UUID) async {
        self.myID = myID
        await reload(myID: myID)
        await loadInviteCode()
        await subscribe()
    }

    /// Fetches friendships, the profiles behind them and friends' latest locations.
    func reload(myID: UUID) async {
        self.myID = myID
        do {
            let friendships: [FriendshipRow] = try await supabase
                .from("friendships")
                .select("id, requester_id, addressee_id, status")
                .execute()
                .value
            let accepted = friendships.filter { $0.status == "accepted" }
            let incoming = friendships.filter { $0.status == "pending" && $0.addresseeID == myID }
            let outgoing = friendships.filter { $0.status == "pending" && $0.requesterID == myID }
            let friendshipByFriend = Dictionary(
                accepted.map { (($0.requesterID == myID ? $0.addresseeID : $0.requesterID), $0.id) },
                uniquingKeysWith: { a, _ in a })
            let friendIDs = Array(friendshipByFriend.keys)
            let profileIDs = (friendIDs + incoming.map(\.requesterID) + outgoing.map(\.addresseeID)).map(\.uuidString)

            guard !profileIDs.isEmpty else {
                friends = []
                incomingRequests = []
                outgoingRequests = []
                hasLoaded = true
                errorMessage = nil
                return
            }

            async let profilesRequest: [ProfileRow] = supabase
                .from("profiles")
                .select("id, display_name, color")
                .in("id", values: profileIDs)
                .execute()
                .value
            async let locationsRequest: [FriendLocation] = friendIDs.isEmpty ? [] : supabase
                .from("locations")
                .select("user_id, latitude, longitude, heading, updated_at")
                .in("user_id", values: friendIDs.map(\.uuidString))
                .execute()
                .value
            let (profiles, locations) = try await (profilesRequest, locationsRequest)

            let profileByID = Dictionary(profiles.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let locationByUser = Dictionary(locations.map { ($0.userID, $0) }, uniquingKeysWith: { a, _ in a })
            friends = friendshipByFriend
                .compactMap { friendID, friendshipID -> Friend? in
                    guard let profile = profileByID[friendID] else { return nil }
                    return Friend(id: friendID, friendshipID: friendshipID, name: Self.name(profile),
                                  color: profile.color, location: locationByUser[friendID])
                }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            func request(_ row: FriendshipRow, personID: UUID) -> FriendRequest? {
                guard let profile = profileByID[personID] else { return nil }
                return FriendRequest(id: row.id, personID: personID, name: Self.name(profile), color: profile.color)
            }
            incomingRequests = incoming.compactMap { request($0, personID: $0.requesterID) }
            outgoingRequests = outgoing
                .compactMap { request($0, personID: $0.addresseeID) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            hasLoaded = true
            errorMessage = nil
        } catch {
            hasLoaded = true
            errorMessage = "Couldn't load friends. Pull down to try again."
            print("⚠️ Loading friends failed: \(error)")
        }
    }

    // MARK: - Invite codes

    func loadInviteCode() async {
        do {
            inviteCode = try await supabase.rpc("my_invite_code").execute().value
        } catch {
            print("⚠️ Loading invite code failed: \(error)")
        }
    }

    /// Replaces the user's invite code; the old one stops working.
    func regenerateInviteCode() async throws {
        inviteCode = try await supabase.rpc("regenerate_invite_code").execute().value
    }

    /// Sends a friend request to the owner of `code` (typed or pasted; case, spaces and
    /// dashes don't matter), or accepts theirs if they already sent one.
    func redeem(code: String) async throws -> RedeemResult {
        let rows: [RedeemRow]
        do {
            rows = try await supabase.rpc("redeem_invite_code", params: ["code": code]).execute().value
        } catch let error as PostgrestError {
            if error.message.contains("invalid_code") { throw InviteCodeError.invalid }
            if error.message.contains("cannot_friend_self") { throw InviteCodeError.ownCode }
            throw InviteCodeError.other("Couldn't add your friend. Try again.")
        } catch {
            throw InviteCodeError.other("Couldn't reach the server. Check your connection and try again.")
        }
        guard let row = rows.first else { throw InviteCodeError.invalid }
        if let myID { await reload(myID: myID) }
        let outcome = row.outcome.flatMap(RedeemResult.Outcome.init(rawValue:))
            ?? (row.alreadyFriends ? .alreadyFriends : .accepted)
        return RedeemResult(friendID: row.friendID, friendName: row.friendName, outcome: outcome)
    }

    // MARK: - Requests and removing friends

    func accept(_ request: FriendRequest) async throws {
        try await supabase.rpc("accept_friend_request", params: ["friendship_id": request.id.uuidString]).execute()
        if let myID { await reload(myID: myID) }
    }

    func decline(_ request: FriendRequest) async throws {
        try await supabase.rpc("remove_friendship", params: ["friendship_id": request.id.uuidString]).execute()
        incomingRequests.removeAll { $0.id == request.id }
    }

    /// Withdraws a request the user sent.
    func cancel(_ request: FriendRequest) async throws {
        try await supabase.rpc("remove_friendship", params: ["friendship_id": request.id.uuidString]).execute()
        outgoingRequests.removeAll { $0.id == request.id }
    }

    func remove(_ friend: Friend) async throws {
        try await supabase.rpc("remove_friendship", params: ["friendship_id": friend.friendshipID.uuidString]).execute()
        friends.removeAll { $0.id == friend.id }
    }

    func stop() async {
        listenTasks.forEach { $0.cancel() }
        listenTasks = []
        if let channel {
            await supabase.removeChannel(channel)
        }
        channel = nil
    }

    private static func name(_ profile: ProfileRow) -> String {
        profile.displayName.isEmpty ? "Friend" : profile.displayName
    }

    // MARK: - Realtime

    private func subscribe() async {
        guard channel == nil else { return }
        let channel = supabase.channel("friends-live")
        let locationChanges = channel.postgresChange(AnyAction.self, schema: "public", table: "locations")
        let friendshipChanges = channel.postgresChange(AnyAction.self, schema: "public", table: "friendships")
        do {
            try await channel.subscribeWithError()
        } catch {
            print("⚠️ Realtime subscribe failed: \(error)")
            return
        }
        self.channel = channel

        listenTasks.append(Task { [weak self] in
            for await change in locationChanges {
                guard let self else { return }
                self.apply(change)
            }
        })
        // Any change to the user's friendships (new friend, request, removal):
        // reload the lists. Realtime only sends rows the user is part of.
        listenTasks.append(Task { [weak self] in
            for await _ in friendshipChanges {
                guard let self, let myID = self.myID else { return }
                await self.reload(myID: myID)
            }
        })
    }

    private func apply(_ change: AnyAction) {
        let decoder = PostgrestClient.Configuration.jsonDecoder
        let location: FriendLocation?
        switch change {
        case .insert(let action):
            location = try? action.decodeRecord(as: FriendLocation.self, decoder: decoder)
        case .update(let action):
            location = try? action.decodeRecord(as: FriendLocation.self, decoder: decoder)
        case .delete:
            location = nil
        }
        guard let location, let index = friends.firstIndex(where: { $0.id == location.userID }) else { return }
        friends[index].location = location
    }
}
