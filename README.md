# Logbook

[![Build](https://github.com/ashalkhakov/LogBook/actions/workflows/build.yml/badge.svg)](https://github.com/ashalkhakov/LogBook/actions/workflows/build.yml)

**Maintenance management (CMMS) and stock and warehouse management (WMS)
in one: the assets you keep, the work they need and the parts it takes,
on a server of your own, at the desk and in your pocket.**

Every asset, a car, a generator, a boiler or a machine on the shop floor,
is a unit of a product in stock. So the same records say what it is,
where it came from, what its maker says it needs, and what has been done
to it. Logbook follows the maker's plan and your own schedules, by date
or by usage, whichever comes first. It raises work orders and takes them
from planned to done, each step a task for the person whose job it is.
The parts a work order reserves are committed on the shelf, and leave
it when the work is done. It counts failures, downtime and availability
as EN 15341 has them. On the stock side it keeps catalogs, warehouses and
their locations, purchase and sale orders received and shipped in parts,
returns, transfers, counts and reorder levels.

Desktops do the planning and the bulk of the data work. Phones do the
work in the yard and the stockroom, offline if need be: make and finish a
work order, receive and ship, count a shelf, log a fill-up at the pump.

| Maintenance, macOS | Linux (GNUstep) | iOS |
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

| Stock, macOS | Linux (GNUstep) | iOS |
|:---:|:---:|:---:|
| ![The spare parts: on hand, available, incoming, due for reorder, on macOS](docs/images/macos-stock-items.png) | ![The spare parts on Linux](docs/images/linux-stock-items.png) | ![The spare parts on iOS](docs/images/ios-stock-items.png) |
| ![A purchase order partly received, on macOS](docs/images/macos-stock-purchase.png) | ![A purchase order partly received, on Linux](docs/images/linux-stock-purchase.png) | ![A purchase order partly received, on iOS](docs/images/ios-stock-order.png) |
| ![An item: where it is held, and its moves in, sold and counted, on macOS](docs/images/macos-stock-item.png) | ![The overview: figures, reorders due, open orders, on Linux](docs/images/linux-stock-overview.png) | ![An item on iOS](docs/images/ios-stock-item.png) |
| ![The overview: figures, reorders due, open orders, on macOS](docs/images/macos-stock-overview.png) | | ![The overview on iOS](docs/images/ios-stock-overview.png) |

## Get it

From [Releases](https://github.com/ashalkhakov/LogBook/releases/latest):

| Platform | Download | Contains |
|---|---|---|
| macOS 14+ | `Logbook-macOS-*.zip` | The desktop app, signed and notarized; it updates itself (Logbook > Check for Updates…) |
| Linux x86_64 | `Logbook-*.AppImage` | The desktop app, and the server (`… --server`) |
| Windows x64 | `Logbook-*-win64.msi`, `Logbook-*-win64-portable.zip` | The desktop app: an installer, or a folder to run from |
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

### Maintenance (CMMS)

([docs/MAINTENANCE.md](docs/MAINTENANCE.md), [docs/PROCESSES.md](docs/PROCESSES.md))

- **Assets of any kind**: vehicles, generators, power stations, boilers,
  tools, each of an equipment class (ISO 14224) and a criticality. Each
  has a meter of its own (km, mi, hours, cycles, kWh) or none. Its state
  is worked out: in service, out of service while a downtime lasts, in
  stock while on a shelf, disposed of once sold or scrapped. An asset fitted in another (a power
  station's battery) keeps its own history, and counts in its parent's
  while fitted, up to three levels deep. File > New Asset… adds one in a
  single sheet.
- **The maker's plans**: a product's maintenance plan is followed by every
  asset of it. The owner adds schedules of their own beside it. Moving one
  of the plan's reminders is allowed, but recorded and warned of.
- **Schedules and reminders**: every 15,000 km or 12 months, from the last
  time it was done. The work that does it closes the reminder and makes
  the next, whichever device records it.
- **Work orders**, as EN 13306 types them: preventive, predetermined or
  condition-based; corrective, immediate or deferred.
  - Made with New Work Order… on the desktop or on the phone.
  - Planned: when, by whom, and the parts it reserves from stock.
  - Done: at what reading, the tasks, the labour, the failures it
    repaired. Then closed by its process.
  - Each step is a task in Go > Tasks for the person whose job it is.
  - Several at once: given a day or a person, or cancelled.
- **Work requests**: asked for by whoever uses an asset, or by an
  inspection's answer out of its limits; its owner makes a work order of it,
  or turns it down.
- **Jobs**: the same work on several assets, chosen by hand or from what is
  due together; one asset can be put off to another day.
- **Equipment details** by class: a generator's rated power, in kW.
- **Maintenance's pages**: the assets, the work orders, the requests, the preventive
  maintenance, a calendar of the work planned and the indicators. Each is
  narrowed to the assets chosen in a picker, however many there are.
- **Failures and downtime** by ISO 14224's failure modes, and **warranties**
  ending by date or by usage.
- **Indicators** of EN 15341, per asset and per class, for the dates
  chosen: MTBF, MTTR, availability, the preventive share, cost per usage,
  backlog and schedule compliance.

### Stock and warehouses (WMS)

([docs/STOCK.md](docs/STOCK.md))

- **Catalogs** with their currency and units: items and categories,
  suppliers and customers, kits and their recipes, item codes (GTIN,
  Code 128, QR, EPC), serial numbers of units.
- **Warehouses** and the locations within them, each warehouse with its
  staff: keepers who receive, ship and count; managers who also order.
- **Labels** for locations, units, assets and places: a QR code each,
  printed on a label printer through the server, ticked off as they are
  stuck on, and scanned on the phone to open the thing or to choose where
  stock goes. Codes are numbered in order, as set up under Settings; codes
  already in use, another system's too, are taken over as they are.
- **Holdings** per location: on hand, committed, available and coming.
- **Purchase and sale orders**: confirmed, then received and shipped in
  parts, kits expanded into their parts. Returns go both ways.
- **Transfers, adjustments, counts** (posted, their differences
  adjusted), **assembly** of kits, and **reorder** levels and points.
- **Overview and history**: the figures, the reorder rules due, the
  orders open, an item's moves, and the changelog.
- **Parts in maintenance**: parts reserved by a work order are committed
  until it is done. Parts fitted in a service, or tyres in a tyre change,
  come off the shelf.
- **Imported** from InvenTree, as from Drivvo and MainTrack for the
  logbook.

### The logbook

- **Every kind of record** an asset has: fill-ups (volume, cost, station,
  a full tank or not), services with their items and labour, expenses of
  kinds of your own, trips and the income they made, tyre sets and
  changes, components fitted and removed, inspections against a checklist,
  documents with their expiry, meter readings. Any of them can carry
  photos of receipts.
- **Reports**: costs by month across the assets, fuel and consumption at
  each full tank, the logbook itself. They go to PDF, HTML or the printer.
- **A calendar** of an asset's day, week or month, or of all of them: what
  was done, what is due, what the schedules plan.

### Everywhere

- **Sharing**: an asset is its owner's. The people it is shared with
  record what they do to it, and see only the assets shared with them.
  A warehouse's staff see its stock.
- **Offline on the phone**: the iOS app keeps its own copy and syncs it
  when it can. A record changed on both sides comes back as a conflict to
  settle: keep theirs, keep mine, or edit. ([docs/IOS.md](docs/IOS.md))
- **The rules hold everywhere**: the odometer does not go backwards, a
  trip does not end before it began, a shipment does not take more than
  is on the shelf. The phone, the desktop and the server check the same
  rules before saving, and say what is wrong in plain words.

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

- **The model** is `Model/Logbook.orm`: the facts about assets, stock
  and what is done to them, stated as sentences, with their rules, designed by
  Halpin's conceptual schema design procedure ([docs/CSDP.md](docs/CSDP.md)).
  [ORMKit](https://github.com/ashalkhakov/ORMKit)'s `ormtool` generates
  the Core Data model and the code that keeps its rules, so nothing of it
  is written twice. Open it in ORMDesigner to see the diagrams.
- **The procedures** (`Shared/LBProcedures.h`, `Shared/LBStockProcedures.h`)
  are what happens to a reminder (started, done, moved, cancelled) and to
  stock (received, shipped, moved, counted). They run in the server, as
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
- **The processes**: a work order's steps, a purchase's, a sale's, a
  count's review, returns and transfers are BPMN processes (`Model/*.bpmn`)
  run by the server
  ([WorkflowKit](https://github.com/ashalkhakov/WorkflowKit)), their tasks
  done with the model's forms.

## Limitations

- **No Android app.**
- **iOS**: unsigned, no App Store or TestFlight build; the icon is a
  placeholder. Planning, setup and reporting stay with the desktop app.
- **Not yet**: locations of assets and crews scoped to their areas
  ([#20](https://github.com/ashalkhakov/LogBook/issues/20)); jobs, the
  same work on many assets at once
  ([#21](https://github.com/ashalkhakov/LogBook/issues/21)); picking and
  packing as steps of their own, lots and expiry, scanning codes, costing
  ([docs/STOCK.md](docs/STOCK.md#extensions)).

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
- [docs/STOCK.md](docs/STOCK.md): stock and warehouses.
- [docs/CSDP.md](docs/CSDP.md): how the model was designed.

## Licence

Logbook is free software, released under the GNU General Public License,
version 3 ([LICENSE](LICENSE)).
