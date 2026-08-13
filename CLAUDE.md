# mta-transit-app

Local-first iOS app for real-time MTA bus & subway times. The full product
plan — data sources, phases, architecture, milestones — is in `docs/PLAN.md`;
read it before making product decisions.

## Layout

- `Sources/TransitCore/` — the platform-neutral engine: MTA Bus Time SIRI
  client, catchability ("can I make it?") math, arrive-by planning, weather
  advice. Foundation-only, builds and tests on Linux. All new logic goes here
  first, with tests.
- `Tests/TransitCoreTests/` — XCTest suite with recorded API fixtures in
  `Fixtures/`. Never call live MTA endpoints from tests.
- `ios/` — the SwiftUI app shell (Xcode project, widgets, Live Activities).
  Mac-only; keep it a thin layer over TransitCore.
- `scripts/install-swift-linux.sh` — installs Swift on Linux by extracting
  the official Docker image via registry mirrors (download.swift.org is
  blocked in some sandboxes). The SessionStart hook runs it automatically in
  Claude Code on the web.

## Commands

```bash
swift test         # run the TransitCore suite (works on Linux)
swift build
```

If `swift` is missing (e.g. hook hasn't run), run
`scripts/install-swift-linux.sh` first.

## Conventions

- Engine code is pure and `Sendable`; side effects (network, location,
  weather SDKs) stay behind small protocols (`HTTPGetting`).
- Catchability rounds toward pessimism: prefer wrongly saying "tight" over
  wrongly saying "you'll make it".
- MTA quirks are documented where handled (SIRI optionality, `MTA_` stop-ID
  prefixes, `MTA NYCT_` line refs); keep decoding defensive.
- No API keys in the repo — the Bus Time key lives in a gitignored
  `Secrets.xcconfig` (iOS) or the `MTA_BUSTIME_KEY` env var (tools).
