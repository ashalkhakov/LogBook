# Logbook

[![Build](https://github.com/ashalkhakov/LogBook/actions/workflows/build.yml/badge.svg)](https://github.com/ashalkhakov/LogBook/actions/workflows/build.yml)

**A logbook for what you keep and maintain: cars, and the generator, the
power station, the boiler and the tools beside them. What each needs and
when, what was done to it, what failed and what it cost, kept on a server
of your own and in your pocket.**

Log a fill-up at the pump from your phone, offline if need be; the
service, the parking and the insurance from your desk. Logbook works out
the consumption, what each asset costs each month and when the next oil
change is due, by date or by usage, whichever comes first, and closes
that reminder when the garage's bill says the oil was changed. It follows
the maker's maintenance plan, takes work orders from planned to done, and
counts failures, downtime and availability. Share a car with the family
by email: everyone logs, the owner decides.

| macOS | Linux (GNUstep) | iOS |
|:---:|:---:|:---:|
| ![The work orders, on macOS](docs/images/macos-work-orders.png) | ![The work orders, on Linux](docs/images/linux-work-orders.png) | ![The work orders on iOS](docs/images/ios-work-orders.png) |
| ![Choosing assets in a picker, on macOS](docs/images/macos-asset-picker.png) | ![Choosing assets in a picker, on Linux](docs/images/linux-asset-picker.png) | ![Choosing assets in a picker, on iOS](docs/images/ios-asset-picker.png) |
| ![A new work order, on macOS](docs/images/macos-new-work-order.png) | ![A new work order, on Linux](docs/images/linux-new-work-order.png) | ![A new work order, on iOS](docs/images/ios-new-work-order.png) |
| ![Every asset: its state, reading and what is due, on macOS](docs/images/macos-assets.png) | ![The records of a car on Linux](docs/images/linux-records.png) | ![The calendar of the work planned, on iOS](docs/images/ios-calendar.png) |
| ![The records of a car on macOS: a service and its items](docs/images/macos-records.png) | ![The reminders on Linux](docs/images/linux-reminders.png) | ![The timeline on iOS](docs/images/ios-timeline.png) |
| ![A generator's failure and its repair, on macOS](docs/images/macos-asset-records.png) | ![A work order to plan, in Tasks, on Linux](docs/images/linux-tasks.png) | ![The reminders on iOS](docs/images/ios-reminders.png) |
| ![The maintenance indicators, from and to dates, on macOS](docs/images/macos-indicators.png) | ![The maintenance indicators on Linux](docs/images/linux-indicators.png) | ![A car at a glance on iOS](docs/images/ios-vehicle.png) |
| ![Preventive maintenance: every schedule, by when it is next due, on macOS](docs/images/macos-preventive-maintenance.png) | ![The fuel report on Linux](docs/images/linux-report-fuel.png) | |
| ![The calendar of the work planned, every asset, on macOS](docs/images/macos-calendar.png) | | |

## Get it

From [Releases](https://github.com/ashalkhakov/LogBook/releases/latest):

| Platform | Download | Contains |
|---|---|---|
| macOS 14+ | `Logbook-macOS-*.zip` | The desktop app, signed and notarized; it updates itself (Logbook > Check for Updates…) |
| Linux x86_64 | `Logbook-*.AppImage` | The desktop app, and the server (`… --server`) |
| iOS | `Logbook-*-unsigned.ipa`, `Logbook-Simulator-*.zip` | Unsigned: sign the `.ipa` yourself to put it on a phone; the zip runs in the iOS Simulator |

Every push also uploads unsigned builds to its
[Actions run](https://github.com/ashalkhakov/LogBook/actions). The apps
talk to a `logbook-server`: run its image
(`docker run -p 8080:8080 -v logbook:/data ghcr.io/ashalkhakov/logbook-server`),
the AppImage's (`./Logbook-*.AppImage --server -StoreURL logbook.sqlite -Port 8080`),
or build one ([docs/SERVER.md](docs/SERVER.md), signing in with Keycloak
included).

Build from source:

    make -f Makefile.apple && make -f Makefile.apple check     # macOS and iOS
    make && make check                                          # Linux (GNUstep)

Details: [docs/BUILDING.md](docs/BUILDING.md).

## What it does

- **Any asset**: a vehicle, or a generator, a power station, a boiler, a
  tool, each of a class, with a meter of its own (km, mi, hours, cycles,
  kWh) or none. Every asset is a unit of a product in Stock, so its make,
  model, serial and purchase are said once; File > New Asset… adds one in
  a single sheet. An asset fitted in another (a power station's battery)
  keeps its own history, and counts in its parent's while fitted.
  ([docs/MAINTENANCE.md](docs/MAINTENANCE.md))
- **Every kind of record** an asset has: fill-ups (volume, cost, station, a
  full tank or not), services and their items and labour, failures and
  downtime, expenses of kinds of your own, trips and the income they
  made, tyre sets and changes, components fitted and removed, inspections
  against a checklist, documents with their expiry (warranties too, by
  date or usage), meter readings; photos of receipts on any of them.
- **The maker's plans**: a product's maintenance plan is followed by
  every asset of it; the owner adds schedules of their own beside it, and
  moving one of the plan's reminders is recorded and warned of.
- **Work orders**: made with New Work Order… (or on the phone), planned
  (when, by whom, the parts it reserves from stock), done (at what reading,
  the tasks, the labour, the failures it repaired) and closed, each step a
  task in Go > Tasks. Maintenance's pages list the assets, the work
  orders, the preventive maintenance and a calendar of the work planned,
  narrowed to the assets chosen. An inspection's answer out of its limits
  raises a work request.
- **Schedules and reminders**: every 15,000 km or 12 months, from the last
  time it was done. The service that does the work closes the reminder and
  makes the next, whichever device logs it; a reminder can be moved,
  cancelled and replaced, or done by hand.
  ([docs/PROCESSES.md](docs/PROCESSES.md))
- **A calendar** of an asset's day, week or month, or of all of them: what
  was done, what is due, what the schedules plan.
- **Reports**: costs by month across the assets, fuel and consumption at
  each full tank, the logbook itself, and the maintenance indicators of
  EN 15341 (MTBF, MTTR, availability, preventive share, cost per usage,
  backlog, schedule compliance), per asset and per class; to PDF, HTML or
  the printer.
- **Sharing**: an asset is its owner's; the people it is shared with log
  their fill-ups and services, and see only the assets shared with them.
- **Offline on the phone**: the iOS app keeps its own copy and syncs it
  when it can; a record changed on both sides comes back as a conflict to
  settle, keep theirs, keep mine, or edit.
  ([docs/IOS.md](docs/IOS.md))
- **Stock** for a workshop's parts: catalogs, items and kits, purchase and
  sale orders received and shipped in parts, counts and adjustments; parts
  fitted in a service come off the shelf.
  ([docs/STOCK.md](docs/STOCK.md))
- **The rules hold everywhere**: the odometer does not go backwards, a
  trip does not end before it began, a tyre change removes the set that
  was fitted. The phone, the desktop and the server check the same rules
  before saving, and say what is wrong in plain words.

## Architecture

One model, from which the build generates what every part runs.

```mermaid
flowchart LR
    orm[("Model/Logbook.orm<br/>the ORM model")]
    ormtool["ormtool<br/>(ORMKit, at build time)"]
    gen["Core Data model,<br/>rules and derivations<br/>(generated code and plans)"]
    subgraph server["logbook-server"]
        service["OData service (ODataKit)<br/>actions · permissions · sync"]
        db[("SQLite, PostgreSQL<br/>or MySQL")]
    end
    desktop["Logbook desktop<br/>AppKit: macOS, Linux<br/>reports (RDLKit)"]
    phone["Logbook iOS<br/>UIKit, its own store"]
    idp["Keycloak<br/>(any OpenID Connect)"]
    orm --> ormtool --> gen
    gen -.-> service
    gen -.-> desktop
    gen -.-> phone
    service --- db
    desktop <-->|"OData, online"| service
    phone <-->|"ODataSync, offline first"| service
    idp -.->|"sign-in tokens"| service
```

- **The model** is `Model/Logbook.orm`: the facts about assets and what
  is done to them, stated as sentences, with their rules, designed by
  Halpin's conceptual schema design procedure ([docs/CSDP.md](docs/CSDP.md)).
  [ORMKit](https://github.com/ashalkhakov/ORMKit)'s `ormtool` generates
  the Core Data model and the code that keeps its rules, so nothing of it
  is written twice. Open it in ORMDesigner to see the diagrams.
- **The procedures** (`Shared/LBProcedures.h`) are what happens to a
  reminder: started, done, moved, cancelled. They run in the server, as
  OData actions, and in the phone's own store, alike; what they make is
  named by what it is made of, so two devices doing the same offline make
  the same objects.
- **The server** is [ODataKit](https://github.com/ashalkhakov/ODataKit)'s
  service over Core Data (Apple's, or
  [FreeCoreData](https://github.com/ashalkhakov/FreeCoreData) on Linux),
  with who may do what in `Server/Logbook.permissions.plist`.
- **The apps**: the desktop app works against the server, online; the
  iOS app keeps a store of its own and syncs it with ODataSync. The
  desktop's reports are [RDLKit](https://github.com/ashalkhakov/RDLKit)'s.

## Limitations

- **No Android app.**
- **iOS**: unsigned, no App Store or TestFlight build; the icon is a
  placeholder. Managing and reporting stay with the desktop app.
- Early days: the data model is settled, the apps are still growing.

## When it is slow

Start the desktop app with `LB_TIMING=1` and it writes where the time
goes to the terminal, a line each, with the time of day to the
millisecond: a click on the vehicle list (as it asks to change the
selection, and as it has), choosing a vehicle and each part of it, a
record, the window drawing the change, a sync and what it reads again.

```sh
LB_TIMING=1 ./Logbook-*.AppImage 2> timing.txt
```

`AppKit/LBTiming.h` says what each line is.

## More

- [docs/BUILDING.md](docs/BUILDING.md): building, the checks, the model's
  generation, Xcode.
- [docs/SERVER.md](docs/SERVER.md): running the server, signing in,
  permissions.
- [docs/IOS.md](docs/IOS.md): the iOS app.
- [docs/MAINTENANCE.md](docs/MAINTENANCE.md): assets, meters, the maker's
  plans, work orders, failures, the indicators, and updating from 0.7.
- [docs/PROCESSES.md](docs/PROCESSES.md): what happens to reminders, and
  offline.
- [docs/STOCK.md](docs/STOCK.md): stock control.
- [docs/CSDP.md](docs/CSDP.md): how the model was designed.

## Licence

Logbook is free software, released under the GNU General Public License,
version 3 ([LICENSE](LICENSE)).
