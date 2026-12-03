//
//  InviteSheet.swift
//  Compal
//
//  "Invite a friend": shows the user's own invite code (copy, share or text it)
//  and lets them enter a friend's code, by typing or pasting it.
//

import SwiftUI
import UIKit
import MessageUI

struct InviteSheet: View {
    @ObservedObject var friendsStore: FriendsStore
    /// Opens the contact picker + Messages flow with this message.
    let onTextFriend: (String) -> Void
    let onDone: () -> Void

    @State private var enteredCode = ""
    @State private var isRedeeming = false
    @State private var resultMessage: String?
    @State private var resultIsError = false
    @State private var copied = false
    @State private var confirmingNewCode = false
    @FocusState private var codeFieldFocused: Bool

    private var displayCode: String? { friendsStore.inviteCode.map(formatInviteCode) }

    private var inviteMessage: String {
        let code = displayCode ?? ""
        return "Add me on Waypoint so we can find each other! In the app, tap \"Invite a friend\" and enter my code: \(code)"
    }

    /// Letters and digits only; enough to tell whether the Add button should be enabled.
    private var normalizedEntry: String {
        enteredCode.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    myCodeCard
                    enterCodeCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("Invite a friend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done", action: onDone).tint(Theme.ink) }
            }
            .confirmationDialog("Get a new invite code?", isPresented: $confirmingNewCode, titleVisibility: .visible) {
                Button("Get new code", role: .destructive) {
                    Task {
                        do {
                            try await friendsStore.regenerateInviteCode()
                            show("You have a new code. The old one no longer works.", isError: false)
                        } catch {
                            show("Couldn't get a new code. Try again.", isError: true)
                        }
                    }
                }
            } message: {
                Text("Your current code will stop working. People who are already your friends stay friends.")
            }
        }
        .presentationDetents([.large])
        .task { if friendsStore.inviteCode == nil { await friendsStore.loadInviteCode() } }
    }

    // MARK: - Your code

    private var myCodeCard: some View {
        VStack(spacing: 14) {
            Text("YOUR INVITE CODE")
                .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.3)
                .foregroundStyle(Theme.muted)

            Text(displayCode ?? "····-····")
                .font(.system(size: 34, weight: .bold, design: .monospaced))
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
                .accessibilityLabel(displayCode.map { "Your invite code: \($0.map(String.init).joined(separator: " "))" } ?? "Loading invite code")

            Text("Send this code to a friend. When they enter it, you'll see each other on your compasses.")
                .font(.system(size: 13)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button {
                    guard let displayCode else { return }
                    UIPasteboard.general.string = displayCode
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                } label: {
                    pill(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc", filled: true)
                }
                .buttonStyle(.plain)

                ShareLink(item: inviteMessage) {
                    pill("Share", systemImage: "square.and.arrow.up", filled: false)
                }
                .buttonStyle(.plain)

                if MFMessageComposeViewController.canSendText() {
                    Button { onTextFriend(inviteMessage) } label: {
                        pill("Text", systemImage: "message.fill", filled: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .disabled(displayCode == nil)

            Button("Get a new code") { confirmingNewCode = true }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: - Enter a code

    private var enterCodeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HAVE A FRIEND'S CODE?")
                .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.3)
                .foregroundStyle(Theme.muted)

            HStack(spacing: 10) {
                TextField("XXXX-XXXX", text: $enteredCode)
                    .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .submitLabel(.go)
                    .focused($codeFieldFocused)
                    .onSubmit(redeem)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in
                        enteredCode = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
                .tint(Theme.ink)
            }

            Button(action: redeem) {
                Group {
                    if isRedeeming {
                        ProgressView().tint(.white)
                    } else {
                        Text("Add friend").font(.system(size: 16, weight: .bold, design: .rounded))
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(Theme.ink.opacity(normalizedEntry.count >= 8 ? 1 : 0.35), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(normalizedEntry.count < 8 || isRedeeming)

            if let resultMessage {
                Label(resultMessage, systemImage: resultIsError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(resultIsError ? Color(red: 0.97, green: 0.39, blue: 0.35) : Color(red: 0.22, green: 0.62, blue: 0.45))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: - Helpers

    private func redeem() {
        guard normalizedEntry.count >= 8, !isRedeeming else { return }
        isRedeeming = true
        resultMessage = nil
        codeFieldFocused = false
        Task {
            do {
                let result = try await friendsStore.redeem(code: enteredCode)
                enteredCode = ""
                show(result.alreadyFriends
                     ? "You're already friends with \(result.friendName)."
                     : "You and \(result.friendName) are now friends!",
                     isError: false)
            } catch {
                show(error.localizedDescription, isError: true)
            }
            isRedeeming = false
        }
    }

    private func show(_ message: String, isError: Bool) {
        resultMessage = message
        resultIsError = isError
    }

    private func pill(_ title: String, systemImage: String, filled: Bool) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(filled ? .white : Theme.ink)
            .padding(.horizontal, 16).frame(height: 42)
            .background(filled ? Theme.ink : Theme.background, in: Capsule())
    }
}
