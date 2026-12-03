//
//  LocationSharer.swift
//  Compal
//
//  Uploads the user's own location to Supabase while the app is open, so
//  friends can see them on their compass.
//
//  To save battery and database writes it uploads at most every 15 seconds,
//  and only after moving at least 10 m, plus a check-in every 60 seconds so
//  friends see the location as fresh. Readings worse than 100 m are skipped.
//  The server stamps updated_at (see the locations_set_updated_at trigger).
//
//  Pausing deletes the user's row, so friends see "No location shared yet".
//

import Foundation
import Combine
import CoreLocation
import Supabase

private nonisolated struct LocationUpload: Encodable, Sendable {
    let userID: UUID
    let latitude: Double
    let longitude: Double
    let heading: Double?
    let accuracy: Double

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case latitude, longitude, heading, accuracy
    }
}

@MainActor
final class LocationSharer: ObservableObject {
    private static let pausedKey = "locationSharingPaused"
    private static let minimumInterval: TimeInterval = 15
    private static let minimumDistance: CLLocationDistance = 10
    private static let checkInInterval: TimeInterval = 60
    private static let worstUsableAccuracy: CLLocationAccuracy = 100

    @Published private(set) var isPaused = UserDefaults.standard.bool(forKey: LocationSharer.pausedKey)
    @Published private(set) var lastUploaded: Date?
    @Published private(set) var errorMessage: String?

    private var lastUploadedLocation: CLLocation?
    private var isUploading = false

    /// Call with every new location fix. Uploads when it's due.
    func handle(_ location: CLLocation, heading: CLLocationDirection?, userID: UUID) async {
        guard !isPaused, !isUploading else { return }
        guard location.horizontalAccuracy >= 0, location.horizontalAccuracy <= Self.worstUsableAccuracy else { return }

        let now = Date()
        if let lastUploaded, let lastUploadedLocation {
            let elapsed = now.timeIntervalSince(lastUploaded)
            let moved = location.distance(from: lastUploadedLocation)
            let dueForMove = moved >= Self.minimumDistance && elapsed >= Self.minimumInterval
            let dueForCheckIn = elapsed >= Self.checkInInterval
            guard dueForMove || dueForCheckIn else { return }
        }

        isUploading = true
        defer { isUploading = false }
        let upload = LocationUpload(
            userID: userID,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            heading: heading,
            accuracy: location.horizontalAccuracy
        )
        do {
            try await supabase
                .from("locations")
                .upsert(upload, onConflict: "user_id")
                .execute()
            // Ignore the result if sharing was paused while the upload was in flight.
            guard !isPaused else { return }
            lastUploaded = now
            lastUploadedLocation = location
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't update your location. Retrying…"
            print("⚠️ Location upload failed: \(error)")
        }
    }

    /// Stops sharing and removes the user's location from Supabase.
    func pause(userID: UUID) async {
        setPaused(true)
        lastUploaded = nil
        lastUploadedLocation = nil
        do {
            try await supabase
                .from("locations")
                .delete()
                .eq("user_id", value: userID)
                .execute()
            errorMessage = nil
        } catch {
            errorMessage = "Paused, but couldn't remove your last location. Friends may still see it."
            print("⚠️ Removing location failed: \(error)")
        }
    }

    /// Resumes sharing; the next location fix is uploaded right away.
    func resume() {
        setPaused(false)
        lastUploaded = nil
        lastUploadedLocation = nil
        errorMessage = nil
    }

    private func setPaused(_ paused: Bool) {
        isPaused = paused
        UserDefaults.standard.set(paused, forKey: Self.pausedKey)
    }
}
