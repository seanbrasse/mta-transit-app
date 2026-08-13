# MTA Transit Companion — iOS App Project Plan

A personal iOS app that replaces texting bus stop codes to 511123 with one tap:
open the app, see the next buses for your going trip and your return trip, plus
train times for the work commute. Later phases add arbitrary routes, "when
should I leave," and "if I board at X, I arrive at Y."

*Researched and written August 2026. API facts below were cross-verified from
MTA developer docs and actively maintained client libraries; re-verify the
flagged items with live requests once you have a key.*

---

## 1. The answer to "is there a better way than text?"

**Yes — the SMS service is a front-end to data the MTA publishes for free.**

The 6-digit code you text to 511123 is the **bus stop code printed on the stop
sign, and it is exactly the stop ID the MTA Bus Time API uses**. One HTTP
request returns what the text message returns — instantly, with more detail
(vehicle distance away, number of stops away, destination, occupancy on some
routes):

```
GET https://bustime.mta.info/api/siri/stop-monitoring.json
      ?key=YOUR_KEY&OperatorRef=MTA&MonitoringRef=308214
```

`MonitoringRef=308214` is the same six digits you'd text. So the app is a
literal drop-in for the SMS habit — same codes, same underlying prediction
engine (this is why you find the text service more reliable than Google Maps:
Bus Time *is* the source of truth, and third-party apps are downstream of it).
The app just saves the codes for you so you never mistype one again.

### The data sources, by mode

| Mode | Source | Auth | Format |
|---|---|---|---|
| Bus, real-time per stop | Bus Time SIRI StopMonitoring | API key (free) | JSON |
| Bus, whole-network real-time | `gtfsrt.prod.obanyc.com` tripUpdates / vehiclePositions / alerts | same key | GTFS-RT protobuf |
| Subway, real-time | `api-endpoint.mta.info/Dataservice/mtagtfsfeeds/nyct%2Fgtfs[-ace,-bdfm,-g,-jz,-nqrw,-l,-si]` | **none** (keys dropped 2023) | GTFS-RT protobuf |
| LIRR / Metro-North | same base, `lirr%2Fgtfs-lirr`, `mnr%2Fgtfs-mnr` | none | GTFS-RT protobuf |
| Service alerts (all modes) | same base, `camsys%2Fall-alerts` etc. | none | GTFS-RT protobuf |
| Stops / routes / schedules (static) | mta.info/developers — subway zip on S3 (`gtfs_supplemented.zip` includes next-7-days service changes), bus zips per borough | none | GTFS static (CSV) |

**Getting the bus key:** request at <https://register.developer.obanyc.com/>
(MTA BusTime API Key Request). Reportedly issued within ~an hour. Subway needs
no key at all.

**Rate limits:** no formal quota, but documented guidance is **don't poll more
than once per 30 seconds** — per-stop StopMonitoring is the cheap call and 30s
refresh is plenty for "when's my bus."

**Terms-of-service note:** MTA's terms technically want distributed apps to
fetch through your own server rather than each phone hitting MTA directly.
For a personal app on your own phone this is academic; if this ever ships to
the App Store, add a small caching relay (which also keeps the API key out of
the binary — keys are personal and revocable, so never embed one in a
distributed build).

**What MTA does *not* offer:** a public trip-planning API. Their own trip
planner runs on a private OpenTripPlanner instance with a non-public key —
don't build on it. Phase 3 options are covered in §4.

---

## 2. Product

### Principles

- **Local-first, zero accounts.** No login, no signup, no backend user store.
  Saved places, trips, and preferences live on-device (SwiftData). Optional
  later: iCloud key-value/CloudKit sync so a new phone picks up your places —
  that rides the user's Apple ID invisibly, still no account to create.
- **Places, not codes.** The user saves *addresses* (Home, Gym, Work) — geocoded
  on-device with MapKit's `CLGeocoder`, no external geocoding service. Stop
  codes become an implementation detail: the app maps a place to its nearby
  stops/stations itself (bundled GTFS + OneBusAway `stops-for-location`).
  Power users can still punch in a known 6-digit code directly.
- **"From here" by default.** Every trip lookup starts from the current
  location unless the user says otherwise: the destination is picked from
  saved-place chips (or a one-off address/map search), and the origin is
  implicit. Overriding the starting point is one tap — same chip picker —
  for planning ahead ("from work, later today").
