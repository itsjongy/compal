# Running and testing Compal

This guide takes you from a fresh clone to a running app, either in the **iOS Simulator** (no phone needed) or on **your own iPhone**, and then walks through testing every feature.

- [1. Requirements](#1-requirements)
- [2. One-time setup](#2-one-time-setup)
- [3. Option A: Run in the simulator](#3-option-a-run-in-the-simulator)
- [4. Option B: Run on your own iPhone](#4-option-b-run-on-your-own-iphone)
- [5. Installing on someone else's iPhone](#5-installing-on-someone-elses-iphone)
- [6. Testing the app](#6-testing-the-app)
- [7. Troubleshooting](#7-troubleshooting)

---

## 1. Requirements

| | Simulator | Your iPhone |
| --- | --- | --- |
| Mac with **Xcode 26.4** or later | ✅ | ✅ |
| **iOS 26.4** simulator runtime (comes with Xcode) | ✅ | |
| iPhone running **iOS 26.4** or later, plus a cable | | ✅ |
| **Apple ID** signed into Xcode (a free one works) | Not needed | ✅ |
| The project's Supabase **publishable key** (ask a teammate) | ✅ | ✅ |
| Internet connection | ✅ | ✅ |

> The simulator is quickest for checking screens and friend features. Use a real iPhone to test the compass: the simulator has no compass, so the needle never turns when you "move".

---

## 2. One-time setup

Do this once per Mac.

### 2.1 Install Xcode
1. Install **Xcode** from the Mac App Store and open it once so it finishes installing its components.
2. Make sure the iOS simulator runtime is installed: **Xcode → Settings → Components**. If **iOS 26.4** (or later) isn't listed as installed, click **Get** next to it.
3. **(iPhone only)** Go to **Xcode → Settings → Accounts**, click **+**, choose **Apple ID** and sign in. A free Apple ID shows up as a "Personal Team".

### 2.2 Clone the repo
```bash
git clone https://github.com/<your-username>/compal.git
cd compal
```

### 2.3 Create your local settings file
1. Copy the example file:
   ```bash
   cp Compal/Config/Local.xcconfig.example Compal/Config/Local.xcconfig
   ```
2. Open `Compal/Config/Local.xcconfig` and fill in your values:
   ```
   DEVELOPMENT_TEAM = AB12CD34EF
   BUNDLE_ID_PREFIX = com.yourname.dev
   SUPABASE_PUBLISHABLE_KEY = sb_publishable_...
   ```
   - **`DEVELOPMENT_TEAM`:** your 10-character Team ID. In Xcode, go to **Settings → Accounts**, select your Apple ID, then your team, and copy the ID. **Simulator only?** Leave it empty (`DEVELOPMENT_TEAM =`); the simulator doesn't need signing.
   - **`BUNDLE_ID_PREFIX`:** anything unique to you, like `com.yourname.dev`. The app's bundle ID becomes `<prefix>.Compal`. Apple ignores capitalization, so if Xcode says the ID is "not available", pick something more unusual.
   - **`SUPABASE_PUBLISHABLE_KEY`:** ask a teammate, or, if you have access to the Supabase project, copy it from the dashboard under **Project Settings → API Keys**. Use the **publishable** key (starts with `sb_publishable_`). Never use the secret or `service_role` key.

Git ignores `Local.xcconfig`, so your settings never overwrite anyone else's.

> **Don't change "Team" or "Bundle Identifier" in Xcode's Signing & Capabilities tab.** That writes your personal values into the shared project file. Edit `Local.xcconfig` instead. Seeing `$(BUNDLE_ID_PREFIX).Compal` in that tab is normal.

### 2.4 Open the project and download packages
1. Open `Compal/Compal.xcodeproj` (double-click it, or run `open Compal/Compal.xcodeproj`).
2. Wait for Xcode to download the Swift packages (the Supabase SDK and its dependencies). Progress shows at the top of the window and under **Package Dependencies** in the sidebar. The first time takes a minute or two.
3. Make sure the **Compal** scheme is selected in the toolbar, next to the device menu.

### 2.5 Supabase project (already done for the shared project)
The app talks to the team's shared Supabase project, which is already set up. You only need this if you're setting up a new Supabase project or sign-in fails:
- **Anonymous sign-ins must be on:** dashboard → **Authentication → Sign In / Providers** → **Allow anonymous sign-ins** → **Save**.
- **Database tables must exist:** apply the migrations with the [Supabase CLI](https://supabase.com/docs/guides/cli) from the repo root:
  ```bash
  supabase link --project-ref <project-ref>
  supabase db push
  ```

---

## 3. Option A: Run in the simulator

1. In the device menu at the top of the Xcode window, pick an iPhone simulator under **iOS Simulators**, for example **iPhone 17**.
2. Press **⌘R** (or the ▶ button). Xcode builds the app, opens the Simulator app and launches Compal.
3. When asked, allow location access with **Allow While Using App**.
4. Give the simulator a location: in the Simulator app's menu bar, choose **Features → Location** and pick one:
   - **Apple** or **Custom Location…** (enter a latitude and longitude) for a fixed spot.
   - **City Walk**, **City Run** or **Freeway Drive** for a moving location, to watch distance and updates change.

What's different in the simulator:
- **No compass.** Your heading stays at `0° N`, so the needle points as if you're always facing north. Distance and direction are still correct for that heading.
- **No texting.** The **Text** button for invite codes is hidden. Use **Copy** or **Share** instead.
- **Each simulator is a separate user.** Every simulator device gets its own account on first launch, which makes it easy to test with several "people" (see [6.3](#63-add-a-friend-with-an-invite-code)).
- **Starting over:** to get a brand-new account, choose **Device → Erase All Content and Settings…** in the Simulator menu bar. Deleting the app alone may keep the old account, because the sign-in is saved in the keychain.

---

## 4. Option B: Run on your own iPhone

Make sure `DEVELOPMENT_TEAM` is set in `Local.xcconfig` (see [2.3](#23-create-your-local-settings-file)).

### 4.1 Connect the phone
1. Plug your iPhone into your Mac with a cable and unlock it.
2. On the iPhone, tap **Trust This Computer** and enter your passcode.

### 4.2 Turn on Developer Mode (on the iPhone)
1. Go to **Settings → Privacy & Security → Developer Mode**. It's near the bottom.
   - If it isn't there, do step 4.3 once. Xcode trying to run on the phone makes the option appear.
2. Switch it on and tap **Restart**.
3. After the restart, unlock the phone and tap **Turn On** to confirm.

### 4.3 Run the app from Xcode
1. In the device menu at the top of the Xcode window, pick **your iPhone** (under **iOS Devices**, not "Any iOS Device").
2. Press **⌘R**.
   - The first time, Xcode registers the phone with your Apple ID and creates a signing profile. This can take a few minutes. If Xcode says the phone is still preparing, wait for it to finish.

### 4.4 Trust yourself as a developer (on the iPhone, first time only)
The first launch is blocked with a message that apps from this developer aren't allowed. To fix it:
1. Go to **Settings → General → VPN & Device Management**.
2. Under **Developer App**, tap **Apple Development: <your Apple ID>**.
3. Tap **Trust**, then **Trust** again. The phone needs internet for this.
4. Open **Compal** from the home screen, or press **⌘R** again in Xcode.
5. When asked, allow location access with **Allow While Using App**.

### 4.5 Wireless runs (optional)
After the first cable run, you can run without the cable: in Xcode, go to **Window → Devices and Simulators**, select your iPhone and check **Connect via network**. The phone must be on the same Wi-Fi as your Mac.

### Limits with a free Apple ID
- **The app expires after 7 days.** After that it won't open. Plug the phone back in and press **⌘R** to renew it.
- **Only a few devices per account.** Free accounts can only install on a few iPhones. For more people, have each person follow this guide with their own Apple ID, or join the paid Apple Developer Program ($99/year).
- **No iCloud or push notifications.** Free teams can't use those, so they're turned off in `Compal/Compal/Compal.entitlements`.

---

## 5. Installing on someone else's iPhone

If a friend hands you their phone, follow [Option B](#4-option-b-run-on-your-own-iphone) with **their** iPhone plugged into **your** Mac. The app is signed with your Apple ID, so their phone counts toward your device limit, the app expires on their phone after 7 days, and in step 4.4 they trust **your** Apple ID on their phone.

If they have their own Mac, it's simpler for them to clone the repo and follow this guide with their own Apple ID and `Local.xcconfig`.

---

## 6. Testing the app

Work through these in order. Everything except the compass needle can be tested in the simulator.

### 6.1 First launch and sign-in
1. Launch the app. You see a short loading screen, then **"What should friends call you?"**
2. Enter a name, pick a color and tap **Continue**. The compass screen appears.
3. Quit the app (swipe it away in the app switcher) and open it again. It should go straight to the compass without asking for your name.

If you see **"Couldn't sign in"**, check [Troubleshooting](#7-troubleshooting).

### 6.2 Location sharing
1. Allow location access when asked. The sharing card near the bottom says you're sharing your location.
2. Tap the location button (**Update my location**) to send your position right away.
3. Turn the sharing switch **off**: your location is deleted from the server and friends stop seeing you. Turn it back **on** to resume.
4. To check the permission message, deny location in **Settings → Privacy & Security → Location Services → Compal**. The card should say location is off and offer a **Settings** button.

**Checking the server (optional, needs Supabase dashboard access):** open **Table Editor → locations**. Your row's `updated_at` changes about every 15 to 60 seconds while the app is open.

### 6.3 Add a friend with an invite code
You need two users. Any two of these work: your iPhone, a simulator, a second simulator, or a teammate's phone.

**Two simulators on one Mac:**
1. Run the app on the first simulator (e.g. **iPhone 17**) and finish setup.
2. Pick a different simulator in the device menu (e.g. **iPhone 17 Pro**) and press **⌘R** again. Xcode stops the app on the first simulator, but it stays installed: click the first simulator window and open Compal from its home screen. Now both are running.
3. Give each simulator a different location (**Features → Location → Custom Location…**) so the distance is easy to check, for example `37.7796, -122.4184` (San Francisco) and `34.0522, -118.2437` (Los Angeles), about 350 miles apart.

**Then, on the two devices:**
1. On device 1, tap **Invite a friend** and tap **Copy** next to your code (it looks like `ABCD-2345`).
2. On device 2, tap **Invite a friend**, type the code under **Have a friend's code?**, or tap the box and choose **Paste**, then tap **Add friend**. To paste between simulators, copy on one, then paste on the other: the Mac's clipboard is shared with all simulators.
   - Device 2 shows **"Friend request sent to …"**. In its friends list (the people icon in the header), device 1 appears under **Pending**.
   - Device 1 gets a red badge on the friends button, without refreshing. Its friends list shows device 2 under **Friend requests**.
3. On device 1, open the friends list and tap **Accept**. Both devices now show each other under **Friends**. The compass points toward the other person, with the distance and a walking or driving estimate.
4. Move one device (change its simulator location, or walk around with the phone). The other device's distance and "updated" time change within about 15 to 60 seconds.

Also try:
- Entering the same code again while the request is pending: **"You've already sent … a friend request."**
- Entering the code of someone who's already your friend: **"You've already added … as a friend."**
- If device 1 has a pending request from device 2 and enters device 2's code, they become friends right away (both asked).
- **Get a new code** on the invite screen: the old code stops working, and existing friends stay friends.
- Entering a wrong code, an old code, or your own code: you get an error message.

### 6.4 Friends list, requests and removing friends
1. Tap the friends button in the header (the people icon) to open the friends list. Tap a friend to point the compass at them.
2. **Remove a friend:** swipe left on them (or long-press) and tap **Remove**, then confirm. They disappear from both devices.
3. **Friend requests:** if someone has sent you a request, a red badge shows on the friends button. Open the list and tap **Accept** or the **✕** to decline.
4. **Cancel a request you sent:** under **Pending**, swipe left on the person (or long-press) and tap **Cancel**. It disappears from the other person's requests too.
5. **Empty state:** with no friends, the compass screen shows a placeholder instead of a friend.

### 6.5 The compass (real iPhone only)
1. Hold the phone flat and turn slowly in a circle. **Your heading** (e.g. `42° NE`) changes and the needle keeps pointing at the same spot.
2. The needle and distance turn **green** under 0.5 mi, **amber** under 1.5 mi, and **coral** farther away.
3. If the needle seems wrong, move away from metal and magnets and wave the phone in a figure-eight to recalibrate the compass.

### 6.6 Unit and UI tests
Press **⌘U** in Xcode with a simulator selected to run the test targets in `Compal/CompalTests` and `Compal/CompalUITests`. Results show in the **Test navigator** (⌘6).

---

## 7. Troubleshooting

| Message | Fix |
| --- | --- |
| **"No such module 'Supabase'"** | Xcode hasn't downloaded the packages yet. Choose **File → Packages → Resolve Package Versions**, wait for it to finish, then build again. If that fails, try **File → Packages → Reset Package Caches**. |
| **"⚠️ SUPABASE_PUBLISHABLE_KEY is not set" in the console** | Add `SUPABASE_PUBLISHABLE_KEY = …` to `Compal/Config/Local.xcconfig` (see [2.3](#23-create-your-local-settings-file)), then do **Product → Clean Build Folder** (⇧⌘K) and run again. |
| **"Couldn't sign in" in the app** | Check the device has internet and the publishable key is correct. If it still fails, anonymous sign-ins may be off in Supabase (see [2.5](#25-supabase-project-already-done-for-the-shared-project)). Tap **Try again** after fixing. |
| **No simulators in the device menu / "iOS 26.4 is not installed"** | Install the simulator runtime in **Xcode → Settings → Components**. |
| **"Signing for 'Compal' requires a development team"** | You're building for a real iPhone without a team. Set `DEVELOPMENT_TEAM` in `Local.xcconfig`, then close and reopen the project. |
| **"Personal development teams … do not support the iCloud capability"** | Make sure `Compal/Compal/Compal.entitlements` is empty (`<dict/>`), and that iCloud or Push Notifications wasn't re-added in Signing & Capabilities. |
| **"The app identifier … cannot be registered … not available"** | Someone, maybe you in an earlier attempt, already used that bundle ID. Change `BUNDLE_ID_PREFIX` in `Local.xcconfig` to something more unique, then close and reopen the project. |
| **"Your team has no devices from which to generate a provisioning profile"** | The iPhone isn't registered yet. Make sure it's plugged in and unlocked, Developer Mode is on, and the iPhone (not "Any iOS Device") is selected in Xcode. Then press ⌘R again. |
| **"Developer Mode disabled"** | Turn on Developer Mode on the phone ([4.2](#42-turn-on-developer-mode-on-the-iphone)). |
| **"Does not allow apps from this developer" / "Untrusted Developer"** | Trust the developer on the phone ([4.4](#44-trust-yourself-as-a-developer-on-the-iphone-first-time-only)). |
| **The app stopped opening after a week** | The free signing expired. Plug in the phone and press ⌘R. |
| **Friend's location never shows / distance is blank** | Make sure both devices allowed location access, sharing is switched on, and (in the simulator) a location is set under **Features → Location**. |
| **"cannot add handler to 0 from 0 - dropping" in the console** | Harmless log noise from Apple's animation system. Ignore it. |
