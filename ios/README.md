# iOS app shell

SwiftUI app depending on the `TransitCore` package at the repo root. The
Xcode project itself isn't checked in — it's generated from `project.yml`
via [XcodeGen](https://github.com/yonaskolb/XcodeGen), so there's nothing to
merge-conflict over and no stale `.pbxproj` drift.

This was scaffolded from a sandbox with no Xcode, so it's **unbuilt and
unverified** — expect the first local build to need small fixes. That's
expected, not a sign something's wrong; a local Claude Code Desktop session
with Xcode can build, read the real error, and fix it in one loop.

## Setup on a Mac

```bash
brew install xcodegen   # if you don't have it
cd ios
xcodegen generate       # produces MTATransit.xcodeproj
open MTATransit.xcodeproj
```

Or, if you're driving this from Claude Code Desktop: just ask it to set up
and run the app — it has Xcode access and the
[iOS Simulator pane](https://code.claude.com/docs/en/desktop-ios-simulator)
to build, install, launch, and verify screens live. For example:

> Run `xcodegen generate` in ios/, then build the app and run it in the
> simulator. I have a Bus Time API key from register.developer.obanyc.com —
> I'll enter a stop code once it's running.

## What's here

- `project.yml` — XcodeGen spec: one app target (iOS 17+), depends on the
  local `TransitCore` package (`path: ..`).
- `App/MTATransitApp.swift` — app entry point.
- `App/TripsView.swift` — first screen: enter a Bus Time API key + a stop
  code (the same 6-digit code from the bus stop sign) and see real arrivals
  with catchability labels (make it / tight / missed). Proves the engine
  works end to end before Places, saved trips, or widgets exist.

Known placeholders, called out in the code, to replace as the app grows
(see `../docs/PLAN.md`):

- The API key lives in `@AppStorage` (plain UserDefaults) for now — move to
  a gitignored `Secrets.xcconfig` or Keychain before this goes further.
- `assumedWalkETA` is a hardcoded 5 minutes — replace with a real MapKit
  walking ETA once CoreLocation is wired up (Phase 1 in the plan).

Planned additional targets (see `docs/PLAN.md` §3):

- **Widgets** — WidgetKit lock-screen/home-screen widgets
- **Live Activity** — countdown + catchability while heading to the stop
