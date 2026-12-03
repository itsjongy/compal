//
//  RootView.swift
//  Compal
//
//  Chooses the first screen: loading, pick-a-name onboarding, or the compass.
//

import SwiftUI

struct RootView: View {
    @EnvironmentObject private var session: SessionStore

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                LoadingView()
            case .needsName:
                OnboardingView()
            case .ready:
                ContentView()
            case .failed(let message):
                SignInErrorView(message: message)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.state)
        .task { await session.start() }
    }
}

// MARK: - Shared styling

enum Theme {
    static let background = Color(red: 0.965, green: 0.957, blue: 0.933)
    static let ink = Color(red: 0.15, green: 0.25, blue: 0.22)
    static let muted = Color(red: 0.47, green: 0.52, blue: 0.49)
}

extension Color {
    /// Creates a color from a "#RRGGBB" string; falls back to gray.
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else {
            self = .gray
            return
        }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

// MARK: - Loading

private struct LoadingView: View {
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "location.north.circle.fill")
                    .font(.system(size: 54, weight: .medium))
                    .foregroundStyle(Theme.ink)
                ProgressView().tint(Theme.ink)
            }
        }
    }
}

// MARK: - Error

private struct SignInErrorView: View {
    @EnvironmentObject private var session: SessionStore
    let message: String

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Color(red: 0.97, green: 0.39, blue: 0.35))
                Text("Couldn't sign in")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text(message)
                    .font(.system(size: 14))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 32)
                Button {
                    Task { await session.start() }
                } label: {
                    Text("Try again")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 200, height: 50)
                        .background(Theme.ink, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
    }
}

// MARK: - Onboarding

private struct OnboardingView: View {
    @EnvironmentObject private var session: SessionStore
    @State private var name = ""
    @State private var color = SessionStore.palette.randomElement() ?? "#F77A61"
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var initials: String {
        let letters = trimmedName.split(separator: " ").prefix(2).compactMap(\.first)
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
                .onTapGesture { nameFocused = false }
            VStack(spacing: 22) {
                Spacer()
                Circle()
                    .fill(Color(hex: color).opacity(0.16))
                    .frame(width: 96, height: 96)
                    .overlay(
                        Text(initials)
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: color))
                    )
                VStack(spacing: 8) {
                    Text("What should friends call you?")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("Friends see this name and color on their compass.")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.center)

                TextField("Your name", text: $name)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .textContentType(.givenName)
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit(save)
                    .padding(.horizontal, 18)
                    .frame(height: 54)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.horizontal, 28)

                HStack(spacing: 14) {
                    ForEach(SessionStore.palette, id: \.self) { option in
                        Button { color = option } label: {
                            Circle()
                                .fill(Color(hex: option))
                                .frame(width: 30, height: 30)
                                .overlay(Circle().stroke(.white, lineWidth: color == option ? 3 : 0))
                                .shadow(color: color == option ? Color(hex: option).opacity(0.5) : .clear, radius: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Color \(option)")
                        .accessibilityAddTraits(color == option ? .isSelected : [])
                    }
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(red: 0.97, green: 0.39, blue: 0.35))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                Spacer()

                Button(action: save) {
                    Group {
                        if isSaving {
                            ProgressView().tint(.white)
                        } else {
                            Text("Continue")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.ink.opacity(trimmedName.isEmpty ? 0.35 : 1), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(trimmedName.isEmpty || isSaving)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
        }
        .preferredColorScheme(.light)
        .onAppear { nameFocused = true }
    }

    private func save() {
        guard !trimmedName.isEmpty, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await session.saveProfile(displayName: trimmedName, color: color)
            } catch {
                errorMessage = "Couldn't save your name. Check your connection and try again."
            }
            isSaving = false
        }
    }
}
