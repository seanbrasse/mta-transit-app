# iOS app shell

The SwiftUI app target lives here and requires Xcode on a Mac. It should stay
a thin layer over the `TransitCore` package (add the repo root as a local
Swift package dependency).

Planned targets (see `docs/PLAN.md` §3):

- **App** — trips home, trip detail, arrive-by planner, settings
- **Widgets** — WidgetKit lock-screen/home-screen widgets
- **Live Activity** — countdown + catchability while heading to the stop

Setup on a Mac:

1. Create `MTATransit.xcodeproj` here (iOS 17+, SwiftUI lifecycle).
2. File → Add Package Dependencies → Add Local… → select the repo root.
3. Create `Secrets.xcconfig` (gitignored) with `MTA_BUSTIME_KEY = <your key>`
   and wire it into the app's build settings.
