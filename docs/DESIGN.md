# Design

LogBook's objects are designed by their responsibilities (Wirfs-Brock and
Wilkerson's Responsibility-Driven Design; Wirfs-Brock and McKean, *Object
Design: Roles, Responsibilities, and Collaborations*). Each responsibility,
something an object knows, does or decides, has one owner: the object that
holds the information it needs. Others ask that object; they do not work it
out again.

## Roles

| Role | Here |
|---|---|
| **Information holder** knows facts and answers questions about them | the model's objects (`Model/Logbook.orm`), with their `lb_` categories in `Shared/` |
| **Structurer** keeps objects and the links between them | `LBLocalStore`, `LBStore`, `LBAppState` |
| **Service provider** does one kind of work on request | `LBRuleIssues`, `LBTasks`, `LBServerCalls`, `LBPrinting`, `LBLabelReport`, `LBPrintQueue`, `LBQRCode`, `LBImport`, `LBConflictResolver` |
| **Coordinator** runs a process by asking others, deciding little | `LBWorkOrderSteps`, `LBLocalActions`, the server's actions (`Server/LBActions.m`, `Server/LBPrintActions.m`) |
| **Controller** decides how a screen answers the user | the window and view controllers (`AppKit/`, `iOS/`) |
| **Interfacer** turns objects into what a person sees, and back | `LBFieldIssues`, `LBFormRows`, `LBFormValues`, the `LBDisplay` categories |

## Where a responsibility goes

- **What an object knows or can work out from what it holds** is a method of
  its class, in an `lb_` category: a work order's flow and who may plan it, a
  user's units and currency, a catalog's items matching a search, the next
  number of an order's shipments.
- **Making a new object** is its class's: `+[Service lb_newDraftOfAsset:…]`,
  never each screen's own `insertNewObjectForEntityForName:` with the fields
  set again.
- **Finding objects** is the class's, or the object they belong to:
  `+[User lb_withEmail:inContext:]`, `-[Catalog lb_itemsMatching:]`. A
  screen that reads its objects again after a sync does it through
  `+lb_where:sortedBy:inContext:error:`, never a fetch request of its own.
