# Compal: steps to finish

What's left to make Compal a working app, in order. Each section depends on the ones before it. Check items off as you go.

---

## 1. Fix the build ✅

- [x] Add the supabase-swift package to the Compal target (pinned in `Package.resolved`).
- [x] Move the Supabase publishable key out of `Supabase.swift` and into `Config/Local.xcconfig` (read through Info.plist as `SupabasePublishableKey`).
- [x] Add `NSContactsUsageDescription` to `Info.plist`.
- [x] **You:** build and run once on your iPhone from Xcode to confirm device signing still works.
- [ ] **You:** commit the changes, including `Compal.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.
- [ ] **You:** send the publishable key to teammates so they can add it to their own `Local.xcconfig` (see `SETUP.md`).

## 2. Backend (Supabase)

- [x] **Database setup written:** `supabase/migrations/20261202000000_init.sql` creates the `profiles`, `friendships` and `locations` tables, Row Level Security, Realtime on `locations`, and the friend-request functions (`send_friend_request`, `accept_friend_request`, `remove_friendship`). Tested against a local Postgres.
- [x] **Applied to the Supabase project** with the CLI (`supabase db push --remote`). The repo is linked to project `ukepwxykdmblfmqbnrzq`; future database changes go in `supabase/migrations/` and are applied the same way.
- [x] **Checked:** **Table Editor** shows `profiles`, `friendships` and `locations`, each without an "RLS disabled" warning. **Database → Publications → supabase_realtime** lists `locations`.
- [x] **Decided: anonymous sign-in now, email later.** Phone sign-in needs a paid SMS service (Twilio), so it's skipped for now. Friends will connect through invite links/codes (step 4) instead of phone numbers.
- [x] **Claude: sign-in in the app.** `SessionStore.swift` creates an anonymous account on first launch and reuses it afterwards; `RootView.swift` shows loading → pick a name and color → compass, or an error screen with "Try again".
- [ ] **You: turn on anonymous sign-ins.** Dashboard → **Authentication → Sign In / Providers** → turn on **Allow anonymous sign-ins** → **Save**. Leave **Allow new users to sign up** on.
- [ ] **You: test it.** Run the app on your iPhone: it should ask for your name, then show the compass. Relaunching should go straight to the compass.
- [ ] **Later: attach an email to the account** so it can be recovered on a new phone (`supabase.auth.updateUser(email:)` plus a 6-digit code). Needs the email templates changed to send a code (`{{ .Token }}`) and, before real users, a custom email sender such as Resend, because Supabase's built-in sender allows only a few emails per hour.
- [ ] **Later: CAPTCHA for anonymous sign-ups** (Authentication → Attack Protection) to stop scripted account creation. Supabase limits anonymous sign-ups to 30 per hour per IP address by default.
- [x] **Claude: Realtime subscription** to friends' rows in `locations` (in `FriendsStore.swift`).

## 3. Location sharing

- [x] Upload your own location while the app is open (`LocationSharer.swift`): at most every 15 seconds and only after moving 10 m, plus a check-in every 60 seconds; readings worse than 100 m are skipped.
- [x] The server stamps `updated_at` (migration `20261203000000_locations_server_timestamp.sql`), so a wrong phone clock can't fake freshness.
- [x] Sharing card with an on/off switch. Turning it off deletes your row from `locations`. If location permission is off, the card says so and links to Settings.
- [x] Decided: share only while the app is open for now.
- [ ] **You: test it on your iPhone** (see below in the chat / ask Claude to check that your location reached Supabase).
- [ ] **Later: background sharing.** Needs "Always" permission, the `location` background mode, `NSLocationAlwaysAndWhenInUseUsageDescription`, and battery-friendly updates (significant-change or visits monitoring). The `remote-notification` background mode is on but unused.

## 4. Friends

- [x] Replace the hardcoded friends with accepted friends from Supabase (`FriendsStore.swift`), with live location updates over Realtime, pull-to-refresh, and a reload when the app comes back to the foreground.
- [x] Make the header count real.
- [x] Work out "updated" times from `updated_at` (refreshes every 30 seconds; the status dot turns gray after 10 minutes).
- [x] Calculate distances in the friend picker from live locations.
- [x] Dummy friends for testing: `supabase/scripts/dummy_users.sql` (Maya in SF and Jordan in LA as accepted friends, Sam in NYC as a pending request).
- [x] Invite codes (migration `20261203010000_invite_codes.sql`): every user has a permanent 8-character code (shown as XXXX-XXXX) that only they can read. Entering a friend's code, typed or pasted, makes you friends right away. "Get a new code" cancels the old one.
- [x] Invite screen (`InviteSheet.swift`): your code with Copy / Share / Text, plus "Have a friend's code?" with a paste button.
- [x] Friend requests list in the friends sheet with Accept / Decline, and a red badge on the header button.
- [x] Remove a friend: swipe left (or long-press) in the friends list, with confirmation.
- [x] Friendships are live over Realtime: a new friend or request shows up without refreshing.
- [ ] Block a friend (not built; removing is enough for now).
- [ ] Tappable invite links (needs a website and the paid Apple Developer Program for universal links).

## 5. Bugs and cleanup in the current code

- [x] `ContentView.swift`: "Sharing location · (friend.updated)" is missing a backslash, so the literal text shows instead of the time.
- [ ] Pick one name: the UI and invite text say "waypoint"/"Waypoint", the project says "Compal".
- [ ] Remove the unused SwiftData template code (`Item.swift` and the `ModelContainer` in `CompalApp.swift`).
- [ ] The arrow in the distance card always points up-right (`arrow.up.right`). Rotate it to the friend's real direction or use a static icon.
- [x] Improve the walk estimate: walking time under 2 miles, rough driving time (45 mph) beyond that.
- [x] Add an empty state. `friends[selectedFriend]` crashes when the list is empty.
- [x] Show a message when location permission is denied (the sharing card shows it, with a Settings button).
- [ ] Prompt for compass calibration and check heading accuracy, so the needle isn't silently wrong.

## 6. Tests

- [ ] Move the bearing, distance and cardinal-direction math out of the view and unit-test it in `CompalTests` (currently just the template example).
