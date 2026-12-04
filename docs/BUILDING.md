# Building Logbook

It builds on the releases `.github/pins.env` names: the GNUstep stack,
FreeCoreData, ODataKit, ORMKit and RDLKit (`scripts/deps.sh` from
gnustep-release-actions fetches them: `apple` into `.deps`, `linux` into
`/opt/gnustep`). CI (`.github/workflows/build.yml`) builds and checks it
on Linux, macOS and iOS, and uploads the apps: Linux's an AppImage with
the server in it (`<image> --server -StoreURL logbook.sqlite`).

```sh
make -f Makefile.apple && make -f Makefile.apple check     # macOS (and iOS, where Xcode has a simulator)
make && make check                                          # GNUstep
.tools/gnustep.sh make check                                # GNUstep, in docker (.tools/gnustep.Dockerfile)
```

`make install DESTDIR=<dir>` (`-f Makefile.apple` on macOS) installs the
apps and the server, as CI packages them. iOS: [IOS.md](IOS.md#building-and-running-it).

## The checks

The tests are XCTest suites, as ORMKit's and WorkflowKit's are: one
bundle, `LogbookTests` (`Tests/LBTestCase.h`; Xcode's `xctest` on macOS,
tools-xctest's on GNUstep), with the model, its tables, the forms'
contracts and the fixtures in its resources. Each test stands on its own:
a store, a server's vehicle, devices of its own.

- `LBProceduresTests`: the procedures over stores of their own: names,
  schedules and reminders, automatic completion, plans, failures and
  downtime, work orders, indicators, the update's review;
- `LBStockTests`: holdings, kits, orders, counts, returns, parts used;
- `LBFormTests`: the model's fill-up form against a store of its own:
  opened for a vehicle, its drivers its choices, saved whole, a driver
  who does not drive it refused at the field; `LBFormServiceTests`, the
  same against a server (`Tests/form-check.sh` starts one), read back and
  changed there;
- `LBImportTests`: Drivvo's export, MainTrack's store and InvenTree's API
  (made-up fixtures) imported through the forms;
- `LBSyncTests`: devices' offline stores synced through a server
  (`Tests/sync-check.sh` starts one, its users signed in): offline,
  readings and reminders, conflicts, a receipt's photo, a rule refusing,
  a vehicle shared.

`make check` runs them, and around them: `Tests/serve-and-check.py`,
`process-check.py` and `roles-check.py` run the server on a temporary
store and check it over HTTP (the reference data, a change set saved with
what it derives, one a rule refuses, an attachment's photo there and
back, the actions, the processes, and who may do what, signed in);
`Tests/import-check.sh` runs `logbook-import` against one; then the
desktop app's suites (`LogbookAppTests`: `LBLogbookAppTests`,
`LBStockAppTests`), as ORMKit's designer's are: the app's sources in the
bundle, run in xctest's process (under X on GNUstep), each test against a
server of its own (`Tests/app-check.sh` names the server; each test starts
one), driving the window through its controls as a user does. iOS:
[IOS.md](IOS.md#building-and-running-it). `make -f Makefile.apple
installcheck` opens the installed app against a server and waits for its
first sync (`Tests/installed-check.sh`); the AppImage's smoke test does the
same (`Tests/appimage-smoke.sh`).

One suite, or one test:

```sh
xcrun xctest -XCTest LBStockTests build/LogbookTests.xctest                  # macOS
xcrun xctest -XCTest LBStockTests/testKits build/LogbookTests.xctest
xctest -XCTest LBStockTests.testKits LogbookTests.bundle                     # GNUstep
Tests/sync-check.sh build/logbook-server xcrun xctest -XCTest LBSyncTests build/LogbookTests.xctest
Tests/app-check.sh build/logbook-server xcrun xctest -XCTest LBLogbookAppTests/testReminders build/LogbookAppTests.xctest
xvfb-run -a Tests/app-check.sh obj/logbook-server xctest -XCTest LBLogbookAppTests.testReminders LogbookAppTests.bundle
Tests/ios-check.sh build/logbook-server build/ios/iphonesimulator/Logbook.app build/ios/iphonesimulator/LogbookiOSTests.xctest "" LBiOSAppTests/testConflicts
```

## The README's pictures

`Tests/sample-logbook.py` fills a server with a logbook to look at (two
cars, their last four months, dated back from today; a generator with a
failure and its repair; a work order waiting to be planned; their spare
parts in stock, an order of them partly received, a sale, a count); the apps'
picture suites (`LBPictureTests`, run by name) show it, tab by tab, and
save each, named by what they show (the README's are those names, `macos-`, `linux-` or
`ios-` before them):

```sh
Tests/pictures.sh build/logbook-server docs/images build/LogbookAppTests.xctest -NSRequiresAquaSystemAppearance YES
xvfb-run -a Tests/pictures.sh obj/logbook-server out LogbookAppTests.bundle     # GNUstep: TIFFs, in the AppImage's Eau theme and Liberation fonts
Tests/ios-pictures.sh build/logbook-server build/ios/iphonesimulator/Logbook.app build/ios/iphonesimulator/LogbookiOSTests.xctest docs/images
```

## The model, generated

`Model/Logbook.orm` is the model, and the only copy of it: its facts,
constraints, queries and derivations, its Core Data mapping, and its
diagrams. It is ORMKit's model in NORMA's file format, so NORMA opens it
too. Change it in ORMDesigner, or apply lines of FORML to it, as the
listing says them:

```sh
ormtool apply Model/Logbook.orm changes.forml   # "- line" takes one away
```

([CSDP.md](CSDP.md#the-model) says how.) What the apps and the
server use is generated from it by the build, into `build/Model`
(`obj/Model` on GNUstep), with ORMKit's `ormtool`, from its release
(`.deps/bin` on macOS; installed with its libraries on GNUstep):
- `Logbook.xcdatamodeld`, the Core Data model (compiled to `Logbook.momd`,
  and its classes generated, as Xcode does);
- `Constraints/`: `LogbookValidation.h` and `.m`, and `Logbook.ormplans`,
  the code and tables that keep the model's rules and work out its stored
  derivations;
- `Logbook.forml`, the listing: every statement of the model, a line each,
  as the verbalizer says it, for reading and for copying lines from;
- `Forms/`: each of the model's forms (a query of the kind Form, ORMKit's
  docs/FORMS.md), by `ormtool xforms`: `<Form>.ormform`, its contract (what
  it is given, what is entered and shown, the choices it offers, what a
  save writes) and the plans its read, choices and save stand for; the
  desktop app keeps them in its resources. (`<Form>.xhtml`, the XForms
  document generated beside it, is not used.)

  `RecordFillUp` is the one there is: a fill-up of a vehicle, the vehicle
  and who enters it given, its driver chosen from those who drive the
  vehicle, its price per unit worked out. Its outline is in the model
  (`ormtool forml` lists it; the designer's Queries window edits it). Its
  view is the fill-up's own tab: its fields are the form's elements by
  name (`AppKit/LBFormValues.h`), its driver pop-up the form's choices,
  and a fill-up is saved by the form (ORMKit's ORMFormSession), a refusal
  said under the field it is about.

  `Model/Records.flow` is a flow of the model's (ORMKit's docs/FORMS.md,
  Flows): its Vehicles list leads, a vehicle chosen, to RecordFillUp for
  it, and back once it is saved or cancelled; who enters it is left to the
  app, the user signed in. `make check` checks it against the model
  (`ormtool flow`). `Model/Purchasing.flow` is the purchase window's (its
  order, Confirm the order and Receive the goods over it; docs/STOCK.md,
  Processes), `Model/Selling.flow` the sale window's likewise:
  `ormtool xforms --flow` writes `Forms/Purchasing.ormflow` and
  `Forms/Selling.ormflow` beside the forms, which the app runs them with
  (ORMRuntime's ORMFlowSession).

None of it is kept in git, nor edited: it is made again whenever the
model, or ormtool, changes.

## In Xcode

`Logbook.xcworkspace` holds `Logbook.xcodeproj`, whose targets link
ORMKit's ORMRuntime from its release's XCFramework. Its schemes:
`Logbook` (the desktop app), `Logbook-iOS` (iOS's settings are
`iOS/Logbook-iOS.xcconfig`'s), `logbook-server` and `LogbookTests` (its
Test action runs the suites that need no server). Each first builds
`Model`, which generates what they need
from the model by `make -f Makefile.apple xcode-model`; the frameworks are
the XCFrameworks in `.deps` (`scripts/deps.sh apple` from
gnustep-release-actions).

The project is generated from the makefiles' source lists: after adding a
file, `python3 .tools/genxcodeproj.py`, rather than editing it by hand. The
makefiles remain what builds and checks Logbook.
