# 🧭 Compal

**Never lose your friends again.** Compal is an iPhone app with a live compass that points you straight to a friend and shows how far away they are.

It's like Find My, but instead of a map you get a compass: pick a friend, and the needle turns toward them as you move.

> **Status:** In development for CPSC 515. Accounts, invite codes, live location sharing, and the compass all work. Location is shared only while the app is open.

---

## ✨ Features

- **Friend compass:** a needle that points toward the friend you've selected and updates live as you turn and walk
- **Live heading:** uses the iPhone's compass (true north) and shows your current direction, e.g. `42° NE`
- **Distance and travel time:** shows how many miles away your friend is, with a walking estimate under 2 miles and a rough driving estimate beyond that
- **Color-coded distance:** the needle and distance turn **green** (under 0.5 mi), **amber** (under 1.5 mi), or **coral** (farther)
- **Live location sharing:** friends' positions update in real time, and each friend shows when their location was last updated
- **Invite codes:** every user has a personal code (like `ABCD-2345`). Share it by text, copy, or the share sheet. Entering a friend's code sends them a friend request, which shows as **Pending** until they accept.
- **Friend requests:** accept or decline requests, cancel ones you sent, and remove a friend with a swipe
- **Sharing switch:** turn sharing off at any time, which deletes your location from the server
- **No sign-up form:** an account is created automatically on first launch. You just pick a name and a color.

## 🛠️ Built with

- **Swift** and **SwiftUI** for the iPhone app
- **Core Location** for GPS position and compass heading
- **Supabase** (hosted PostgreSQL) through the [supabase-swift](https://github.com/supabase/supabase-swift) SDK:
  - **Auth:** anonymous sign-in
  - **Database:** `profiles`, `friendships`, and `locations` tables
  - **Row Level Security:** you can only see the locations of accepted friends
  - **Database functions:** invite codes and friend requests (`redeem_invite_code`, `accept_friend_request`, `remove_friendship`, and others)
  - **Realtime:** pushes friends' new locations and friend requests to the app instantly

## 📐 How it works

### Location sharing

1. While the app is open, your phone uploads your position to Supabase at most every 15 seconds, and only after you've moved 10 m. It also checks in every 60 seconds.
2. Readings less accurate than 100 m are skipped, and the server stamps each update with its own clock.
3. Supabase Realtime sends the new position to your friends' phones. Row Level Security makes sure only accepted friends receive it.

### The compass

All direction and distance math happens on the phone:

1. **Distance:** Core Location measures the distance between your location and your friend's.
2. **Bearing:** the app calculates the compass direction from you to your friend (0° = north, 90° = east):

   ```
   y = sin(Δlon) · cos(lat2)
   x = cos(lat1) · sin(lat2) − sin(lat1) · cos(lat2) · cos(Δlon)
   bearing = (atan2(y, x) in degrees + 360) % 360
   ```

3. **Needle angle:** the needle rotates by `bearing − yourHeading`, so it keeps pointing at your friend no matter which way your phone is facing.

## 🚀 Getting started

### Requirements

- A Mac with **Xcode 26.4** or later
- An iPhone running **iOS 26.4** or later. A real device is recommended: the iOS Simulator has no compass, so the needle won't turn there.
- The project's Supabase **publishable key** (ask a teammate)

### Run it

1. Clone the repo:
   ```bash
   git clone https://github.com/<your-username>/compal.git
   ```
2. Copy `Compal/Config/Local.xcconfig.example` to `Compal/Config/Local.xcconfig` and fill in your Team ID, a unique bundle ID prefix, and the Supabase publishable key. This file is ignored by git, so everyone keeps their own.
3. Open `Compal/Compal.xcodeproj` and wait for Xcode to download the Swift packages.
4. Select your iPhone as the run destination and press **Run** (⌘R).
5. Allow location access when the app asks.

**See [SETUP.md](SETUP.md)** for the full walkthrough: running in the simulator or on your iPhone, Developer Mode, trusting the developer on the phone, free Apple ID limits, a feature-by-feature test plan, and troubleshooting.

## 📁 Project structure

```
compal/
├── Compal/
│   ├── Compal/
│   │   ├── CompalApp.swift       # App entry point
│   │   ├── RootView.swift        # Sign-in, name/color setup, error screen
│   │   ├── ContentView.swift     # Compass screen, friends list, location/heading manager
│   │   ├── InviteSheet.swift     # Your invite code and entering a friend's code
│   │   ├── FriendsStore.swift    # Friends, requests, and Realtime updates
│   │   ├── LocationSharer.swift  # Uploads your location to Supabase
│   │   ├── SessionStore.swift    # Anonymous sign-in and profile
│   │   └── Supabase.swift        # Shared Supabase client
│   ├── Config/                   # Signing settings and Local.xcconfig.example
│   ├── CompalTests/              # Unit tests
│   └── CompalUITests/            # UI tests
├── supabase/
│   ├── migrations/               # Database tables, security rules, and functions
│   └── scripts/                  # Dummy friends for testing
└── SETUP.md                      # How to run and test the app (simulator or iPhone)
```

### Database changes

Database changes go in `supabase/migrations/` as new SQL files and are applied with the Supabase CLI:

```bash
supabase db push
```

## 🗺️ Roadmap

- [x] Compass needle with live heading and distance
- [x] Anonymous accounts with a name and color
- [x] Invite codes, friend requests, and removing friends
- [x] Live location sharing with Supabase Realtime
- [x] Sharing on/off switch
- [ ] Email on accounts, so they can be recovered on a new phone
- [ ] Background location sharing (while the app is closed)
- [ ] Compass calibration prompt and heading-accuracy check
- [ ] Unit tests for the bearing and distance math
- [ ] Experiments measuring GPS accuracy, update latency, and data use

## 🔒 Privacy

Location is personal, so Compal is built around consent:

- You only see people who have added you with an invite code or accepted your request.
- Row Level Security on the database means nobody else can read your location, not even other signed-in users.
- Turning sharing off deletes your location from the server.
- The app only uses your location while it's open.

## 👥 Team

| Name | Role |
| --- | --- |
| Patrick Dang | Mobile interface developer |
| David Del Toro | Backend/API developer |
| Andrew Bowman | Database and location services developer |
| Jason Li | Research and evaluation |

## 🤝 Contributing

1. Create a branch for your change: `git checkout -b feature/your-feature`
2. Commit your work, then push the branch.
3. Open a pull request so someone else on the team can review it before it's merged into `main`.