- **A process across objects** (a form's flow, a server action) is a
  coordinator's: it asks the objects and the services, and holds no facts of
  its own.
- **A controller** asks the model and the coordinators and shows what they
  answer through an interfacer. It does not create domain objects field by
  field, write queries the model answers, or decide what the model decides.
- **A free C function** is only for what belongs to no object: a value's
  arithmetic (`LBDay`, `LBAddMonths`, `LBNumberOf`), or a cell's layout.

## Cards

### Work order (`Service`)
- **Knows:** its state, whether it is open or finished, its title, its asset
  or place, its parts (`Event (LBParts)`).
- **Decides:** its flow (asset or place work), its Plan and Do forms, who may
  be assigned it, whether the user may plan it, do it or put it off.
- **Does:** makes a draft of itself on an asset or at a place, refusing
  without one or without a title; is put off to another day (cancelled in its
  job, raised again on its own); says the reminder it is raised from.
- **Collaborates with:** `User` (who enters it), `Asset`, `FunctionalLocation`,
  `MaintenanceType` (the default type).

### Work order steps (`LBWorkOrderSteps`)
- **Does:** raises a work order (its draft, through the form RaiseWorkOrder,
  on the flow Maintenance) and submits its Plan and Do steps to their tasks,
  or keeps them to send when the server is reachable. Several orders'
  (changed, cancelled, put off) go with one save and one sync.
- **Collaborates with:** `Service`, `ORMFlowSession`, `ORMFormSession`,
  `LBTasks`, `LBLocalStore`.

### Several orders changed (`LBOrdersChange`)
- **Knows:** the orders, the day and the person each is to have.
- **Decides:** whether the user may change or cancel them, and why not; who
  could do any of them; says what it comes to.
- **Does:** sets them, a draft given a day planned by it.
- **Collaborates with:** `Service` (what it is, whose it is), `LBWorkOrderSteps`
  (saves, and submits the planning); the sheet Change Work Orders, which only
  shows and sets it.

### Work request (`WorkRequest`)
- **Knows:** its asset, what is asked, how urgently, by whom and when; what
  it came from.
- **Decides:** whether it is open, and who answers it: its asset's owner.
- **Does:** is turned down, or asked again; makes the draft order it asks
  for, of the type its origin and priority ask for.
- **Finds:** (its class) those of some assets, the open and urgent first;
  makes a new one.

### Work due together (`LBDueTogether`)
- **Knows:** a plan's task, and the reminders of it due within 30 days, one of
  each asset.
- **Finds:** (its class) those of two assets or more, without an open order.
- **Collaborates with:** `Service` (`lb_raiseFrom:`, an order from its
  reminder); New Job, which it fills in.

### Tasks (`LBTasks`)
- **Does:** asks the server for a user's open tasks and submits a step's
  form to its task, or keeps it to send later (`submitForm:…`), for work
  orders and stock orders alike.
- **Collaborates with:** `LBServerCalls` (its requests), `LBLocalStore`
  (what waits to be sent).

### Server calls (`LBServerCalls`)
- **Does:** sends a request to the server signed in as the logbook is, and
  says what it refuses in its own words.
- **Decides:** whether the server refused, or was not reached.

### User
- **Knows:** their name, their units, their currency (else the device's).
- **Does:** takes what they have not set from the device
  (`lbTakeDeviceSettings`); adds an asset, refusing what its rules break.
- **Finds:** a user by email, case ignored.

### Asset
- **Knows:** its owner, its place and the places above it, its tag, its
  readings, its open work orders, its next due.
- **Decides:** the day a moment falls on in its owner's time zone.
- **Does:** shares itself with someone by email (refusing none, or its
  owner's); installs itself at a place.

### Record
- **Does:** makes a new one of a kind (`+lb_newOfKind:of:by:inContext:`) and fills itself in as new (its asset, its moment, its units and
  currency, its reading); takes an attachment.

### Places and crews (`FunctionalLocation`, `Crew`)
- **Does:** a site, area or system makes a new one within it; a crew makes
  its memberships and covers a place.
- **Knows:** who may be assigned work at it.

### Lists (`ExpenseKind`, `Checklist`, `Question`, `Option`, `ExchangeRate`)
- **Decides:** whether it may be removed (`lb_whyKept`: in use, or kept
  once saved).
- **Does:** removes itself with what is part of it (a checklist its
  questions, a question its options); a checklist adds a question at its
  end, a question an option; an exchange rate is made for today.

### Units of measure (`DistanceUnit`, `VolumeUnit`)
- **Finds:** a unit by its code; the codes of a dimension's units.

### Stock items and their units (`StockItem`, `StockUnit`)
- **Knows:** a unit, which one of its item it is (its serial number, else
  its tag) and where it is.
- **Finds:** the items or units a scanned code is of (`lb_coded:inContext:`;
  a tag through `LBTags`).
- **Decides:** which of those in stock a unit entered by hand is.
- **Does:** an item makes a unit of itself, and places those entered
  (`lb_placeUnitsBy:at:`).

### Codes (`LBTagged`: `Location`, `StockUnit`, `FunctionalLocation`; `LBTags`)
- **Knows:** the code it carries, whatever it is on (a label, an RFID tag).
- **Does:** takes the next of its kind's where it has none
  (`lb_tagMadeIfNone`), at the server.
- **Finds:** the unit, the location or the place a code is of.
- **Decides:** (the context, before a save) that no code is on two.
- **Does:** (the context, at the server) keeps each code given, by whom and
  when (`TagAssignment`, `lb_keepChangedTagsBy:at:`).

### Code pool (`CodePool`)
- **Knows:** the kind of thing its codes are for, what they start with, how
  many digits, the next number, who keeps it; the code it gives next.
- **Decides:** which numbers are passed over (any code ever given).
- **Does:** gives the next code (`lb_takeCode`); its class makes one for each
  kind, as the server starts.
- **Collaborates with:** `LBTagged` (asks for a code), `LBPrintActions` (at
  the server, one request at a time), `LBPrinting` (asks from an app:
  `MakeCode`).

### Settings of labels (`LBLabelSettingsController`)
- **Does:** presents the printers, the labels to stick on, the code pools and
  the codes given, in the sidebar's Settings, for stock and maintenance alike.
- **Collaborates with:** `Printer`, `CodePool`, `Label`, `TagAssignment`,
  `LBPrinting` (a test label).

### A code moved (`LBCodeMove`, `LBGiveCode`)
- **Knows:** the code, the thing it is given to and the one it is on; the
  question to ask.
- **Does:** `LBGiveCode` gives it: the other left with no code or label.
- **Collaborates with:** `LBStore` (as it saves, asks by its `movesCode`,
  saves the rest, then has the server move it: every desktop screen's codes
  by the one way), `LBPrinting` (asks the server: `TakeCode`), the phone's
  `LBScanCodeOnto`.

### Labels (`LBLabelled`: `Location`, `StockUnit`, `FunctionalLocation`; `Label`)
- **Knows:** a thing, what its label says; a label, what it is of, when it was printed, whether it is to be stuck on.
- **Does:** a thing is labelled (`lb_labelPrintedOn:at:`), its code made and
  its one label printed anew; a label is stuck on (`lb_stuckOnAt:`), and
  goes with its thing, or once its thing has another code.

### Label printer (`Printer`)
- **Knows:** its queue's address, its labels' size, its resolution, who keeps
  it. It is no catalog's.
- **Finds:** (its class) them all; makes one, for labels of 58 by 40 mm.
- **Does:** (at the server) prints labels and a test
  (`Server/LBPrintActions.h`): the labels are kept only once the print
  server took them.
- **Collaborates with:** `LBLabelReport` (draws them, a PDF),
  `LBPrintQueue` (sends it by IPP, only where `LBPrintAllowance` lets).

### Printing (`LBPrinting`)
- **Does:** asks the server to print, or to move a code, from an app: what
  is here goes up first, what was done comes down after.
- **Collaborates with:** `LBLocalStore`, `LBServerCalls`.

### Equipment classes (`EquipmentClass`)
- **Finds:** the names of the kinds of vehicle, or of the other classes.
- **Does:** takes on another attribute its assets are described by.

### An asset's detail (`LBAssetDetail`)
- **Knows:** the asset, one attribute of its class with its unit, and the
  asset's value of it.
- **Does:** sets the value, or takes it off. An asset lists its own
  (`lb_details`).

### Shelves to add (`LBShelves`)
- **Knows:** the warehouse and what they go within, the rack's name, its
  sections and shelves from the first to the last.
- **Decides:** the names they come to, which are there already, whether
  they can be added and why not; says what adding them makes.
- **Does:** makes the locations not there yet, the rack first.
- **Collaborates with:** the warehouse, which finds a location by name and
  makes one; the sheet Add Shelves…, which only shows and sets it.

### Location
- **Knows:** what it is within, its path; whether it is in another.
- **Decides:** what it may be within (the model's acyclic rule refuses the
  rest at a save).

### Catalog
- **Knows:** its items, warehouses and locations, its currency, its next
  SKU and its documents' next numbers.
- **Finds:** its items matching a search (name, SKU, description), its
  warehouses and locations, its reorder rules due, its labels to stick on.
- **Does:** makes a new item, and a contact; a warehouse makes a count, a
  count its lines (one for each item held where it counts), an item a
  transfer asked for.

### Stock orders (`SaleOrder`, `PurchaseOrder`)
- **Decides:** whether it may be received or shipped (`lb_mayBeReceived:`,
  `lb_mayBeShipped:`: once confirmed; the model's rules hold it as saved).
- **Does:** confirm, close, cancel, reopen; ship or receive lines; return
  them; each refused where its state or holdings do not allow it.
- **Knows:** the next number of its shipments, receipts and returns, and
  makes their drafts for a form to fill in; adds a line; asks for a
  return.

### Store (`LBLocalStore`, `LBStore`)
- **Keeps:** the device's objects and their sync with the server; saves,
  warnings, conflicts, waiting submissions.
- **Knows:** the user signed in.

### Rule issues (`LBRuleIssues`)
- **Does:** works out what an object's or a form's values break, by element,
  and which elements a save's errors name.

### Field components (`LBFieldIssues` desktop, `LBFormRows` phone)
- **Show:** each field's hint, that it must have a value, and what it
  breaks; a refused save's errors at their fields, the rest for an alert.
- **Look:** a grey ✱ before a required field's label or title. Desktop:
  the hint is the field's tip and placeholder, the problem a red line under
  the field. Phone: a note row under the field, the hint in grey or the
  problem in red.
- **Collaborate with:** `LBRuleIssues`, the form's elements (`ORMForm`).