- **Weather-aware waiting.** Waiting outdoors is the worst part of transit, so
  the app carries a lightweight weather layer: current + hourly conditions
  for the stop you'll be standing at, an **umbrella nudge** when rain is
  expected during your walk/wait window, and heat/cold awareness that biases
  departure timing toward the shortest safe outdoor wait (§ Phase 1).
- **Event-driven, not polling.** No "refresh every 5 minutes all day."
  Arrivals are fetched when something makes them relevant: app opened, widget
  timeline slot, user near a saved stop, or an active countdown. (§3a — iOS
  largely enforces this anyway.)
- **Catchability is the product.** Don't just show "B63 in 6 min" — compare it
  against *your* walk time from where you're standing and say **"you can make
  this one"** / "tight — leave now" / "you'll miss it; next is 9:41."

### Phase 0 — "My Trips" (the daily win)

The whole point, shippable in a weekend or two:

- Configure **trip pairs**: *Gym* (bus stop code going + code returning, route
  filter e.g. B63) and *Work* (subway station + line + direction, both ways).
- Home screen = your trips as cards. Each card shows the next 2–3 arrivals
  for the **going** direction, with a flip/toggle for **return**. Pull to
  refresh; auto-refresh every 30s while foregrounded.
- Time-of-day smarts: before ~noon the Gym card leads with "going," after,
  with "return." Cheap heuristic, big quality-of-life.
- Setup = **save places by address** (Home, Gym, Work); the app geocodes them
  and resolves the nearby stops/stations itself. Entering a known stop code
  still works as a shortcut, but nobody has to know one.
- **Destination picker**: saved places render as chips — tap *Gym* and go.
  Origin defaults to current location; a "from…" control swaps in any saved
  place or searched address instead. One-off destinations via address/map
  search without saving.
- All state on-device — no account, ready to use on first launch.

### Phase 1 — Glanceability & catchability

- **Lock-screen / home-screen widgets** (WidgetKit): next arrivals for the
  relevant direction of your top trip, no app launch at all.
- **"Can I make it?"** — location services + walk time vs. predicted arrival.
  From current location, compute walking ETA to the stop (MapKit walking
  directions; straight-line × pace as the fallback) and label every arrival:
  *makeable* (walk ETA + buffer < arrival), *tight* (within the buffer), or
  *missed* — and always show the first one you *can* make. Configurable
  walking pace and safety buffer.
- **Live Activity**: "B63 — 3 stops away, you'll make it" on the lock screen /
  Dynamic Island once you're heading out.
