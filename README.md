# MTA Transit Companion

A local-first iOS app that replaces texting bus stop codes to 511123: one
tap shows the next buses and trains for your saved trips, whether you can
still make them, when to leave — and whether to bring an umbrella.

No accounts, no backend. Saved places and trips live on-device; the app
talks directly to the MTA's public feeds (Bus Time SIRI for buses, keyless
GTFS-Realtime for subway) and Apple frameworks for geocoding, walking ETAs,
and weather. The full plan is in [docs/PLAN.md](docs/PLAN.md).

## Status

**M1 (data layer) in progress.** `TransitCore` — the platform-neutral engine
— has its first pieces built and tested:

- ✅ Bus Time SIRI StopMonitoring client + defensive JSON decoding
  (same 6-digit stop codes as the SMS service)
- ✅ GTFS-Realtime client for all keyless feeds — the eight subway line
  groups, LIRR, Metro-North, and the service-alert feeds — via a minimal
  built-in protobuf reader (no protoc needed), with route→feed mapping
- ✅ Catchability engine: walk ETA vs. predictions → make it / tight / missed
- ✅ Arrive-by planner: "be there at 6:00" → best trip, leave-by time, honest
  early/late verdict
- ✅ Weather advisor: umbrella nudge + heat/cold shortest-safe-wait timing
- ✅ Fare engine: per-route pricing (Jan 2026 fares, configurable), free
  2-hour transfers, OMNY rolling 7-day cap ($35/$67), ride log with
  daily/weekly/monthly and per-route cost reports
- ⬜ Static GTFS preprocessing → bundled SQLite (stops, routes, schedules)
- 🚧 SwiftUI app shell in `ios/` — first screen scaffolded (enter a Bus Time
  key + stop code, see real arrivals with catchability labels), but
  **unbuilt**: written from a sandbox with no Xcode, so it needs a Mac to
  `xcodegen generate` and fix whatever doesn't compile on the first try.
  See [ios/README.md](ios/README.md).

## Development

The engine builds and tests anywhere Swift runs, including Linux:

```bash
swift test
```

No Swift? `scripts/install-swift-linux.sh` installs the toolchain from the
official Docker image via registry mirrors. Claude Code on the web sessions
run it automatically via the SessionStart hook, so the suite is runnable
there out of the box.

CI runs `swift test` in the `swift:6.3-noble` container on every push/PR.

## Data sources

| What | Source | Auth |
|---|---|---|
| Bus arrivals | Bus Time SIRI StopMonitoring | free key ([register](https://register.developer.obanyc.com/)) |
| Subway arrivals | MTA GTFS-Realtime feeds | none |
| Stops/routes/schedules | MTA static GTFS | none |
| Weather | WeatherKit (NWS fallback) | Apple Developer Program |

Data provided by the Metropolitan Transportation Authority; this project is
not endorsed by or affiliated with the MTA.
