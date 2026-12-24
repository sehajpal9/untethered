# Untethered 🧱

Brick your phone. Your friends hold the key.

You pick your crew and hit **Brick my phone**. Apps get blocked, and a 6-digit unlock PIN is texted to your friends, not to you. To get your phone back you have to ask them for it.

Escape hatches:
- **PIN from a friend**: the normal way. 5 wrong guesses means a 15-minute lockout.
- **Auto-unlock**: after 12, 24 or 48 hours if nobody answers. Your crew is told.
- **Override gauntlet**: Are you sure? → Asked your friend? → Did they respond? → Emergency? → *Why do you need it?* (your crew gets this text) → **math test**. Every override that week adds 5 problems. A wrong answer adds 2 more, taking over 30 seconds adds 1, and leaving the app restarts the test.
- **Emergency**: unlocks right away, and your crew gets a 🚨 text.
- **Turning off Screen Time access to escape**: your crew gets a 🕵️ text the next time Untethered opens. Deleting apps is blocked while you're bricked.

```
backend/   Vercel functions + Upstash Redis + Twilio (texts the PIN, checks it)
ios/       SwiftUI iPhone app + 2 Screen Time extensions (XcodeGen project)
```

---

## What you need

- A **Mac with Xcode 15+**, and an **iPhone on iOS 16+**. Use a real phone: Screen Time blocking doesn't work in the Simulator.
- A **paid Apple Developer Program** membership. Free "Personal Team" accounts can't use the Screen Time (Family Controls) capability.
- **Vercel** and **Upstash** accounts, the same setup as GoalSnap.
- **Twilio** for real texts. This is optional at first: without it, the app runs in *dev mode* and shows you the PIN instead.

---

## 1. Deploy the backend (~10 min)

```bash
cd backend
npm install
npm test                 # 8 tests should pass
npx vercel deploy --prod
```

In the Vercel project, open **Settings → Environment Variables** and add:

| Variable | Where it comes from |
|---|---|
| `UPSTASH_REDIS_REST_URL` | Upstash console → your database → REST API |
| `UPSTASH_REDIS_REST_TOKEN` | same place |

Redeploy after adding them. Leave the Twilio variables empty for now (dev mode).

Quick test:
```bash
curl -X POST https://YOUR-APP.vercel.app/api/brick \
  -H 'content-type: application/json' \
  -d '{"userName":"Sehaj","friends":[{"name":"Test","phone":"6305551234"}],"autoUnlockHours":24}'
# → {"brickId":"…","token":"…","autoUnlockAt":…,"devPin":"123456"}
```

## 2. Build the iPhone app (~15 min)

```bash
brew install xcodegen
cd ios
```

Edit the 4 lines at the top of `project.yml`:

```yaml
DEVELOPMENT_TEAM: "ABCDE12345"                     # Xcode → Settings → Accounts → your team → Team ID
UNTETHERED_BUNDLE_ID: com.sehaj.untethered            # anything unique
UNTETHERED_APP_GROUP: group.com.sehaj.untethered      # "group." + bundle id
UNTETHERED_API_URL: https://YOUR-APP.vercel.app     # from step 1, no trailing slash
```

Then:

```bash
xcodegen
open Untethered.xcodeproj
```

Plug in your iPhone, select it as the run destination, and press **Run** (⌘R). Xcode's automatic signing registers the bundle IDs, the App Group and the Family Controls capability for all 3 targets.

On the phone: enter your name → add your crew → **Allow Screen Time access** → **Let's go** → **Brick my phone**.

> In **Everything** mode, tap **Always allowed** and add **Messages**. Otherwise you can't text your crew for the PIN.

## 3. Turn on real texts (Twilio)

1. Create a Twilio account and get a phone number (or a Messaging Service).
2. Add these in Vercel: `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, and either `TWILIO_FROM_NUMBER` (e.g. `+16305550000`) or `TWILIO_MESSAGING_SERVICE_SID`.
3. Redeploy. Dev mode turns off automatically, and the PIN no longer shows in the app.

**Heads up:** texting US numbers from an app requires registration (A2P 10DLC for regular numbers, or toll-free verification). That can take days. Start it early. While you wait, Twilio trial accounts can text phone numbers you've verified in the console, which is enough to test with a couple of friends.

## 4. Later: App Store / TestFlight

The development capability only works for builds you install from Xcode. Before you can ship, request the **Family Controls (Distribution)** entitlement from Apple (developer.apple.com/contact/request/family-controls-distribution). It needs to cover all 3 bundle IDs (app, `.ShieldConfig`, `.Monitor`).

---

## How it works

| Piece | File |
|---|---|
| Blocking (Screen Time `ManagedSettingsStore`) | `ios/Shared/SharedStore.swift` → `Blocker` |
| Custom "You're tethered 🧱" block screen | `ios/ShieldConfig/ShieldConfigurationExtension.swift` |
| Auto-unlock even when the app is closed | `ios/Monitor/DeviceActivityMonitorExtension.swift` |
| Home / bricked / override / math screens | `ios/App/*.swift` |
| PIN creation, texting, verification, lockout | `backend/lib/core.ts` |

- The PIN is generated on the server and only stored as a salted hash, so you can't dig it out of the app.
- Each brick gets a secret token, so nobody else can unlock or report events for your brick.
- A rate limit of 20 bricks per IP per day stops anyone from using your Twilio account to spam people.

## Known limits

- iOS always lets you revoke Screen Time access in Settings. Untethered can't prevent that, so it snitches instead. That text goes out when you next open the app, not instantly.
- The tamper text only fires if you open Untethered again after escaping. A future version could send a "heartbeat" so the server notices when it goes silent.
- This was written without being compiled. The Swift syntax checks out, but the first Xcode build may hit a small error or two. Paste them to me and I'll fix them.
