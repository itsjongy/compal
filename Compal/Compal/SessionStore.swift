//
//  SessionStore.swift
//  Compal
//
//  Signs the user in and loads their profile.
//
//  On first launch the app creates an anonymous Supabase account, so there's no
//  sign-in screen: the user only picks a display name. The session is saved in
//  the keychain and reused on later launches. (Attaching an email to the
//  anonymous account, so it can be recovered on a new phone, comes later.)
//

import Foundation
import Combine
import Supabase

nonisolated struct Profile: Codable, Equatable, Sendable {
    let id: UUID
    var displayName: String
    var color: String

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case color
    }

    var initials: String {
        let letters = displayName
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

@MainActor
final class SessionStore: ObservableObject {
    enum State: Equatable {
        case loading
        case needsName
        case ready
        case failed(String)
    }

    @Published private(set) var state: State = .loading
    @Published private(set) var profile: Profile?

    /// Colors offered for a new profile (the same palette as the friend avatars).
    static let palette = ["#F77A61", "#857AEB", "#3BAD94", "#F5AB4A", "#4A90D9", "#D96AA7"]

    /// Signs in (reusing the saved session when there is one) and loads the profile.
    func start() async {
        state = .loading
        guard SupabaseConfig.isConfigured else {
            state = .failed("The Supabase key is missing. Add SUPABASE_PUBLISHABLE_KEY to Config/Local.xcconfig and rebuild.")
            return
        }
        do {
            let session = try await validSession()
            let profile = try await fetchProfile(userID: session.user.id)
            self.profile = profile
            state = profile.displayName.trimmingCharacters(in: .whitespaces).isEmpty ? .needsName : .ready
        } catch {
            state = .failed(Self.message(for: error))
        }
    }

    /// Saves the display name (and a color) chosen during onboarding.
    func saveProfile(displayName: String, color: String) async throws {
        guard let id = profile?.id else { return }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let updated: Profile = try await supabase
            .from("profiles")
            .update(["display_name": name, "color": color])
            .eq("id", value: id)
            .select("id, display_name, color")
            .single()
            .execute()
            .value
        profile = updated
        state = .ready
    }

    // MARK: - Private

    /// Returns a usable session: the saved one (refreshed if needed), or a new
    /// anonymous account when there's no saved session or the server no longer
    /// recognizes it. A network failure is passed on instead, so a flaky
    /// connection never replaces the user's account.
    private func validSession() async throws -> Session {
        if supabase.auth.currentSession != nil {
            do {
                return try await supabase.auth.session
            } catch let error as AuthError where Self.sessionIsGone(error) {
                try? await supabase.auth.signOut(scope: .local)
            }
        }
        let session = try await supabase.auth.signInAnonymously()
        // The SDK keeps the session in the keychain and reads it back for every
        // request. If it couldn't be saved (for example, an unsigned build has no
        // keychain access), requests would quietly go out signed-out and the
        // security rules would hide the user's own profile. Fail clearly instead.
        guard supabase.auth.currentSession != nil else { throw SessionError.couldNotSaveSession }
        return session
    }

    private func fetchProfile(userID: UUID) async throws -> Profile {
        try await supabase
            .from("profiles")
            .select("id, display_name, color")
            .eq("id", value: userID)
            .single()
            .execute()
            .value
    }

    private static func sessionIsGone(_ error: AuthError) -> Bool {
        let gone: [ErrorCode] = [.sessionNotFound, .sessionExpired, .refreshTokenNotFound,
                                 .refreshTokenAlreadyUsed, .userNotFound, .badJWT]
        return gone.contains(error.errorCode)
    }

    private enum SessionError: Error {
        case couldNotSaveSession
    }

    private static func message(for error: Error) -> String {
        if case SessionError.couldNotSaveSession = error {
            return "Signed in, but couldn't save the login on this device (keychain unavailable). If you built with code signing turned off, build with signing on."
        }
        if let authError = error as? AuthError, authError.errorCode == .anonymousProviderDisabled {
            return "Anonymous sign-ins are turned off for this Supabase project. Turn them on under Authentication → Sign In / Providers."
        }
        if error is URLError {
            return "Couldn't reach the server. Check your internet connection and try again."
        }
        return error.localizedDescription
    }
}
