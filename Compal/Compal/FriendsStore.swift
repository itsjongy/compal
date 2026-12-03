//
//  FriendsStore.swift
//  Compal
//
//  Loads the signed-in user's accepted friends and their latest locations from
//  Supabase, and keeps the locations live with a Realtime subscription.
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

private nonisolated struct FriendshipRow: Decodable, Sendable {
    let requesterID: UUID
    let addresseeID: UUID

    enum CodingKeys: String, CodingKey {
        case requesterID = "requester_id"
        case addresseeID = "addressee_id"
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
    @Published private(set) var hasLoaded = false
    @Published private(set) var errorMessage: String?

    private var channel: RealtimeChannelV2?
    private var listenTask: Task<Void, Never>?

    /// Loads friends and locations, then starts listening for location changes.
    func start(myID: UUID) async {
        await reload(myID: myID)
        await subscribe()
    }

    /// Fetches accepted friends, their profiles and their latest locations.
    func reload(myID: UUID) async {
        do {
            let friendships: [FriendshipRow] = try await supabase
                .from("friendships")
                .select("requester_id, addressee_id")
                .eq("status", value: "accepted")
                .execute()
                .value
            let friendIDs = friendships.map { $0.requesterID == myID ? $0.addresseeID : $0.requesterID }

            guard !friendIDs.isEmpty else {
                friends = []
                hasLoaded = true
                errorMessage = nil
                return
            }

            let ids = friendIDs.map(\.uuidString)
            async let profilesRequest: [ProfileRow] = supabase
                .from("profiles")
                .select("id, display_name, color")
                .in("id", values: ids)
                .execute()
                .value
            async let locationsRequest: [FriendLocation] = supabase
                .from("locations")
                .select("user_id, latitude, longitude, heading, updated_at")
                .in("user_id", values: ids)
                .execute()
                .value
            let (profiles, locations) = try await (profilesRequest, locationsRequest)

            let locationByUser = Dictionary(locations.map { ($0.userID, $0) }, uniquingKeysWith: { a, _ in a })
            friends = profiles
                .map { Friend(id: $0.id, name: $0.displayName.isEmpty ? "Friend" : $0.displayName,
                              color: $0.color, location: locationByUser[$0.id]) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            hasLoaded = true
            errorMessage = nil
        } catch {
            hasLoaded = true
            errorMessage = "Couldn't load friends. Pull down to try again."
            print("⚠️ Loading friends failed: \(error)")
        }
    }

    func stop() async {
        listenTask?.cancel()
        listenTask = nil
        if let channel {
            await supabase.removeChannel(channel)
        }
        channel = nil
    }

    // MARK: - Realtime

    private func subscribe() async {
        guard channel == nil else { return }
        let channel = supabase.channel("friend-locations")
        let changes = channel.postgresChange(AnyAction.self, schema: "public", table: "locations")
        do {
            try await channel.subscribeWithError()
        } catch {
            print("⚠️ Realtime subscribe failed: \(error)")
            return
        }
        self.channel = channel

        listenTask = Task { [weak self] in
            for await change in changes {
                guard let self else { return }
                self.apply(change)
            }
        }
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
