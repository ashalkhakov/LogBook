# Stock: what the app does with it

The model's stock section ([`Model/Logbook.orm`](../Model/Logbook.orm), the
Stock diagram) says what may be recorded of catalogs, items, kits, orders,
shipments, receipts, moves and holdings, and what must hold of it. This is
the design of what the apps do with it: the screens people work in, and the
procedures that change stock, as [PROCESSES.md](PROCESSES.md) is for
reminders. It is a design; [Steps](#steps) says in what order it would be
built, [Decisions](#decisions) what was settled, and
[Extensions](#extensions) how it grows toward a warehouse system.

The app is a clone of KiWi Stock Control (screenshots in `stock/`), grown
toward what warehouse systems do, without becoming one: a person with a
garage of parts, or a small shop, should find it no more work than KiWi.

## What it covers

| Area | What people do | Where |
|---|---|---|
| Setup | catalogs, their currency and units; warehouses, locations within them; who works where | [Setup](#setup) |
| Catalog | items, categories, suppliers, customers, attributes; kits and their recipes | [Items](#items), [Kits](#kits) |
| Orders | purchase and sale orders, their lines, confirmed, closed or cancelled | [Orders](#orders) |
| Fulfilment | receiving purchases, shipping sales, in parts, phantom kits expanded; returns both ways | [Receiving](#receiving), [Shipping](#shipping), [Returns](#returns) |
| Stock | holdings per location; transfers, adjustments, counts; assemblies | [Holdings](#holdings), [Moves](#moves-transfers-and-adjustments), [Counts](#counts), [Assembly](#assembly) |
| Planning | what is committed, available, coming; what to reorder | [Available](#on-hand-committed-available), [Reorder](#reorder) |
| Looking back | an item's history, the changelog, statistics | [Overview](#overview-and-history) |

Not in the first version, as agreed: barcodes, PDF and CSV export, alerts
and passwords. Designed to come after it: picking and packing as
steps of their own, lots and serial numbers, fulfilment orders, costing
beyond the item's unit cost ([Extensions](#extensions)).

## The ideas it rests on

**Every change of stock is a move.** A move is so many of an item, from a
location, to a location, or both; nothing else changes how many are kept.
A move says what made it: a receipt, a shipment, an assembly, a count, or
an adjustment and its reason (the model allows one of these at most; a move
of none is a transfer). The moves are the ledger; everything else about
quantities is worked out from them.

**A holding is what the moves leave.** How many of an item are at a
location is the moves into it less the moves out of it. The model should
say so: "Holding has Quantity" derived from the moves, and stored
([Holdings](#holdings)). Then no screen sets a quantity by hand, a holding
can never disagree with its history, and since a quantity is never below
zero, a move out of more than is there is refused, as the rule it breaks
says.

**What is worked out is the model's, not the app's.** A line's shipped and
outstanding quantities, an order partly or fully shipped, what a kit can
make, what is committed and available: derived fact types, stored, kept up
to date at every save on the server and on the phone alike
(ORMKit's `docs/DERIVATION.md`). The apps show them;
they never compute them.

**What happens is procedure.** Confirming an order, expanding a phantom
kit, receiving, shipping, counting, assembling: each is a procedure in
`Shared/LBProcedures.h` (or a new `LBStockProcedures.h`) on the generated
classes, run by the server as an OData action and by the iOS app in its
own store, as reminders' are. What a procedure makes is named by what it is
made of, so two devices that do the same make the same objects
([Names](#names)).

**A screen is a form.** Each screen is anchored on one object (an item, an
order, a shipment) and shows some of its facts, as
ORMKit's `docs/FORMS.md` has it. Built by hand for now,
each is written down here as the facts it shows and the procedures it
calls, so it can be generated once forms are.

## Setup

**Catalog** (KiWi's group): its name, its currency, its weight and size
units, its own prefix for document numbers; the categories (a tree), the
contacts, the item attributes it uses.

**Contacts:** a person or a company the catalog deals with: its name,
email, phone, note, and its addresses, one of them where it is shipped
to and one where it is billed. Being a customer or a supplier is a part a
contact plays; a company both is one contact, its addresses kept once. A
sale order takes its customer's addresses as they were when it was made;
a shipment says where it went. A user owns their catalogs; KiWi's "Reset quantities to
zero" becomes a count of everything to zero ([Counts](#counts)), not a
setting.

**Warehouses and locations.** A catalog has warehouses; a warehouse has
locations, nested (a room, its shelves, a shelf's bins). Each warehouse
says when it was last counted and when it is next to be. A new catalog gets
one warehouse with one location ("Main", "Default"), so a person with one
shelf never sees either until they want a second.

A location's **Inside**, in the inspector, is the one it is within: any
other of its warehouse, or the warehouse itself; never itself, nor one
within it. The list has it too, each location after what it is inside.

**Add Shelves…** makes a rack's or a wall's locations at once: the rack by
name (new, or one there already; none, for shelves straight in the room),
its sections (A to D, left to right) and its shelves (1 to 5, from the
bottom up), so "B3" is the third shelf up in the second section. Sections
or shelves alone do too, and either may be letters or numbers (1 and 1 come
to "1-1"). The sheet says what it will make. Those there already are left
as they are, so a rack that grew is done by adding it again, larger. At
most 200 at once; nothing is kept until Save. **Print Labels…** then has
them all ticked.

**Who works where.** A warehouse's staff: a user and their role, keeper or
manager. The catalog's owner may do anything; a manager what keepers may,
and orders, counts and the warehouse's locations; a keeper receives, ships,
moves, counts and assembles at their warehouses. Nobody else sees the
catalog. ([Who may](#who-may) has the table.)

The processes' tasks go to the same people: a purchase's Confirm the order
to the catalog's managers (its owner, a manager of one of its warehouses),
Receive the goods to its keepers (and its managers). The server works out
each signed-in user's roles from the staff, as the permissions do, and
the process names its catalog's (`manager:<catalog>`, `keeper:<catalog>`,
Model/ProcureToReceipt.bpmn); no group of the identity provider's is
needed. With no sign-in, anyone works every task.

## Items

**The item list** (KiWi's Items): each item's name, its category path, how
many are kept in all, and a mark when it is below its reorder point;
searched by name, tag, description; filtered by category, supplier,
warehouse; the catalog chosen above it.

**The item** (KiWi's item card), its sections:
- what it is: its SKU, name, category, description, photos, note, count
  unit, the catalog's attributes it has;
- its codes: the barcodes and tags it is scanned or read by;
- whom it is bought from: its supplier items, the preferred one first;
- money: its price and unit cost, in the catalog's currency;
- quantities: on hand, committed, available, incoming
  ([below](#on-hand-committed-available)), and each location's holding;
  each holding opens its moves;
- weight and size: as KiWi has them, and the totals for what is kept;
- dates: created, purchased, expires;
- reordering: each warehouse's reorder point and level;
- a kit's recipe and what it can make ([Kits](#kits));
- history: its moves, newest first, each with what made it and by whom;
  its open order lines.

Deleting an item that has moves or order lines is refused (the model's
rules); one with neither is deleted with its holdings at zero.

**Its SKU** is the catalog's own number for it: on its labels, on every
order, in the changelog; kept whoever supplies it, and what customers
order it by. Every item has one, unique in its catalog; one left out is
given, the catalog's prefix and a running number (`GAR-00042`). Taking a
supplier's is only a starting point: an item made from a supplier's
listing may start with their SKU as its own, and from then on it is
the catalog's.

**Supplier items.** What a supplier sells of an item: its own SKU for it
(written on purchase orders to it), its description, what it charges, in
what packs, at the least how many, and how many days it takes. An item may
have several; the one it is preferably bought from is what reordering
buys (else its only one), at that supplier's cost, at least its minimum,
in whole packs (120 wanted, packs of 50: 150).

**Codes.** What is printed on an item or its pack and scanned (a GTIN:
EAN-13, UPC-A, EAN-8; a Code 128; a QR code), or read from its RFID tag
(an EPC), and how many units each stands for (a case's barcode, its
count). An RFID tag of a GTIN's (an SGTIN: a GTIN and a serial) is read
as its GTIN, so no tag need be entered one by one; its serial is the
unit's ([Units](#units-manufacturers-and-components)).

**Scanning** finds what is in hand. On the phone, Stock's Items has
**Scan**: it reads QR and Data Matrix codes and the usual barcodes. On the
desktop, scan with a barcode reader (or type) into the Items search and
press Return. Either opens the unit whose tag or serial number it is, on
its item; else the item whose SKU or code it is. A serial number is unique
only within an item, so where units of two items have it, both are offered
or listed.

## Kits

An item becomes a kit when it is given a recipe: lines of so many of other
items, for a batch of it, and the batch's yield. Its card then shows the
recipe and how many it can make, from its components as kept. It is
assembled (made ahead and kept) or a phantom (never kept: sold as its
components), chosen once; a phantom's holdings, moves and assemblies are
refused by the model.

The recipe is edited on the item; a component that would make the kit
contain itself is refused (the model's ring rule).

## On hand, committed, available

What warehouse systems show of an item, and what the model should derive,
stored, per item (per warehouse is for later: [fulfilment
orders](#fulfilment-orders) give it):

| Quantity | Is | In the model |
|---|---|---|
| on hand | what the holdings keep | `StockItem totals Quantity` (there) |
| committed | what confirmed sale orders still want of it: their lines' outstanding (a planned work order's parts among them, [below](#parts-reserved-by-work-orders)) | to add |
| available | on hand less committed | to add |
| incoming | what confirmed purchase orders still bring: their lines' outstanding | to add |
| can make | a kit's, from its components on hand | `StockItem can make Quantity` (there) |

A phantom kit's available is what it can make from its components'
available; its committed is its components' lines'.

## Orders

**The order lists:** purchases and sales apart, each order's number,
supplier or customer, date placed, state, how far filled (nothing yet,
partly, fully), its total; the open first.

**An order:** its supplier or customer, number, date, note; its lines, each
an item, a quantity, a price (sales) or unit cost (purchases), and for an
open order what is received or shipped and what is outstanding; its
receipts or shipments. On the desktop, **+** under the lines chooses the
items from a list searched by name, SKU or code and narrowed by category,
several at once, a line made for each; a line's **…** changes its item (its
price or cost is left as it was). A sale line of a phantom kit shows its component
lines under it, unpriced.

**Its states,** as the model has them: a draft, confirmed, closed, or
cancelled. The procedures:

| Action | Does | From |
|---|---|---|
| `Confirm` | a draft confirmed: its phantom kits' lines expanded ([below](#expand)); what it wants now committed | draft |
| `Close` | done with, whatever is outstanding: no longer committed or incoming | confirmed |
| `Cancel` | never to be filled: refused once something is received or shipped | draft, confirmed |
| `Reopen` | a closed one confirmed again | closed |

Goods are received or shipped only on a confirmed order: on a draft it is
refused (the model's rules `ReceivedUnconfirmed` and `ShippedUnconfirmed`,
so wherever it is entered), and the phone offers it only once the order is
confirmed.

A draft's lines are changed freely; a confirmed order's too, but a line
cannot go below what is already received or shipped.

### Expand

When a sale order is confirmed, or a phantom kit's line is added to a
confirmed one, its line is given a line for each component: so many as its
kits take in whole batches (⌈kits ÷ yield⌉ × so many per batch, as the
model's rule says), named by the kit line and the component. Changing the
kit line's quantity changes them; deleting it deletes them. What a kit line
has shipped is contracted back from them by the model, whole batches of the
least shipped.

## Receiving

A **receipt** is what came in of a purchase order at once: a day, a
location, and for each line received, how many. The receive screen opens
from the order with each outstanding line's quantity offered, to be
lowered for what did not come; `Receive` makes the receipt and a move into
the location for each line, in one save. A receipt received in part leaves
the rest outstanding; the order is partly received until none is.

## Shipping

A **shipment** is what went out of a sale order at once: a day, a
location, and for each line shipped, how many. The ship screen opens from
the order with each outstanding line's quantity offered (a phantom kit's
as its components' lines), lowered to what is available at the location;
`Ship` makes the shipment and a move out of the location for each line.
Shipping more than is there is refused by the holding's quantity; more
than a line is for is warned of (the model's deontic rule). The order is
partly shipped until nothing is outstanding.

Picking and packing are not steps of their own in the first version
([Extensions](#extensions)).

## Returns

Goods come back against the line they went out on, and go back against
the line they came in on. The money (refunds, credit notes) is not
stock's.

- **A customer return** is what came back of a sale order at once: a day,
  the location it came back to, a reason (Damaged, Wrong item, Not wanted,
  Not used, Other), a note, and a move into the location for each line,
  how many. A **supplier return** is what went back of a purchase order:
  a day, the location it went from, a reason, a note, and a move out of
  the location for each line. Numbered per order: `SO-GAR-0002/1`.
- **No more than went out** (came in), less what came back already: the
  procedure refuses it, and the model's rule says so too (a line's
  returned quantity, the total of its returning moves, is no more than
  shipped, or received). A phantom kit comes back as its components,
  against their lines.
- **What it is worth:** a sale line comes to what of it was kept at its
  price; once all of it came back, to nothing. A return does not make the
  line outstanding again: a replacement is a new line, or a new order.
- **Set aside:** what a returned item becomes is where it is put. A
  location can be set aside (in the catalog's settings): what comes back
  damaged, or waits to be checked, is kept there and is not for sale. On
  hand counts only what is not set aside; from there it is adjusted away
  as damaged, or moved back once checked.
- **Asked for, then returned.** The order's window has Reason and Return
  Line: the model's form RequestCustomerReturn (RequestSupplierReturn), a
  sheet over the order, asks for so many of the line chosen
  (`CustomerReturnLine`, `SupplierReturnLine`), saved **requested**,
  nothing moved yet. Its process, **customer return** (**supplier
  return**: `Model/CustomerReturn.bpmn`, `SupplierReturn.bpmn`), gives the
  catalog's keepers Receive the return (Send the return), the flow
  Selling's ReceiveReturn (Purchasing's SendReturn: ReceiveCustomerReturn,
  SendSupplierReturn), opened from Go > Tasks in the order's window:
  the day, and where it comes back to (goes from), **returned**, its moves
  made as it saves, as `Return` makes them; or **cancelled**. The order's
  window lists its returns. The server's `Return` action on a sale or a
  purchase order (`Server/LBStockActions.h`) still returns at once (a
  return of before, with no state, was returned so). Who may: a keeper of
  the order's catalog asks for one; the staff of the warehouse the goods
  come back to, or go from, return it.

## Holdings

A holding is an item at a location and how many are there. Its quantity,
derived from the moves, changes only as they do; a holding is made by the
first move into its location and kept at zero after the last out, so its
history stays reachable. The item card and the location's screen list
holdings; neither edits a quantity.

## Units, manufacturers, and components

A **unit** (StockUnit) is one of an item told from the others: by its
serial number where it has one (an Apple TV's), or simply itself (a
chain). It is held and moved as itself: a move may move one unit, of its
item, one of it; and a unit is where its latest move left it (`StockUnit
is at Location`, derived), nowhere once moved out. Two units of an item
never share a serial. An item may say who makes it and their number of it
(`StockItem is made by Manufacturer`, `has PartNumber (as MPN)`).

A unit fitted to an asset is a **component** (docs/CSDP.md, A
component): a component change of the asset fits it (into another unit
fitted to it, where it goes into one: a tyre into a wheel set), and may
remove one and put it away at a location. Fitted from stock, it moves out
(a move made for the change, `Fitted`); put away, it moves back in there
(`Removed`). So a spare part on a shelf and the part on the bicycle are
one thing, wherever it is.

**Every asset is a unit** too (docs/CSDP.md, A unit that is an asset):
File > New Asset… makes its product (unless the catalog has it), buys one
on a purchase received at once, or takes it in as opening stock where the
price is not known, and puts it in service, a move out of stock (`Put in
service`). Its make, model and serial are its item's and its own; a
product's **Plan** tab is its maker's maintenance plan, which every asset
of it follows ([MAINTENANCE.md](MAINTENANCE.md#the-makers-plans)). A unit
fitted to an asset may be an asset itself, with its own history.

An item's **Units** tab lists its units and where each is: a location
while it is in stock; out of it, the asset it is fitted to ("Fitted to
Damas '21"), or the asset it is ("In service: Damas '21", "Disposed: …"),
or else what took it out last ("Out: Shipment SO-GAR-0002/1"). So an
asset's product counts none on hand and lists its one unit, the asset;
double-clicking that unit shows the asset's page.

**A unit's serial number and tag** are entered there: **+** adds a unit,
then type its serial number and its tag (what its QR label says) in its
row, and save. On the phone, an item's page has **Units**, with Add Unit…;
a unit's page takes both, typed or scanned. Saved, a unit entered so is
one of those in stock already, where only one location has any not told
from the others yet: the receipt (or other move) that brought in that one
is the unit's. Of several brought in at once, a move of the unit is made
where it is; a warehouse's keeper, who changes no moves, makes one too. How
many are on hand stays as it was. With none in stock, or some at several
locations, the unit is in no place until a move of it.

**Imported from InvenTree** ([SERVER.md](SERVER.md#importing-another-apps-data),
or the desktop's File > Import from InvenTree…): its parts are items (a
manufacturer part's maker and MPN on its item), its supplier parts
supplier items, its stock items with serials units, and its tracking
history moves. A supplier's SKU may be a marketplace's long product slug,
so SKUs have room for 120 characters.

## Labels

Every location and every unit can carry a **label**: a QR code, its name,
and under it where it is (a location) or its serial number (a unit). A
scan then says which one it is. An asset's label is its unit's, the same
one; a place of the maintenance side has a label too, printed, stuck on
and moved in the same way ([MAINTENANCE.md](MAINTENANCE.md#labels)).

1. **A printer is set up** once, on the desktop: **Settings > Printers**,
   **+**, its name, its address (the queue at the print server,
   `ipp://server/printers/name`), its labels' width and height in
   millimetres (58 by 40, unless changed) and its dots per inch. **Print
   Test Label** tries it. It is everyone's, for stock and maintenance alike;
   whoever added it changes it. The server prints, never the desktop or the
   phone, and only on the queues its settings allow
   ([SERVER.md](SERVER.md#label-printers)).
2. **Labels are printed.** On the desktop, **Print Labels…** under a
   warehouse's locations, or under an item's units: those with no label yet
   are ticked, to be changed. On the phone, **Print Label** on a location's
   page or a unit's. With several printers, one is chosen. Each thing that
   has no code is given the next one as it is printed ([Codes](#codes));
   one that has a code keeps it. A code already on
   a shelf can be typed on the desktop (its Code), or scanned on the
   phone (Scan the Code on It…).
3. **They are stuck on.** A label printed is *To stick on* until it is said
   to be stuck on: on the phone, Overview, **Labels to Stick On**, scan
   each one where it now is; on the desktop, the list under Settings > Printers,
   **Mark as Stuck On**. **Print Again…** there prints one that was spoilt.

**Scanned** on the phone (Items, Scan), a location's label opens its page,
what it holds; a unit's, the unit. Where a move, a receipt, a shipment or a
count asks for a location, **Scan Its Label…** chooses it. On the desktop,
a scanner's reading in Stock's search opens either.

### Codes

A thing with no code gets the next of its kind's when its label is
printed. **Settings > Label Codes** has the three kinds (assets and stock
units, warehouse locations, places), each with what its codes start with,
how many digits they have at least, and the next number; what the next code
will be is shown. Choose one, change it in the inspector (or in the list, by
a double click), and Save. Unless changed, they are `LB-00001`, `LC-00001` and
`PL-00001`, and count up by one. Nothing at all before the number is fine
too. Who first changes a kind's keeps it, and only they change it after.

Only the server gives numbers out, so two devices never get the same one.
No number is given twice: one already on something, or ever given before
(even to what was since deleted), is passed over. Changing how the next
codes are made changes none already given. Below is every code given: to
what, by whom, when.

**Codes you already have stay.** A code is plain text that is looked up,
never read for a meaning, so the labels of another system do as they are,
whatever is in them (InvenTree's `{"stocklocation": 1234}`, a maker's
barcode), up to 40 characters: scan each onto its thing on the phone (Scan
the Code on It…), and nothing needs a new label.

A code belongs to the thing, not to its label (`Shared/LBTags.h`), so an
RFID tag could carry the same code later. A code is on one thing only, of
whatever kind.

**A code in use is moved** where it is given to another thing: typed there
on the desktop and saved, or scanned onto it on the phone. Both say what it
is on and ask first. Moved, the first is left with no code and no label,
and what was recorded of each stays its own. Not moved, both are as they
were. The server moves it, so offline it is refused. Giving or moving a
code is for who is responsible for the thing, and moving it for who is
responsible for both ([Who may](#who-may)). Each code given is kept, with who gave
it and when.
Printing needs the server: offline, it is refused, and nothing is printed.

The Assets page's Print Labels… prints on these printers too, or on a
sheet, on an ordinary printer, by the desktop itself
([MAINTENANCE.md](MAINTENANCE.md#labels)).

## Moves: transfers and adjustments

**A transfer** moves so many of an item from one location to another (a
shelf to another, a warehouse to another): `Transfer`, one move with both.
In the app it is asked for first: the item's window's Transfer opens the
model's form RequestTransfer, saved as a `StockTransfer` **requested**
(the item, how many, from where, to where, who asked, when), nothing moved
yet. Its process, **transfer stock** (`Model/TransferStock.bpmn`), gives
the keepers of where it goes from (`keeperAt:<warehouse>`) Move the stock
(the flow Transferring's Move, MoveStock, a sheet over the item's window,
opened from Go > Tasks): **moved**, its move made as it saves, as
`Transfer` makes it (refused where less is held), made by who moved it;
or **cancelled**. A keeper of where it goes from makes its move, wherever
it goes.

**An adjustment** adds or takes away outside any order, with a reason:
opening (the stock an item starts with), found, damaged, lost, expired,
other. `Adjust` makes one move, to or from the location.

**The changelog** (KiWi's): every move, newest first: when, the item, the
location's quantity before and after, what made it, by whom; filtered by
item, location, reason, what made it, a span of days.

## Counts

A **count** is a stock take: at a warehouse or one of its locations, on a
day, by a user, how many of each item were found. `Count` compares each
with its holding and makes an adjustment of the difference (reason
"Count"), and sets the warehouse's last counted day when the whole
warehouse was counted. A count of a location lists its holdings with their
quantities hidden or shown, as the counter chooses; an item found that
was not expected is added.

A count is an object of its own in the model, as a shipment is:
`StockCount` (of a location, on a day, by a user), grouping its
adjustments ([Changes to the model](#changes-to-the-model)).

**Counted, then reviewed.** In the app a count is taken with the model's
form CountStock (the count's window, `AppKit/StockCount.xib`): a line
(`CountLine`) for each item at each place, what was found, what the place
holds shown if the counter asks; submitted, it is saved as **counted**,
and nothing is adjusted yet. Its process, **count review**
(`Model/CountReview.bpmn`), gives a manager of its catalog Review the
count (the flow Counting's Review, ReviewStockCount, a sheet over the
count, opened from Go > Tasks): **posted**, its differences adjusted
as it saves, against what is held then (what is held where it counts
and no line found, none); or **rejected**, to be counted again. A count
reviewed stays as it was. The server's `Count` action still counts and
posts at once (a count of before, with no state, was posted so).

## Assembly

`Assemble` makes so many batches of an assembled kit at a location: a move
out of each component, so many per batch, and a move in of the kit, its
yield per batch; refused where a component is short. `Disassemble` the
other way round. The screen opens from the kit's card, with what it can
make offered.

## Reorder

Each item may have, per warehouse, a reorder point and a level. When what
is available and incoming there falls below the point, the item is due: the
overview lists those due, and `Reorder` makes draft purchase orders, one
per supplier, of a line each for the level less what is available and
incoming. Nothing is ordered until a person confirms the drafts. ("Due" is
a derived fact type: [Changes](#changes-to-the-model).)

## Processes

The orders' steps are also processes, run by WorkflowKit's engine in the
server (`Server/LBWorkflow.h`), their tasks the people's who do them:
**procure to receipt** (`Model/ProcureToReceipt.bpmn`) and **order to
cash** (`Model/OrderToCash.bpmn`), a sale's as the other is a purchase's. Every purchase order
saved as a draft (Reorder's, or one entered) starts it once it is saved.
A manager confirms it, or cancels it, with the model's form
ConfirmPurchaseOrder (the order's `Confirm` or `Cancel`); a keeper receives
its goods with ReceiveGoods (the order's `Receive`), as often as they come;
once nothing is outstanding the process closes the order. The way through
them is the model's flow **Purchasing** (`Model/Purchasing.flow`, ORMKit's
docs/FORMS.md, Flows): the order's window is its EditPurchaseOrder screen;
`Confirm`, `Cancel` and `Receive` are its triggers, each opening its form's
sheet over the order (on the order, or given it), and the sheet's Submit
and Cancel close it back to the order. Its entries Confirm and Receive are
what the tasks are done with (`ormkit:flow:Purchasing.flow#Confirm`): a
task opened from Go > Tasks opens its order's window with its step's
sheet at once. `make check` checks that the window's views have each
screen's form and each trigger (`Tests/contract-check.py`). Each step is
done with its form: what the form enters is saved as the logbook's facts
(the order's state; a receipt, numbered the order's next, recorded by who
received it and when, and its moves, each move's item, place, moment and
maker worked out by the model as it is saved), then the form's instance is
submitted to the task (WorkflowKit's `SubmitForm`), which completes it, its
elements the process's variables (`orderState`). The facts alone complete
no task. The forms and the flow are the model's (ORMKit's docs/FORMS.md):
the process imports the model and the flow, deployed beside it, and what a
task is done with is checked as the processes are built (`wf-build`).

A sale goes the same way, with the flow **Selling** (`Model/Selling.flow`):
every sale order saved as a draft starts order to cash (not a service's
sale of its parts, shipped as it is saved); a manager confirms it or
cancels it with ConfirmSaleOrder; a keeper ships its goods with ShipGoods
(the order's `Ship` and `Ship Outstanding`, from the place chosen), as
often as they go; once nothing is outstanding the process closes it. An
order a form confirms is confirmed as `Confirm` does it, wherever it is
saved: refused with no lines, a sale's phantom kits expanded. A shipment's
moves are worked out as it is saved: each of its line's item, from where it
went, made by who recorded it, when.
**Tasks** (the sidebar's Work, or Go > Tasks) lists the open tasks,
the oldest first, each with its order; Open shows the order in the main
pane, titled with the task, where its step is done. Its API is the server's
`workflow/` (WorkflowKit's `WFODataService.h`); with no one signed in, a
trial user may work every task. `Tests/process-check.py` runs it over
HTTP. Stock counts, and picking and packing, are to follow: what a count
found, and picks and packages, are not facts of the model yet.

## Overview and history

**Overview** (KiWi's): the catalog's statistics (items, total quantity,
total value at price and at cost, total weight and volume, categories,
locations, suppliers), the items due for reorder, the open orders, the
next counts due.

**An item's history**, a location's, an order's: their moves, as the
changelog shows them.

## Parts used by services and tyre changes

A service or a tyre change that uses parts sells them to the asset's
owner. Stock leaves a warehouse one way only: as a sale shipped.

- **The sale:** the record has a sale order of its own, named by it, in the
  parts' catalog. It is to the customer the owner is there: the contact that
  stands for them, made the first time (named by the catalog and their
  email), and its customer.
- **The parts:** the sale's lines, each of an item and how many, at its unit
  cost (none: at its price; neither: refused). Charging more is invoicing's,
  later.
- **Where from:** the sale ships from a location, chosen on the form. The
  device remembers the last one used.
- **Shipped as the record is saved:** confirmed where a draft, then every
  line's outstanding shipped. This runs on the record's day, at its moment,
  by whoever entered it, so the phone and the server make the same shipment.
  It is part of the save, on the server and on the phone, as automatic
  completion is (`lb_shipPartsOfChangedEvents:`).
- **Short:** refused, as any shipment is ("Shelf A holds 1 of Brake pad,
  not 2"). Buy it in and receive it first.
- **Fewer used after all:** said as how many were used. What of the line
  was not shipped yet is taken off; what was comes back where it came
  from, a customer return of the sale for Not used, and the sale comes to
  less. More used: the line is for more, shipped as the record is saved.
  None used of a line nothing of which was shipped: the line goes. A line
  changed by hand to less than was shipped is refused.
- **The service's cost:** its items' and its parts', less its discount.
- **Where:** the phone's service form has Parts (a part tapped: how many
  were used); the desktop's service and tyre change forms have a Parts…
  panel (Set Used, and Remove: none used).
- **Who may:** the staff of the warehouse the parts ship from, keepers
  among them, make and change such a sale and its lines. The catalog's
  warehouse staff make the owner's contact and customer.

### Parts reserved by work orders

A work order (a service not done yet, docs/CSDP.md's A service) takes its
parts the same way, as a sale of them, but its state says what becomes of
them, as SAP's reservations become goods issues:

| The order | Its parts' sale | In stock |
|---|---|---|
| a draft | a draft | nothing yet |
| planned (released, in progress) | confirmed, nothing shipped | reserved: committed, not available to others; short where more than is held (reorder then sees them) |
| done, closed | shipped, as the order is saved, on its day and at its moment | out |
| cancelled | cancelled | given back: no longer committed |

More than is held may be reserved: what is short is to be bought. Done,
the shipment is refused where the location holds too few, as any is.
More or fewer wanted while it is planned: the line changed, nothing
shipped. On the desktop, the work order's Plan sheet has Parts… (the
record's Parts panel, titled Parts reserved for it).

Offline on the phone, the service and its sale refer to each other, and
ODataSync cannot send two such new objects yet (ODataKit#61). Until it
can, the phone keeps them waiting; the desktop sends them as one change
set.

## Who may

| | Owner | Manager | Keeper |
|---|---|---|---|
| catalog, items, kits, categories, suppliers, customers | yes | | |
| warehouses, locations, staff | yes | locations of theirs | |
| print labels, say they are stuck on | yes | at theirs | at theirs |
| give a location a code, or move it | yes | at theirs | |
| give a unit a code, or move it | yes, and its asset's owner | | |
| orders: make, confirm, close, cancel | yes | yes | |
| receive, ship, return, transfer, adjust, count, assemble | yes | at theirs | at theirs |
| a record's parts: its sale, from where it ships | yes | at theirs | at theirs |
| see the catalog | yes | yes | yes |

Label printers and how codes are made are no catalog's: everyone signed in
sees them and may add a printer; one is changed, tried and removed by who
added it, and a kind's codes by who first set them.

It is `Server/Logbook.permissions.plist`, as relations (ODataKit's
permissions file): the service checks every read, write and action
against it, and an action asks it of what its parameters name (a keeper
where it ships from). The build checks the file against the model. The
model's rules check what each request leaves.

## Names

What a procedure makes is named, as reminders' are (a name-based UUID in
Logbook's namespace):

| What is made | Its name |
|---|---|
| a phantom kit line's component line | `<kit line id> component <item id>` |
| a receipt, a shipment | `<order id> receipt <n>`, `<order id> shipment <n>` (n counted up) |
| a return | `<order id> return <n>` (n counted up) |
| a receipt's, shipment's or return's move | `<receipt, shipment or return id> for <line id>` |
| an assembly's moves | `<assembly id> uses <item id>`, `<assembly id> makes` |
| a count's adjustment | `<count id> for <item id> at <location id>` |
| a holding | `<item id> at <location id>` |
| a label | `label of <location, unit or place id>` |
| a reorder's draft order, its lines | `reorder <rule date> from <supplier id>`, `<order id> for <item id>` |

A holding named by its item and location is one holding however many
devices make it.

## Platforms

- **The server** runs every procedure as an action bound to what it acts
  on (`Server/LBStockActions.h`), saved whole or refused (400, the
  procedure's words), each by whom the table above lets:

  | Action | Bound to | Parameters | Answers |
  |---|---|---|---|
  | `Confirm`, `Close`, `Cancel`, `Reopen` | an order | | the order |
  | `ExpandKits` | a sale order | | the order |
  | `Ship` | a sale order | `Lines` {line id: quantity}, `From`, `Day` | the shipment |
  | `Receive` | a purchase order | `Lines` {line id: quantity}, `At`, `Day` | the receipt |
  | `Transfer` | an item | `Quantity`, `From`, `To` | the move |
  | `Adjust` | an item | `Quantity` (less than none: out), `At`, `Reason`, `Note` | the move |
  | `Assemble` | a kit | `Batches`, `At`, `Day`, `Disassemble` | the assembly |
  | `Count` | a warehouse | `Location` (none: all of it), `Found` [{Item, Location, Quantity}], `Day` | the count |
  | `Reorder` | a warehouse | `Day` | the drafts |
  | `PrintLabels` | a printer | `Locations` [id], `Units` [id], `Places` [id] (200 at most) | the labels |
  | `TakeCode` | a location, a unit, a place | `Code`, `From` (what it is on now, where it is in use) | nothing |
  | `TestPrint` | a printer | | nothing |

  An order or a count posted with no number is given the next.
- **The desktop app** shows stock in its one window: the sidebar lists
  each catalog's Overview (with what is held weighs and takes up, in the
  catalog's units), Items, Purchases, Sales, Counts, Changelog (each move
  with what its locations held before and after), and its settings, a
  row a page: Warehouses (and the chosen one's locations), Contacts (its
  customers and suppliers), Categories, Printers (and the labels to
  stick on), and Settings (its name,
  currency, prefix and units); one save saves them all. File > Save
  and File > Revert to Saved act on the screen shown (the logbook's
  page, an item, an order, a catalog's settings, the lists); the
  screens have no buttons of their own for them. What a
  list shows opens in the main pane, which edits it: an item (its stock,
  recipe, suppliers, codes, units, size, reorder rules), an order, a
  count being taken; Back returns to the list. A move opens what made it
  (Open, or a double click, in an item's moves and the changelog): its
  order, its count, a part's record on the vehicle's page. Amounts are
  in a currency chosen beside them. Each screen has its own context and
  reads only what it shows; after a save or an action it says stock
  changed, and the others read theirs again.
  The actions are the server's, as the Reminders tab calls them.
- **The iOS app** shows stock in place of the logbook when asked (the
  Vehicle tab's Stock row; Settings' row back, and it stays so across
  launches): KiWi's tabs, Items, Orders, Overview, Settings. On the phone
  an item is looked up, added and edited, its stock adjusted and moved;
  an order's lines shipped or received, one or all; a count taken and
  posted; a location looked up, labels printed and ticked off. It runs the procedures in its own store, as the server does,
  and syncs. A catalog's setup, recipes, supplier items and codes are the
  desktop's.

## Changes to the model

Made (`LBStockTests` checks each), as the design above needs them:
1. **A holding's quantity derived from the moves,** stored: its moves to
   its location less those from it, of its item. (Of its lot too, once
   there are [lots](#lots-serials-and-expiry): the holding should be
   designed for them now.)
2. **Committed, available, incoming,** per item, derived and stored.
3. **A count:** `StockCount` of a location, on a day, by a user, a move
   part of at most one, those moves adjustments of reason "Count".
4. **Due for reorder:** `ReorderRule is due`, derived (available and
   incoming below its point).
5. **Numbers:** a document's number is the app's prefix for its kind
   (`PO`, `SO`, `RC` a receipt, `SH` a shipment, `CT` a count), the
   catalog's own prefix as its owner types it in setup (`GAR`), and a
   running number of that kind in the catalog: `PO-GAR-0042`. The running
   number is the model's (`RunningNumber`: unique per catalog for orders,
   per order for receipts and shipments, per warehouse for counts); the
   text is made from it. A supplier's or customer's own reference is a
   fact of its own.
6. **Contacts:** `Contact` and `Address`; `Customer` and `Supplier` each of
   one contact, in its catalog; a sale order's ship-to and bill-to, a
   shipment's ship-to.
7. **SKUs, supplier items, codes:** `StockItem has SKU` (required, unique
   per catalog); `SupplierItem` (the supplier's SKU, cost, pack size,
   minimum, lead days; one preferred per item) for what was one supplier
   per item; `ItemCode` (code, kind, units) for KiWi's tag.
8. **Returns:** `CustomerReturn` of a sale order, `SupplierReturn` of a
   purchase order, a move part of at most one document; `Move returns
   SaleLine` (`PurchaseLine`), the lines' returned quantity derived and
   stored, no more than shipped (received); a sale line's amount less what
   came back; `Location is set aside`, left out of an item's total.

## Steps

1. Done: the model's changes above, and `LBStockTests` for each.
2. Done: the procedures, in `Shared/LBStockProcedures.h`, checked by
   `LBStockTests`: holdings made by moves, transfer and adjust, assemble
   and take apart, orders numbered, confirmed (expanded), closed,
   cancelled and reopened, receive and ship, count, reorder.
3. Done: the server's actions and permissions (`Server/LBStockActions.h`,
   `Server/Logbook.permissions.plist`), checked over HTTP by
   `Tests/serve-and-check.py`.
4. The desktop Stock window: items and the item card, then orders,
   receiving and shipping, then the changelog, counts, overview, setup.
5. The iOS tabs.

## Extensions

How the design grows toward a warehouse system, each in the model's terms,
each approved. None is in the first version; each is drawn so the first
does not have to be undone for it. Picking and packing and lots are as
ShipStream has them; fulfilment orders are Shopify's.

### Picking and packing

A shipment becomes a process of three steps, each with its moves, so
holdings say where the goods are at every step:

```
Location is a staging area.
Pick(.id) is for Shipment; is assigned to User; was done at Moment.
Move is part of Pick.                        -- a bin to the staging area
Package(.id) is of Shipment; weighs Weight; measures Size×3;
  has TrackingNumber; is sent by Carrier.
Package holds Quantity of SaleLine.          -- what is packed in it
Shipment was shipped on Date.                -- now optional: planned first
```

- **Planned:** a shipment is made with its lines and quantities and no day:
  what is to go out. What it plans is committed, as now.
- **Picked:** each pick moves its lines' goods from their bins to a staging
  area, a keeper per pick; picking follows the bins' order (a location's
  sequence) and, with lots, the earliest expiry first.
- **Packed:** packages are made and filled; each says what it holds of each
  line, its weight and size; a packing slip lists them.
- **Shipped:** on the day it goes, a move of each line out of the staging
  area, and its tracking numbers.
- Its state is derived and stored, as an order's is, so lists and queries
  read it: planned, picked (every line picked), packed (every line
  packed), shipped (it has its day).
- For a small shop it stays one step: `Ship` picks, packs nothing and ships
  at once, as in the first version.

### Lots, serials and expiry

Serial numbers are in (Units, above), as designed here: a unit of an item,
of a serial unique per item, where its last move left it. Lots and expiry
are still to come.

Some items are kept by lot (food, medicines, paint: what came in together,
with one expiry), some by serial number (one of each: tools, machines).

```
StockItem is kept by lot.  StockItem is kept by serial.   -- not both
Lot(.id) is of StockItem; has LotNumber; expires on Date; was made on Date.
For each StockItem and LotNumber, at most one Lot is of it and has it.
Serial(.id) is of StockItem; has SerialNumber; (unique per item).
Move is of Lot.  Move is of Serial.
Holding is of Lot.                           -- optional; one per item, location and lot
```

- A move of an item kept by lot names its lot, and its lot is of its item
  (a join subset); one kept by serial names its serial and is of 1.
  An item kept by neither names neither.
- **Holdings are kept per lot:** one per item, location and lot (none where
  the item has no lots). The derived holding quantity of the first version
  sums the moves of its item at its location and, where it has one, of its
  lot: designed so now, nothing changes when lots come.
- A serial is where its last move left it: `Serial is at Location`,
  derived. A serial shipped is gone; returned, it is back.
- RFID: a unit's, or a location's, EPC is its tag (an SGTIN, its GTIN and its serial,
  or a code of the catalog's own); a tag read is the unit it is on.
- Expiry: picking takes the earliest expiry first; the overview lists lots
  expiring soon; an expired lot is adjusted away (reason "Expired").
  The item's own expiry date of the first version moves to its lots.
- Receiving asks the lot (number, expiry) or the serials of each line kept
  so; a count counts per lot.

### Fulfilment orders

When one sale ships from several warehouses, what ships from where is
decided before any of it is picked. Shopify calls that a fulfilment order:

```
FulfilmentOrder(.id) is of SaleOrder; is from Warehouse;
  is in FulfilmentState ('Open', 'In progress', 'On hold', 'Closed', 'Cancelled').
FulfilmentLine(.id) is of FulfilmentOrder; is for SaleLine; is for Quantity.
Shipment is of FulfilmentOrder.              -- its sale order through it
```

- **Routing:** on `Confirm`, the order's lines are assigned to warehouses:
  all to one that has everything available, else split, the most to the
  one with most; each warehouse's share a fulfilment order. A person can
  move a line, or a share of it, to another, or hold one.
- A sale line's fulfilment lines add up to it (a rule); a shipment ships
  only what its fulfilment order assigns, from its warehouse's locations.
- **Committed per warehouse** follows: a warehouse's fulfilment lines'
  outstanding. With it, available per warehouse, and reorder rules that
  look at their own warehouse (the per-item first version says per
  item).
- A warehouse's keepers see their fulfilment orders as their work list:
  open, in progress, on hold.
- The purchase side's counterpart (an advance shipping notice: what a
  supplier says is on its way, to which warehouse) can come the same way.

### Bills of materials with revisions

A kit is an item, so it has a SKU and is sold and kept by it. Its recipe
has no identity of its own: one recipe per kit. Where an item is made by
more than one recipe, or by revisions of one (v1, v2), the recipe becomes
an object, `BillOfMaterials` (of an item, its revision, one of them
current), and the kit lines are its rather than the item's; assemblies
and expansions then say which they followed.

### Costing

The item's unit cost is a fact as the person enters it. Next: each receipt
line's cost, and the item's average cost worked out from them (moving
average), so the stock's value is at what it cost; a sale line's margin at
it. FIFO costing needs lots, and comes after them.

## Decisions

1. A holding's quantity is derived from the moves, and stored.
2. A count is a `StockCount`, grouping its adjustments.
3. Committed, available and incoming are per item for now; per warehouse
   comes with fulfilment orders.
4. Numbers: the app's prefix for the kind of document, the catalog's own
   prefix that its owner types in, and a running number
   ([Changes](#changes-to-the-model), 5).
5. The desktop app's stock is a place of its one window (the sidebar's
   Stock).
