# Running Compal on an iPhone

This guide covers two situations:

- **[A. Put the app on someone else's iPhone from your Mac](#a-put-the-app-on-someone-elses-iphone-from-your-mac)**: a friend hands you their phone, you plug it in and install the app.
- **[B. A teammate builds the app on their own Mac](#b-a-teammate-builds-the-app-on-their-own-mac)**: they clone the repo and run it with their own Apple ID.

> **Note:** For now the friends in the app are sample people with fixed locations. Installing the app on two phones won't make them find each other yet.

---

## Before you start (one time per Mac)

1. Install **Xcode** from the Mac App Store and open it once so it can finish installing its components.
2. In Xcode, go to **Settings → Accounts**, click **+** and sign in with your Apple ID. A free Apple ID works. It shows up as a "Personal Team".
3. Set up your local settings file:
   1. Copy `Compal/Config/Local.xcconfig.example` to `Compal/Config/Local.xcconfig`.
   2. Fill in your values:
      ```
      DEVELOPMENT_TEAM = YOUR_TEAM_ID
      BUNDLE_ID_PREFIX = com.yourname.dev
      SUPABASE_PUBLISHABLE_KEY = sb_publishable_...
      ```
      - **Team ID:** in Xcode, go to **Settings → Accounts**, select your team, and copy the ID shown. It's 10 characters, like `AB12CD34EF`.
      - **Bundle ID prefix:** anything unique to you. The app's bundle ID becomes `<prefix>.Compal`. Apple ignores capitalization, so if it says the ID is "not available", pick something more unusual.
      - **Supabase key:** ask the project owner for it, or, if you have access to the Supabase project, copy it from the dashboard under **Project Settings → API Keys**. Use the **publishable** key (starts with `sb_publishable_`). Never use the secret or `service_role` key.

   Git ignores `Local.xcconfig`, so your settings never overwrite anyone else's.
4. Open `Compal/Compal.xcodeproj` once and wait for Xcode to download the Swift packages (the Supabase SDK and its dependencies). The progress shows at the top of the window and in the **Package Dependencies** section of the sidebar. The first time can take a minute or two. You need internet for this.

> **Don't change "Team" or "Bundle Identifier" in Xcode's Signing & Capabilities tab.** That writes your personal values into the shared project file. Edit `Local.xcconfig` instead. Seeing `$(BUNDLE_ID_PREFIX).Compal` in that tab is normal.

---

## A. Put the app on someone else's iPhone from your Mac

The app is signed with **your** Apple ID. Their phone gets added to your developer account, and they'll need to trust you as a developer on their phone.

### 1. Connect the phone
1. Plug their iPhone into your Mac with a cable.
2. On the iPhone, tap **Trust This Computer** and enter the phone's passcode.

### 2. Turn on Developer Mode (on their iPhone)
1. Go to **Settings → Privacy & Security → Developer Mode**. It's near the bottom.
   - If it isn't there, do step 3 once. Xcode trying to use the phone makes the option appear.
2. Switch it on and tap **Restart**.
3. After the restart, unlock the phone and tap **Turn On** to confirm.

### 3. Run the app from Xcode
1. Open `Compal/Compal.xcodeproj`.
2. In the device menu at the top of the window, pick **their iPhone**.
3. Press **⌘R**.
   - The first time, Xcode adds the phone to your Apple account and creates a signing profile. This can take a few minutes.

### 4. Trust you as a developer (on their iPhone)
The first launch is blocked with a message that apps from this developer aren't allowed. To fix it:
1. Go to **Settings → General → VPN & Device Management**.
2. Under **Developer App**, tap **Apple Development: <your Apple ID>**.
3. Tap **Trust**, then **Trust** again to confirm. The phone needs internet for this.
4. Open **Compal** from the home screen, or press **⌘R** again.
5. When asked, allow location access with **Allow While Using App**.

### Limits with a free Apple ID
- **The app expires after 7 days.** After that it won't open. Plug the phone back in and press **⌘R** to renew it.
- **Only a few devices per account.** Free accounts can only install on a few iPhones. For more people, either have each person do section B with their own Apple ID, or join the paid Apple Developer Program ($99/year).
- **No iCloud or push notifications.** Free teams can't use those features, so they're turned off in `Compal/Compal/Compal.entitlements`.

---

## B. A teammate builds the app on their own Mac

They follow everything above with **their own** Apple ID and their own `Local.xcconfig`. In short:

1. Clone the repo.
2. Do [Before you start](#before-you-start-one-time-per-mac) with their own Team ID and a unique bundle prefix.
3. Do [section A](#a-put-the-app-on-someone-elses-iphone-from-your-mac) with their own iPhone.

Nothing in the shared project needs to change, so nobody's setup overwrites anyone else's.

---

## Troubleshooting

| Message | Fix |
| --- | --- |
| **"Personal development teams … do not support the iCloud capability"** | Make sure `Compal/Compal/Compal.entitlements` is empty (`<dict/>`), and that iCloud or Push Notifications wasn't re-added in Signing & Capabilities. |
| **"The app identifier … cannot be registered … not available"** | Someone, maybe you in an earlier attempt, already used that bundle ID. Change `BUNDLE_ID_PREFIX` in `Local.xcconfig` to something more unique, then close and reopen the project. |
| **"Your team has no devices from which to generate a provisioning profile"** | The iPhone isn't registered yet. Make sure it's plugged in and unlocked, Developer Mode is on, and the iPhone (not "Any iOS Device") is selected in Xcode. Then press ⌘R again. |
| **"Developer Mode disabled"** | Turn on Developer Mode on the phone ([step 2](#2-turn-on-developer-mode-on-their-iphone)). |
| **"Does not allow apps from this developer" / "Untrusted Developer"** | Trust the developer on the phone ([step 4](#4-trust-you-as-a-developer-on-their-iphone)). |
| **The app stopped opening after a week** | The free signing expired. Plug in the phone and press ⌘R. |
| **"No such module 'Supabase'"** | Xcode hasn't downloaded the packages yet. Choose **File → Packages → Resolve Package Versions**, wait for it to finish, then build again. If that fails, try **File → Packages → Reset Package Caches**. |
| **"⚠️ SUPABASE_PUBLISHABLE_KEY is not set" in the console** | Add `SUPABASE_PUBLISHABLE_KEY = …` to `Compal/Config/Local.xcconfig` (see [Before you start](#before-you-start-one-time-per-mac)), then do **Product → Clean Build Folder** (⇧⌘K) and run again. |
| **"cannot add handler to 0 from 0 - dropping" in the console** | Harmless log noise from Apple's animation system. Ignore it. |

---

## Running in the simulator instead

No phone needed: pick an iPhone simulator from the device menu and press **⌘R**. The simulator has no compass, so the needle won't turn when you move. To fake a location, use **Features → Location → Custom Location…** in the Simulator app's menu bar. Texting invites isn't available in the simulator.
