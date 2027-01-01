# The iOS app

`iOS/`: a logbook in the pocket, for whoever an asset is shared with and
its owner;
managing and reporting stay with the desktop app. It keeps the logbook in a
store of its own (`Shared/LBLocalStore.h`: Core Data's SQLite, the model
generated from `Model/Logbook.orm`) and syncs it with the server through
ODataKit's ODataSync: as it opens and comes back, a little after each save,
and every minute; with sync off (a switch), what is saved waits.

- **Sign in:** the server's address; signed in as the server asks (OpenID
  Connect's device flow, a code entered in any browser; its tokens in the
  Keychain), or, for a server with no sign-in, as the email you give.
- **Timeline:** the chosen asset's records, newest first, by month: kind,
  when, cost; tap one to edit it.
- **Reminders:** open and overdue first (the model's queries), then done
  (by what) and cancelled; move one to another day, or, the owner, cancel
  it. Moving or cancelling one of the maker's plan is warned of first
  (Before You Save: Go Back, or Save Anyway).
- **Asset:** choose one; its details (a vehicle's year and registration,
  any asset's kind or class, serial and meter, and what its class is
  described by, such as a rated power); Request Work…; consumption at full tanks,
  what this month cost, what is due next; Add an Asset… adds a vehicle, or
  another asset (its class, serial and meter: a generator in hours); the
  owner shares it by email (a driver is offered no sharing); sync, what waits and what the
  server refused; pending conflicts; the account. Signing out deletes the
  phone's logbook: with changes waiting (or conflicts not settled), it
  says how many would be lost first: Sync Now (then signs out, if that
  leaves nothing to lose), Sign Out Anyway, or Cancel.
- **Work Orders:** the work orders of the assets chosen (Assets: all,
  one or several), Open, Done or All; + makes one (the asset, what it is
  for, its type) and plans it; a work order's page offers Plan… and Do
  the Work… as its state allows, each submitted to its task, or waiting
  for a sync while offline ([MAINTENANCE.md](MAINTENANCE.md#on-the-phone)).
  An order of a job has Put Off…, for another day. **Requests** lists the
  work asked for: + asks for some, and a request's page makes a work order
  of it or turns it down.
- **Areas** (Work Orders' map button): your areas, the places your crews
  cover while your membership is in force and those you oversee or keep,
  each with its assets and open work orders; choosing one shows its
  assets' work orders. Beneath them, the open work at those places (a
  row opens it: Plan… and Do the Work…, with no reading), and the open
  jobs: a job's page is its
  checklist of units, each ticked once done, a unit's row opening its
  work order. **Scan** reads an asset's label: in a job, its order there;
  from Areas, its order in an open job, else its work orders. A place's
  label opens the place. A place's page, as an asset's, prints its label or
  takes the code on one already there
  ([MAINTENANCE.md](MAINTENANCE.md#labels)). The app
  opens on Areas where you have some. The assets in your areas are among
  the phone's assets, beside those you own or drive.
- **Stock** ([STOCK.md](STOCK.md)): an item's page lists its **Units**, each
  with its serial number and tag, and adds one; **Scan**, over the items,
  opens the unit, location or item a code is of. A location's page shows
  what it holds and prints its label, as a unit's does; Overview has
  **Locations** and **Labels to Stick On**, each ticked off by a scan; and
  where a location is asked for, its label can be scanned
  ([STOCK.md](STOCK.md#labels)). A draft order's page has **Confirm
  the Order**; it is received or shipped once confirmed.
- **Calendar:** a month of the chosen assets' reminders and work orders,
  by day, a job's orders on a day one row (the job); a work order's row
  opens it, a job's the job's page.
- **+**, over the asset's tabs: a fill-up first (now, odometer, volume, cost, full
  tank, station, in the user's units and currency), a service and its
  items, an expense, a trip, a meter reading, an inspection (its
  checklist's questions), a failure, a downtime; each with photos of
  receipts. An event's reading is in its asset's meter: a vehicle's
  odometer, another's reading in hours or cycles.

Saving does what the server does: the reminders the events close are
closed (automatic completion), what is derived is worked out, and every
rule is checked; a deontic rule (the meter going down) is said before
saving, and the user may go ahead; a rule broken refuses, in the model's
words. Whatever the procedures make is named by what it is made of, so the
phone and the server make the same reminders, which the sync meets as one.

A phone that kept a logbook from before assets (0.7) sets that store
aside as it opens (`Logbook-before-assets.sqlite`, beside the new one) and
syncs the logbook down anew from the server, which migrated its own
([MAINTENANCE.md](MAINTENANCE.md#updating-from-07)).

A record changed on the phone and elsewhere before they meet is a
conflict: the server's version stands, the sync goes on, and what the
phone changed waits as a pending conflict (a badge on the Asset tab):
keep theirs, keep mine (written back as a new change), or edit by hand
([PROCESSES.md](PROCESSES.md#offline-the-phone)).

A receipt's photo is an Attachment of its record, the image its content: a
JPEG no larger than 2000 pixels on its longest side, which syncs with the
record (`Edm.Binary` in the sync's JSON; kept in a file beside the store,
as Core Data keeps a large value), to the server and every other device
of the asset's. The desktop app lists a record's attachments beside it,
opens one as the system opens a file of its kind, attaches a file (Add…)
and removes one.

## Building and running it

```sh
make -f Makefile.apple ios          # build/ios/iphoneos (unsigned) and build/ios/iphonesimulator, Logbook.app
make -f Makefile.apple ios-check    # the simulator's app driven from within against a server of its own
make -f Makefile.apple ios-install DESTDIR=out   # out/iphoneos and out/iphonesimulator/Logbook.app
xcrun simctl install booted build/ios/iphonesimulator/Logbook.app
```

No Xcode project: clang links it against the iOS slices of ODataKit's
XCFrameworks and of ORMRuntime (from ORMKit's release),
`momc` and `actool` compile its resources, its settings come from
`iOS/Logbook-iOS.xcconfig` (the bundle id, the version, `LB_DEFAULT_SERVER`,
the address the sign-in offers first). For a device, sign the app in
`build/ios/iphoneos` with your team (`DEVELOPMENT_TEAM` in
`iOS/Local.xcconfig`, which git ignores). The icon is a placeholder.
`make -f Makefile.apple check` runs `ios-check` too where Xcode has an
iPhone simulator: the app's suites (`Tests/LBiOSTests.m`, XCTest's), a
bundle hosted in the simulator's app (`Tests/ios-check.sh`: xcodebuild
test-without-building), each test signed in afresh to a server of its own
(`Tests/server-pool.py` starts them on this Mac). They sign in by email,
add a vehicle and a generator, log a fill-up with sync off and send it,
close a schedule's reminder with a service (the server agreeing, by id),
settle a conflict each way, share the vehicle, check a driver is offered
no sharing, attach a receipt's photo (a fixture of the bundle's, taken as
the camera's would be: kept smaller, synced to the server and the driver's
phone), meet a deontic rule and a refusal, keep stock and use its parts,
and sign out: warned with changes waiting, each button as it says, and at
once with none.

`ODATAKIT_DEPS=<dir>` builds against other XCFrameworks of ODataKit than
`.deps`, to try one not released yet.