- Service alerts for your saved routes (camsys alerts feed).
- All common routes list, reorderable.
- **Weather at the stop** (WeatherKit — see §3b):
  - Current conditions + the next couple of hours on each trip card, located
    at the stop you'll wait at, not just "the city."
  - **Umbrella nudge**: if precipitation is expected during your walk + wait
    window (WeatherKit's minute-by-minute precipitation forecast covers NYC),
    the card says so before you leave — "🌧 Rain around 8:40 — bring an
    umbrella."
  - **Heat (and cold) aware timing**: past a temperature threshold, the
    catchability engine's advice shifts from "leave early to be safe" to
    "shortest safe wait" — target arriving at the stop ~2 min before the bus
    instead of 8, and say why: "92° — leaving at 5:14 keeps your wait under
    3 min." Same mechanism flags "feels like 12°, next bus in 18 min — the
    9:02 keeps you inside longer."

### Phase 2 — Any route, on demand

- Search any bus route, subway line, **or LIRR/Metro-North branch**; browse
  stops, see arrivals at any stop, save to favorites. Realtime coverage:
  SIRI for buses, the eight subway line-group GTFS-RT feeds, `lirr/gtfs-lirr`
  and `mnr/gtfs-mnr` for the railroads (all keyless).
- Map view of the route shape (GTFS `shapes.txt`) with live vehicle positions
  (VehicleMonitoring / vehiclePositions).

### Phase 2.5 — Fares & spend tracking

Every route shows its price, and a local ride log answers "what is transit
costing me?":

- **Per-route pricing** (Jan 2026 fares, all configurable): subway/local bus
  $3.00 flat; express bus $7.25; LIRR/MNR are zone- and peak-dependent, so
  the user prices each saved rail route once (e.g. "Babylon→Penn peak
  $11.50") and the app remembers.
- **Ride log**: one tap "I rode this" (or auto-suggested from a trip card);
  rides store date, route, and fare class on-device like everything else.
- **Real charging rules, not naive sums**: free bus↔subway transfers within
  2 hours (one per paid fare), and the OMNY rolling 7-day cap — $35 for
  subway/local bus, $67 once express buses are involved; commuter rail sits
  outside the cap. Each logged ride shows what it actually cost: full fare,
  free transfer, or capped at $0.
- **Totals**: daily, weekly, and monthly spend, plus a per-route breakdown —
  so "given I rode these this month" produces the real OMNY-aware number,
  including the "you've hit the cap, the rest of the week is free" moment.

### Phase 3 — "When should I leave?" and arrive-by planning

Two directions of the same computation:

- **Leave-now / leave-by:** what's the next departure I can make, and when
  does it get me there?
- **Arrive-by:** *"I need to be at the gym at 6:00"* → is that possible, which
  trip should I take, when do I leave, and if the best option still gets me
  there at 6:07, say **"you'll be 7 minutes late"** (or "12 minutes early")
  rather than pretending it works. Past a same-day horizon, answer from the
  static schedule and flip to real-time as the trip approaches.

For **single-seat trips** (one bus or one train, which covers both your gym
and work trips) this needs *no trip-planning service at all*, and this is the
recommended v1 of the feature:

> GTFS-RT TripUpdates carry the predicted arrival time at *every* downstream
> stop of a trip. So: predicted arrival of the next B63 at your home stop =
> "leave by (that − walk time)"; the same trip's predicted arrival at your
> destination stop = "you'll arrive at 9:42." For arrive-by, walk the list of
> upcoming trips (real-time first, scheduled `stop_times` beyond that), pick
> the latest one whose destination arrival ≤ target, and report the early/late
> delta of the best candidate when none makes it. Pure client-side math.

For **multi-leg trips**, add one of:
- **Google Routes API (transit mode)** — free tier (~10k calls/month post-2025
  pricing) easily covers personal use; attribution requirements apply.
- **Self-hosted OpenTripPlanner 2** — free, ToS-clean, real-time-aware
  (ingests the same GTFS-RT feeds); needs a ~2–4 GB VPS. Only worth it if
  multi-leg planning becomes a daily feature.
- Transit app's partner API exists but the free tier (1,500 calls/month) is
  too tight for daily use.

---

## 3. Architecture

**Client-only iOS app. No backend for personal use.** Both feeds are callable
straight from the phone; a relay server enters the picture only at App Store
distribution time (§1 ToS note).

```
┌──────────────────────── iOS app (SwiftUI) ────────────────────────┐
│  Trips home ── Trip detail ── Route browser ── Arrive-by planner  │
│        │             │              │                             │
│  PlaceStore + TripStore (SwiftData, on-device only: saved         │
│    addresses → geocoded coords → resolved stops; trip pairs)      │
│        │                                                          │
│  LocationService (CLGeocoder for addresses; geofences +           │
│    significant-change monitoring; MapKit walking ETAs)            │
│        │                                                          │
│  ArrivalsService (async/await, trigger-driven refresh — §3a)      │
│    ├─ BusTimeClient      SIRI StopMonitoring JSON (Codable)       │
│    ├─ SubwayFeedClient   GTFS-RT protobuf (swift-protobuf         │
│    │                     + nyct-subway.proto extension)           │
│    └─ AlertsClient       camsys GTFS-RT alerts                    │
│        │                                                          │
│  CatchabilityEngine — walk ETA vs predicted arrival → make/tight/ │
│    miss; arrive-by search over RT trips + scheduled stop_times;   │
│    weather-biased wait targets (heat/cold → shortest safe wait)   │
│  WeatherService — WeatherKit (NWS api.weather.gov fallback):      │
│    conditions at stop coords, minute-precip → umbrella nudge      │
│  GTFSStaticStore  — bundled SQLite built offline from static GTFS │
│                     (stops, routes, stop_times for schedules)     │
│  WidgetKit extension + Live Activity (shares ArrivalsService)     │
└───────────────────────────────────────────────────────────────────┘
```

### 3a. Background behavior — why "poll every 5 minutes all day" isn't the design

The instinct that constant polling is wasteful is correct — and conveniently,
iOS doesn't allow it anyway. Apps don't get a persistent background heartbeat;
they get *budgets and triggers*. The design leans into that:

| Trigger | Mechanism | What refreshes |
|---|---|---|
| App opened / foregrounded | plain fetch + 30s timer while visible | everything on screen |
| Widget timeline slot | WidgetKit refresh budget (roughly 40–70 system-scheduled refreshes/day, weighted toward widgets the user actually views) | top trip's next arrivals |
| Approaching a saved stop | **geofences** (`CLCircularRegion`, ~20 region slots — plenty for a handful of places) — region entry wakes the app briefly, even terminated | that place's trips; optionally start the Live Activity |
| Actively waiting / en route | Live Activity with its own update loop while it runs | the countdown + catchability label |
| Occasional freshness | `BGAppRefreshTask` — iOS schedules it opportunistically (charging, Wi-Fi, usage patterns), maybe a handful of times/day | static-data staleness checks, alerts |

Net effect: arrivals are fetched when they're *about to be looked at* —
opening the app, glancing at a widget, walking toward the stop — and the
radios sleep the rest of the day. A per-stop SIRI call is a few KB of JSON;
even a heavy transit day is a rounding error of battery and data. Location
stays cheap by using geofences and significant-location-change rather than
continuous GPS; "can I make it" walking ETAs only run while the app or Live
Activity is active.

One honest limitation to design around: a **home-screen widget cannot show a
live per-minute countdown** on its own schedule — timeline budgets make it
"next: 9:41" (absolute times age gracefully; "in 6 min" goes stale). The Live
Activity is the countdown surface; the widget is the glance surface.

### 3b. Weather layer

- **WeatherKit** is the native fit: no account, no separate API key, no
  third-party SDK, and it's queried by coordinates — so conditions are for
  *the stop*, not the borough. Minute-by-minute precipitation (next hour) and
  hourly forecasts cover NYC; 500k calls/month come free with the Apple
  Developer Program membership the plan already recommends for widgets and
  Live Activities. Attribution requirement is a small Apple Weather
  mark/link.
- **Fallback if staying on free provisioning**: the National Weather Service
  API (`api.weather.gov`) — free, no key, US-only, hourly forecasts by grid
  point. No minute-level precip, so the umbrella nudge coarsens to the hour.
- Weather rides existing refresh triggers (§3a) — fetched alongside arrivals,
  cached ~15 min, never its own background schedule. The umbrella/heat logic
  is a pure function over (forecast window = walk start → predicted board
  time), so it's unit-testable with canned forecasts.

Key implementation decisions:

- **SwiftUI + Swift concurrency**, iOS 17+. Personal app — no reason to
  support old OS versions.
- **Bus = SIRI JSON, not GTFS-RT.** StopMonitoring lets you query one stop;
  bus GTFS-RT has no per-stop filter (you'd download and scan the whole
  network). Plain `Codable` over the (deeply nested) SIRI JSON — no library
  needed or available, and none needed.
- **Subway = GTFS-RT protobuf.** `apple/swift-protobuf` via SPM; compile
  `gtfs-realtime.proto` **plus MTA's `nyct-subway.proto` extension** (without
  it you lose direction/train-ID fields). Feeds are per line-group and small
  (tens of KB) — fetch the group, filter to your stop_id on device.
  (`emma-k-alexandra/GTFS` has pre-generated GTFS-RT structs if you'd rather
  skip protoc.)
- **Static GTFS preprocessed at build time**, not on device: a small script
  (Swift or Python) turns the MTA zips into one SQLite file of stops, routes,
  and (for Phase 3) stop_times, bundled with the app. Refresh the bundle
  quarterly-ish when MTA cuts new schedules; Phase 2 can add in-app refresh.
- **API key** in a gitignored xcconfig / build setting for personal builds.
- **Privacy posture**: no accounts, no analytics, no server — addresses and
  location never leave the device (geocoding and walking ETAs are Apple
  frameworks; the only network calls are to MTA feeds, which carry stop IDs,
  not user location). "Always" location permission is needed only for the
  geofence wake-ups; everything else runs on "While Using."

### Distribution

- **Free Apple ID provisioning**: builds expire after 7 days — annoying.
- **Apple Developer Program ($99/yr) + TestFlight or ad-hoc**: 90-day builds,
  widgets and Live Activities fully supported. Recommended.
- App Store later if it grows up — that's when the relay server and MTA
  trademark rules (no MTA logos/route bullets without their free license)
  matter.

---

## 4. Milestones

| # | Deliverable | Scope | Rough effort |
|---|---|---|---|
| M0 | Spike | Get Bus Time key; curl StopMonitoring with your real gym stop codes; fetch one subway feed and decode in a Swift playground | an evening |
| M1 | Data layer | BusTimeClient + SubwayFeedClient + models + tests against recorded fixtures | 1–2 days |
| M2 | **My Trips MVP** | Trip-pair setup, home cards with going/return toggle, 30s foreground refresh, time-of-day direction default | 2–3 days |
| M3 | Places & static GTFS | GTFS preprocessing → bundled SQLite; save places by address (CLGeocoder) with nearby-stop resolution; destination chips with current-location default origin; stop picker by name/map | 2–3 days |
| M4 | Widgets & catchability | Lock-screen + home-screen widget; walk-ETA "make it / tight / miss it" labels; Live Activity while heading out; geofence-triggered refresh | 3–4 days |
| M5 | Routes, alerts & weather | Route browser, live vehicle map, alerts for saved routes; WeatherKit at-stop conditions, umbrella nudge, heat/cold wait-shortening | 3–4 days |
| M6 | Leave-by & arrive-by | Single-seat "leave by / arrive at"; arrive-by target time → best trip, leave time, and early/late verdict | 2–3 days |
| M7 | (optional) Multi-leg | Google Routes transit or self-hosted OTP2 | separate decision |

M0–M2 is the "never text 511123 again" moment.

## 5. Risks & open items

- **Verify live once keyed** (research was cross-referenced but couldn't hit
  MTA endpoints from the sandbox): exact subway feed behavior for the 7 line
  (historically inside the main `nyct/gtfs` feed; a `gtfs-7` path also
  appears in the wild), whether the 30s bus guidance is hard-enforced, and
  the current wording on mta.info/developers.
- **Bus Time docs migration**: a refreshed docs site exists at
  `bustime-beta.mta.info/developers/` with a change log — check it when
  starting; endpoint URLs appear unchanged.
- **SIRI JSON shape** is awkward (`Siri.ServiceDelivery.
  StopMonitoringDelivery[0].MonitoredStopVisit[]`); budget M1 time for
  fixtures and defensive decoding.
- **Schedule churn**: bus GTFS updates ~quarterly plus borough-redesign
  rollouts; stale bundled data degrades stop names/shapes, not real-time
  arrivals — real-time keeps working regardless.
- **Not in scope of MTA data**: anything outside MTA (CitiBike, PATH, NJT) —
  keep the model mode-generic so these could bolt on later.
- **Catchability honesty**: walk ETA + prediction error can make "you'll make
  it" wrong in both directions. Ship with a visible buffer setting, round
  toward pessimism ("tight" before "make it"), and treat the label as
  guidance, not a promise. Subway adds fare-gate-to-platform time that MapKit
  can't see — allow a per-station extra-minutes fudge.
- **Widget staleness**: WidgetKit budgets mean widget times can lag by
  minutes; render absolute times ("9:41"), not countdowns, outside the Live
  Activity (§3a).
- **WeatherKit needs the paid developer membership** (already assumed for
  widgets/Live Activities); on free provisioning, ship the NWS fallback and
  accept hour-granularity rain nudges.

## 6. First actions

1. Request a Bus Time key at register.developer.obanyc.com.
2. Note the four stop codes you already text (gym going/return) and your
   subway station + line + direction for work.
3. Run the M0 spike (two curl commands + one playground) to confirm the feeds
   behave as documented.
4. `ios/` has a draft app scaffold (XcodeGen spec + a first arrivals screen)
   — unbuilt, since it was written without Xcode. On a Mac: `cd ios &&
   xcodegen generate && open MTATransit.xcodeproj`, or ask Claude Code
   Desktop to build and run it in the iOS Simulator (see ios/README.md).
   Widget and Live Activity targets come later.
