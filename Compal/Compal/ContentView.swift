//
//  ContentView.swift
//  Compal
//

import SwiftUI
import CoreLocation
import Combine
import ContactsUI
import MessageUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var session: SessionStore
    @StateObject private var compass = CompassLocationManager()
    @StateObject private var friendsStore = FriendsStore()
    @StateObject private var sharer = LocationSharer()
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedFriendID: UUID?
    @State private var showingFriends = false
    @State private var showingInvite = false
    @State private var showingContactPicker = false
    @State private var showingMessageComposer = false
    @State private var invitePhoneNumber: String?
    @State private var pendingInviteMessage = ""
    @State private var friendPendingRemoval: Friend?
    @State private var friendsError: String?

    private var friends: [Friend] { friendsStore.friends }
    private var friend: Friend? { friends.first { $0.id == selectedFriendID } ?? friends.first }

    /// Miles from me to a friend, or nil until both locations are known.
    private func miles(to friend: Friend) -> Double? {
        guard let me = compass.location, let there = friend.location?.clLocation else { return nil }
        return me.distance(from: there) / 1609.344
    }
    private var distanceMiles: Double? { friend.flatMap(miles(to:)) }
    private var canPoint: Bool { compass.location != nil && friend?.location != nil }
    private var friendBearing: CLLocationDirection {
        guard let location = compass.location, let target = friend?.location?.clLocation else { return 0 }
        let lat1 = location.coordinate.latitude * .pi / 180
        let lat2 = target.coordinate.latitude * .pi / 180
        let deltaLongitude = (target.coordinate.longitude - location.coordinate.longitude) * .pi / 180
        let y = sin(deltaLongitude) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLongitude)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
    private var distanceTint: Color {
        guard let miles = distanceMiles else { return muted }
        if miles < 0.5 { return Color(red: 0.22, green: 0.72, blue: 0.52) }
        if miles < 1.5 { return Color(red: 0.96, green: 0.67, blue: 0.29) }
        return Color(red: 0.97, green: 0.39, blue: 0.35)
    }

    private func formatMiles(_ miles: Double?) -> String {
        guard let miles else { return "—" }
        if miles < 10 { return String(format: "%.1f", miles) }
        return Int(miles.rounded()).formatted(.number.grouping(.automatic))
    }

    private func updatedText(_ date: Date, now: Date = .now) -> String {
        if now.timeIntervalSince(date) < 60 { return "just now" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: now)
    }

    /// Green when the friend's location is fresh (under 10 minutes), gray when stale.
    private func isFresh(_ friend: Friend, now: Date = .now) -> Bool {
        guard let updated = friend.location?.updatedAt else { return false }
        return now.timeIntervalSince(updated) < 600
    }

    var body: some View {
        ZStack {
            Color(red: 0.965, green: 0.957, blue: 0.933).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        if let friend {
                            friendCard(friend)
                        } else {
                            emptyFriendCard
                        }
                        compassCard
                        distanceCard
                        sharingCard
                        updateNote
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 22)
                    .padding(.bottom, 26)
                }
                .refreshable { await reloadFriends() }
                bottomBar
            }
        }
        .preferredColorScheme(.light)
        .sheet(isPresented: $showingFriends) { friendPicker }
        .sheet(isPresented: $showingInvite) {
            InviteSheet(
                friendsStore: friendsStore,
                onTextFriend: { message in
                    pendingInviteMessage = message
                    showingInvite = false
                    // Let the invite sheet finish closing before opening the contact picker.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showingContactPicker = true }
                },
                onDone: { showingInvite = false }
            )
        }
        .sheet(isPresented: $showingContactPicker) {
            ContactPicker { phoneNumber in
                invitePhoneNumber = phoneNumber
                showingContactPicker = false
                if phoneNumber != nil { showingMessageComposer = true }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showingMessageComposer) {
            if let invitePhoneNumber {
                MessageComposer(recipients: [invitePhoneNumber], message: pendingInviteMessage) {
                    showingMessageComposer = false
                }
                .ignoresSafeArea()
            }
        }
        .onAppear { compass.start() }
        .task {
            guard let myID = session.profile?.id else { return }
            await friendsStore.start(myID: myID)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await reloadFriends() } }
        }
        .onChange(of: compass.location) { _, location in
            guard let location, let myID = session.profile?.id else { return }
            Task { await sharer.handle(location, heading: compass.headingTracker.heading, userID: myID) }
        }
    }

    private func reloadFriends() async {
        guard let myID = session.profile?.id else { return }
        await friendsStore.reload(myID: myID)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 9) {
                Image(systemName: "location.north.circle.fill")
                    .font(.system(size: 27, weight: .medium))
                    .foregroundStyle(Color(red: 0.15, green: 0.25, blue: 0.22))
                Text("Compal")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .tracking(-0.7)
                    .foregroundStyle(Color(red: 0.15, green: 0.25, blue: 0.22))
            }
            Spacer()
            Button { showingFriends = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "person.2.fill").font(.system(size: 13, weight: .semibold))
                    Text(friends.count == 1 ? "1 friend" : "\(friends.count) friends").font(.system(size: 13, weight: .semibold))
                    if !friendsStore.incomingRequests.isEmpty {
                        Text("\(friendsStore.incomingRequests.count)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color(red: 0.97, green: 0.39, blue: 0.35), in: Capsule())
                            .accessibilityLabel("\(friendsStore.incomingRequests.count) friend requests")
                    }
                }
                .foregroundStyle(Color(red: 0.20, green: 0.31, blue: 0.28))
                .padding(.horizontal, 13).padding(.vertical, 10)
                .background(.white.opacity(0.8), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 6)
    }

    private func friendCard(_ friend: Friend) -> some View {
        let color = Color(hex: friend.color)
        return TimelineView(.periodic(from: .now, by: 30)) { context in
            let fresh = isFresh(friend, now: context.date)
            let dot = fresh ? Color(red: 0.25, green: 0.75, blue: 0.52) : muted.opacity(0.5)
            HStack(spacing: 13) {
                ZStack(alignment: .bottomTrailing) {
                    Circle().fill(color.opacity(0.16)).frame(width: 54, height: 54)
                        .overlay(Text(friend.initials).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(color))
                    Circle().fill(dot).frame(width: 13, height: 13)
                        .overlay(Circle().stroke(.white, lineWidth: 2)).offset(x: 1, y: 1)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(friend.name).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(ink)
                    HStack(spacing: 5) {
                        Circle().fill(dot).frame(width: 6, height: 6)
                        Text(friend.location.map { "Sharing location · \(updatedText($0.updatedAt, now: context.date))" } ?? "No location shared yet")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(muted)
                    }
                }
                Spacer()
                Button { showingFriends = true } label: {
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(ink.opacity(0.65))
                        .frame(width: 34, height: 34).background(Color.black.opacity(0.045), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private var emptyFriendCard: some View {
        HStack(spacing: 13) {
            Circle().fill(Color.black.opacity(0.05)).frame(width: 54, height: 54)
                .overlay(Image(systemName: "person.fill.questionmark").font(.system(size: 20)).foregroundStyle(muted))
            VStack(alignment: .leading, spacing: 4) {
                Text(friendsStore.hasLoaded ? "No friends yet" : "Loading friends…")
                    .font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(ink)
                Text(friendsStore.errorMessage ?? (friendsStore.hasLoaded ? "Invite someone to see them on your compass." : " "))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(muted)
            }
            Spacer()
        }
        .padding(16).background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var compassCard: some View {
        VStack(spacing: 10) {
            HStack {
                Label("FRIEND COMPASS", systemImage: "safari.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.35)
                    .foregroundStyle(muted)
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(distanceTint).frame(width: 6, height: 6)
                    Text("LIVE DIRECTION").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(0.9).foregroundStyle(muted)
                }
            }
            .padding(.horizontal, 5)

            GeometryReader { geometry in
                let side = min(geometry.size.width, 310.0)
                ZStack {
                    Circle().fill(Color(red: 0.975, green: 0.973, blue: 0.957)).frame(width: side, height: side)
                    Circle().stroke(Color(red: 0.89, green: 0.89, blue: 0.85), lineWidth: 1).frame(width: side * 0.94, height: side * 0.94)
                    Circle().stroke(Color(red: 0.90, green: 0.90, blue: 0.87), style: StrokeStyle(lineWidth: 1, dash: [2, 5])).frame(width: side * 0.72, height: side * 0.72)
                    Circle().stroke(Color(red: 0.90, green: 0.90, blue: 0.87), style: StrokeStyle(lineWidth: 1, dash: [2, 5])).frame(width: side * 0.48, height: side * 0.48)
                    compassTicks(size: side)
                    ForEach(0..<12) { index in
                        let angle = Double(index) * 30
                        Capsule().fill(index.isMultiple(of: 3) ? ink.opacity(0.32) : ink.opacity(0.14))
                            .frame(width: index.isMultiple(of: 3) ? 2 : 1.5, height: index.isMultiple(of: 3) ? 9 : 5)
                            .offset(y: -side * 0.455).rotationEffect(.degrees(angle))
                    }
                    Text("N").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(ink).offset(y: -side * 0.39)
                    Text("E").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(muted).offset(x: side * 0.39)
                    Text("S").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(muted).offset(y: side * 0.39)
                    Text("W").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(muted).offset(x: -side * 0.39)

                    CompassNeedle(heading: compass.headingTracker, bearing: friendBearing,
                                  side: side, tint: distanceTint, ink: ink, canPoint: canPoint)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(height: 310)

            HStack(spacing: 6) {
                Image(systemName: "location.fill").font(.system(size: 10))
                Text("YOUR HEADING").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.1)
                Text("·").font(.system(size: 12, weight: .bold))
                HeadingReadout(heading: compass.headingTracker)
            }
            .foregroundStyle(muted)
            .padding(.horizontal, 13).padding(.vertical, 8)
            .background(Color(red: 0.96, green: 0.96, blue: 0.94), in: Capsule())
        }
        .padding(.horizontal, 17).padding(.top, 17).padding(.bottom, 16)
        .background(.white, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
    }

    private func compassTicks(size: CGFloat) -> some View {
        ZStack {
            ForEach(0..<72) { tick in
                Capsule().fill(tick.isMultiple(of: 6) ? ink.opacity(0.25) : ink.opacity(0.10))
                    .frame(width: tick.isMultiple(of: 6) ? 1.5 : 1, height: tick.isMultiple(of: 6) ? 8 : 4)
                    .offset(y: -size * 0.465).rotationEffect(.degrees(Double(tick) * 5))
            }
        }
    }

    private var distanceCard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("DISTANCE AWAY").font(.system(size: 10, weight: .bold, design: .rounded)).tracking(1.1).foregroundStyle(muted)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(formatMiles(distanceMiles)).font(.system(size: 37, weight: .bold, design: .rounded)).tracking(-1.8).foregroundStyle(distanceTint)
                    Text("mi").font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(muted)
                }
            }
            Spacer()
            Rectangle().fill(Color.black.opacity(0.08)).frame(width: 1, height: 45)
            Spacer()
            VStack(alignment: .leading, spacing: 7) {
                Label(travelLabel, systemImage: (distanceMiles ?? 0) < 2 ? "figure.walk" : "car.fill")
                    .font(.system(size: 10, weight: .bold, design: .rounded)).tracking(0.8).foregroundStyle(muted)
                Text(travelEstimate).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(ink)
            }
            Spacer(minLength: 4)
            ZStack {
                Circle().fill(distanceTint.opacity(0.1)).frame(width: 42, height: 42)
                Image(systemName: "arrow.up.right").font(.system(size: 15, weight: .bold)).foregroundStyle(distanceTint)
            }
        }
        .padding(.horizontal, 19).padding(.vertical, 16)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(alignment: .bottomLeading) {
            Capsule().fill(distanceTint).frame(width: 48, height: 3).padding(.leading, 19).padding(.bottom, 0)
        }
    }

    private var travelLabel: String { (distanceMiles ?? 0) < 2 ? "NEARBY" : "FAR AWAY" }

    private var travelEstimate: String {
        guard let miles = distanceMiles else {
            guard let friend else { return "—" }
            return friend.location == nil ? "No location" : "Finding you…"
        }
        if miles < 2 {
            return "~\(max(1, Int(miles * 20))) min walk"
        }
        // Rough driving time at an average of 45 mph.
        let minutes = Int((miles / 45 * 60).rounded())
        if minutes < 60 { return "~\(minutes) min drive" }
        return "~\(Int((Double(minutes) / 60).rounded())) hr drive"
    }

    private var sharingCard: some View {
        let denied = compass.isAccessDenied
        let sharing = !denied && !sharer.isPaused
        let tint = sharing ? Color(red: 0.25, green: 0.75, blue: 0.52) : muted
        return HStack(spacing: 13) {
            ZStack {
                Circle().fill(tint.opacity(0.14)).frame(width: 42, height: 42)
                Image(systemName: denied ? "location.slash.fill" : (sharing ? "location.fill" : "location.slash"))
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(denied ? "Location access is off" : (sharing ? "Sharing your location" : "Sharing paused"))
                    .font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(ink)
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Text(sharingSubtitle(denied: denied, now: context.date))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if denied {
                Button("Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(ink, in: Capsule())
                .buttonStyle(.plain)
            } else {
                Toggle("Share my location", isOn: Binding(
                    get: { !sharer.isPaused },
                    set: { on in
                        if on {
                            sharer.resume()
                            compass.requestLocation()
                        } else if let myID = session.profile?.id {
                            Task { await sharer.pause(userID: myID) }
                        }
                    }
                ))
                .labelsHidden()
                .tint(Color(red: 0.25, green: 0.75, blue: 0.52))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func sharingSubtitle(denied: Bool, now: Date) -> String {
        if denied { return "Turn on location for this app so friends can find you." }
        if sharer.isPaused { return "Friends can't see where you are." }
        if let error = sharer.errorMessage { return error }
        if let last = sharer.lastUploaded { return "Friends can see you · updated \(updatedText(last, now: now))" }
        return "Waiting for your location…"
    }

    private var updateNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill").font(.system(size: 14)).foregroundStyle(muted.opacity(0.75))
            Text("Distance colors shift from green to amber to coral as your friend gets farther away.")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(muted).lineSpacing(3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5)
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button { showingInvite = true } label: {
                HStack(spacing: 9) {
                    Image(systemName: "person.badge.plus").font(.system(size: 15, weight: .semibold))
                    Text("Invite a friend").font(.system(size: 15, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54)
                .background(ink, in: Capsule())
            }
            .buttonStyle(.plain)
            Button { compass.requestLocation() } label: {
                Image(systemName: "location.north.fill").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(ink).frame(width: 54, height: 54).background(.white, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Update my location")
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 12)
        .background(Color(red: 0.965, green: 0.957, blue: 0.933))
    }

    private var friendPicker: some View {
        NavigationStack {
            List {
                if !friendsStore.incomingRequests.isEmpty {
                    Section("Friend requests") {
                        ForEach(friendsStore.incomingRequests) { request in
                            requestRow(request)
                        }
                    }
                }

                if !friendsStore.outgoingRequests.isEmpty {
                    Section("Pending") {
                        ForEach(friendsStore.outgoingRequests) { request in
                            pendingRow(request)
                        }
                    }
                }

                Section(friendsStore.incomingRequests.isEmpty && friendsStore.outgoingRequests.isEmpty ? "" : "Friends") {
                    if friends.isEmpty {
                        Text(friendsStore.hasLoaded ? "No friends yet. Tap Invite a friend to add someone." : "Loading…")
                            .font(.system(size: 14)).foregroundStyle(muted)
                            .listRowBackground(Color.white)
                    }
                    ForEach(friends) { item in
                        let itemColor = Color(hex: item.color)
                        Button {
                            selectedFriendID = item.id
                            showingFriends = false
                        } label: {
                            HStack(spacing: 12) {
                                Circle().fill(itemColor.opacity(0.16)).frame(width: 44, height: 44)
                                    .overlay(Text(item.initials).font(.system(size: 14, weight: .bold)).foregroundStyle(itemColor))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                                    Text(pickerSubtitle(for: item)).font(.system(size: 12)).foregroundStyle(muted)
                                }
                                Spacer()
                                if item.id == friend?.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(distanceTint) }
                            }.padding(.vertical, 4)
                        }
                        .listRowBackground(Color.white)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            // Not role: .destructive: that role makes the row disappear
                            // right away, before the confirmation dialog is answered.
                            Button("Remove") { friendPendingRemoval = item }.tint(.red)
                        }
                        .contextMenu {
                            Button("Remove friend", systemImage: "person.badge.minus", role: .destructive) { friendPendingRemoval = item }
                        }
                    }
                }

                if let friendsError {
                    Text(friendsError)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(red: 0.97, green: 0.39, blue: 0.35))
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden).background(Color(red: 0.965, green: 0.957, blue: 0.933))
            .refreshable { await reloadFriends() }
            .navigationTitle("Your friends").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showingFriends = false }.tint(ink) } }
            .confirmationDialog(
                "Remove \(friendPendingRemoval?.name ?? "friend")?",
                isPresented: Binding(get: { friendPendingRemoval != nil }, set: { if !$0 { friendPendingRemoval = nil } }),
                titleVisibility: .visible,
                presenting: friendPendingRemoval
            ) { item in
                Button("Remove", role: .destructive) {
                    Task {
                        do {
                            try await friendsStore.remove(item)
                            friendsError = nil
                        } catch {
                            friendsError = "Couldn't remove \(item.name). Try again."
                        }
                    }
                }
            } message: { item in
                Text("You and \(item.name) will stop seeing each other's location. You can add each other again with an invite code.")
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { friendsError = nil }
    }

    private func requestRow(_ request: FriendRequest) -> some View {
        let color = Color(hex: request.color)
        return HStack(spacing: 12) {
            Circle().fill(color.opacity(0.16)).frame(width: 44, height: 44)
                .overlay(Text(request.initials).font(.system(size: 14, weight: .bold)).foregroundStyle(color))
            VStack(alignment: .leading, spacing: 3) {
                Text(request.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                Text("Wants to share locations").font(.system(size: 12)).foregroundStyle(muted)
            }
            Spacer()
            Button {
                Task {
                    do { try await friendsStore.decline(request); friendsError = nil }
                    catch { friendsError = "Couldn't decline \(request.name). Try again." }
                }
            } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(ink.opacity(0.7))
                    .frame(width: 36, height: 36).background(Color.black.opacity(0.05), in: Circle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Decline \(request.name)")
            Button {
                Task {
                    do { try await friendsStore.accept(request); friendsError = nil }
                    catch { friendsError = "Couldn't accept \(request.name). Try again." }
                }
            } label: {
                Text("Accept").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 36).background(ink, in: Capsule())
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.white)
    }

    /// A request the user sent that the other person hasn't accepted yet.
    private func pendingRow(_ request: FriendRequest) -> some View {
        let color = Color(hex: request.color)
        return HStack(spacing: 12) {
            Circle().fill(color.opacity(0.16)).frame(width: 44, height: 44)
                .overlay(Text(request.initials).font(.system(size: 14, weight: .bold)).foregroundStyle(color))
            VStack(alignment: .leading, spacing: 3) {
                Text(request.name).font(.system(size: 16, weight: .semibold)).foregroundStyle(ink)
                Text("Waiting for them to accept").font(.system(size: 12)).foregroundStyle(muted)
            }
            Spacer()
            Text("Pending").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(muted)
                .padding(.horizontal, 12).frame(height: 28).background(Color.black.opacity(0.05), in: Capsule())
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.white)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Cancel") { cancelRequest(request) }.tint(.red)
        }
        .contextMenu {
            Button("Cancel request", systemImage: "xmark.circle", role: .destructive) { cancelRequest(request) }
        }
    }

    private func cancelRequest(_ request: FriendRequest) {
        Task {
            do { try await friendsStore.cancel(request); friendsError = nil }
            catch { friendsError = "Couldn't cancel the request to \(request.name). Try again." }
        }
    }

    private func pickerSubtitle(for item: Friend) -> String {
        guard let location = item.location else { return "No location shared yet" }
        let distance = miles(to: item).map { "\(formatMiles($0)) mi away · " } ?? ""
        return distance + "updated " + updatedText(location.updatedAt)
    }

    private var ink: Color { Color(red: 0.15, green: 0.25, blue: 0.22) }
    private var muted: Color { Color(red: 0.47, green: 0.52, blue: 0.49) }
}

private struct NeedleHead: Shape {
    func path(in rect: CGRect) -> Path {
        let center = rect.midX
        var path = Path()
        path.move(to: CGPoint(x: center, y: rect.minY + rect.height * 0.16))
        path.addLine(to: CGPoint(x: center - 13, y: rect.midY + 7))
        path.addQuadCurve(to: CGPoint(x: center, y: rect.midY + 2), control: CGPoint(x: center - 7, y: rect.midY + 2))
        path.addQuadCurve(to: CGPoint(x: center + 13, y: rect.midY + 7), control: CGPoint(x: center + 7, y: rect.midY + 2))
        path.closeSubpath()
        return path
    }
}

private struct NeedleTail: Shape {
    func path(in rect: CGRect) -> Path {
        let center = rect.midX
        var path = Path()
        path.move(to: CGPoint(x: center, y: rect.maxY - rect.height * 0.18))
        path.addLine(to: CGPoint(x: center - 10, y: rect.midY - 3))
        path.addQuadCurve(to: CGPoint(x: center, y: rect.midY + 2), control: CGPoint(x: center - 6, y: rect.midY + 2))
        path.addQuadCurve(to: CGPoint(x: center + 10, y: rect.midY - 3), control: CGPoint(x: center + 6, y: rect.midY + 2))
        path.closeSubpath()
        return path
    }
}

private struct ContactPicker: UIViewControllerRepresentable {
    let onPick: (String?) -> Void

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        return picker
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onPick: (String?) -> Void
        init(onPick: @escaping (String?) -> Void) { self.onPick = onPick }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            guard let phone = contactProperty.value as? CNPhoneNumber else {
                onPick(nil)
                return
            }
            onPick(phone.stringValue)
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { onPick(nil) }
    }
}

private struct MessageComposer: UIViewControllerRepresentable {
    let recipients: [String]
    let message: String
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.recipients = recipients
        composer.body = message
        composer.messageComposeDelegate = context.coordinator
        return composer
    }

    func updateUIViewController(_ controller: MFMessageComposeViewController, context: Context) { }

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            controller.dismiss(animated: true, completion: onFinish)
        }
    }
}

@MainActor
private final class CompassLocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// The heading changes several times a second, so it's published separately:
    /// only the needle and the heading label observe it, not the whole screen
    /// (re-rendering everything on each reading made the friends list stutter).
    let headingTracker = HeadingTracker()
    @Published var location: CLLocation?
    @Published private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    private let manager = CLLocationManager()

    var isAccessDenied: Bool { authorizationStatus == .denied || authorizationStatus == .restricted }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.headingFilter = 2
        authorizationStatus = manager.authorizationStatus
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
            manager.startUpdatingHeading()
        }
    }

    func start() {
        guard CLLocationManager.locationServicesEnabled() else { return }
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingHeading()
        manager.startUpdatingLocation()
    }

    func requestLocation() {
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        headingTracker.heading = value
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        location = locations.last
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { }
}

/// The device's compass heading in degrees (0 = true north).
@MainActor
private final class HeadingTracker: ObservableObject {
    @Published var heading: CLLocationDirection = 0

    var cardinalDirection: String {
        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return directions[Int(((heading + 22.5).truncatingRemainder(dividingBy: 360)) / 45)]
    }
}

/// The needle on the compass dial. Observes the heading itself so heading updates
/// redraw only the needle.
private struct CompassNeedle: View {
    @ObservedObject var heading: HeadingTracker
    let bearing: CLLocationDirection
    let side: CGFloat
    let tint: Color
    let ink: Color
    let canPoint: Bool

    /// The needle's rotation in degrees. Not wrapped to 0–360, so it can always turn
    /// the short way (e.g. 359° → 361° instead of spinning back to 1°).
    @State private var angle: Double = 0

    var body: some View {
        // Keep every needle layer in the compass' square coordinate space so it
        // rotates around the center instead of using Path's off-center bounds.
        ZStack {
            Capsule().fill(tint.opacity(0.12))
                .frame(width: 32, height: side * 0.32)
                .offset(y: -side * 0.16)
            NeedleHead().fill(tint)
            NeedleTail().fill(ink.opacity(0.18))
            Circle().fill(.white).frame(width: 26, height: 26).overlay(Circle().stroke(ink.opacity(0.12), lineWidth: 1))
            Circle().fill(tint).frame(width: 9, height: 9)
        }
        .frame(width: side, height: side)
        .opacity(canPoint ? 1 : 0.25)
        .rotationEffect(.degrees(angle))
        .shadow(color: tint.opacity(0.16), radius: 12, y: 5)
        .onAppear { angle = bearing - heading.heading }
        .onChange(of: heading.heading) { turn(.easeInOut(duration: 0.4)) }
        .onChange(of: bearing) { turn(.spring(response: 0.5, dampingFraction: 0.75)) }
    }

    /// Turns the needle to point at the friend by the shortest way around the dial.
    private func turn(_ animation: Animation) {
        // remainder(_:_:) gives the difference in -180...180.
        let delta = remainder(bearing - heading.heading - angle, 360)
        guard abs(delta) > 0.01 else { return }
        withAnimation(animation) { angle += delta }
    }
}

/// "42° NE", updated with the heading.
private struct HeadingReadout: View {
    @ObservedObject var heading: HeadingTracker

    var body: some View {
        Text("\(Int(heading.heading.rounded()))° \(heading.cardinalDirection)")
            .font(.system(size: 11, weight: .semibold, design: .rounded))
    }
}

#Preview {
    ContentView()
        .environmentObject(SessionStore())
}

