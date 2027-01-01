# Maintenance: assets, plans, work orders, failures

Logbook keeps any asset a person maintains, not only cars: a generator, a
power station, a boiler, a tool. This page says what the app does with
them. The model behind it, and why it is so, is in
[CSDP.md](CSDP.md); stock is in [STOCK.md](STOCK.md), reminders in
[PROCESSES.md](PROCESSES.md).

## Assets

**File > New Asset…** adds one, in one sheet: its name, its kind or class,
its make and model, its serial, when it was acquired, for how much and
from whom, and what its meter counts in, and the reading it was acquired
at. A vehicle (a car, a motorcycle, a bicycle) also has a year and a
registration; an asset of another class does not show them.

Every asset is a **unit of a product** in Stock. Adding one makes the
product (its make and model) unless the catalog has it already, a
purchase of one from the seller, received, and the unit put in service.
So its make, model and serial are the product's and the unit's, and its
acquisition is the purchase's: none of them is typed twice. Bought for a
price not known (a gift), the unit comes in as opening stock instead. In
Stock, the product has none on hand, and its **Units** tab lists the
asset as its unit, "In service: Damas '21"; double-clicking it shows the
asset's page.

**Maintenance > Assets** lists every asset the user owns or shares (below);
opening one shows its page, whose **Asset** tab is its details. Its **class** (Generator, Power
station; a vehicle's kind is its class) groups like assets for the
indicators. Its **criticality** (high, medium, low) says how much depends
on it. Its **state** is worked out, never set: in service; out of service
while a downtime lasts; in stock while its unit is on a shelf; disposed
of once sold or scrapped.

Beneath them, the asset's **details** are what its class describes its
assets by: a generator's rated power, in kW. Each is a row, its value
typed in, and emptied to take it off. **Add Detail…** adds one to the class,
with its unit: from then on every asset of the class has a row for it,
everyone's, and it is kept for good. The values are changed by the asset's
owner.

## The maintenance pages

The sidebar's **Maintenance** has the pages a CMMS shows, each also in
the Go menu:

- **Assets**: every asset, its kind, state, criticality, latest reading,
  the reminder due first and its open work orders. **+** is New Asset…;
  **Open** (or a double click) shows the asset's page, with Assets still
  chosen in the sidebar.
- **Locations**: the places (below), as a tree, each with the assets in
  it and the crews covering it.
- **Requests**: the work asked for on the assets chosen (below), Open,
  Answered or All, the most urgent first. **+** is New Request….
- **Work Orders**: the work orders of the assets chosen, Open, Done or
  All. **+** is New Work Order… (also File > New Work Order… and the
  sidebar's +); **New Job…** is the same work on several assets (below);
  **Open** shows the work order.
- **Preventive Maintenance**: every schedule in force, the maker's plans'
  and the owner's own, the one due soonest first. **Open** shows the
  asset's reminders, where schedules are kept.
- **Calendar**: a day, a week or a month of the reminders (done, open,
  overdue, planned) and of the work orders not done yet, each on its
  planned day; of several assets, a job's orders on a day are one row,
  the job ("0 of 20 done"), which opens the job's page. **Open** (or a double click) on a row of the list beneath
  shows its work order, or its schedule and reminder among the asset's
  reminders.
- **Crews**: the crews (below), each with its members and the places it
  covers.
- **Indicators**: the Maintenance report (below).

The **Assets** field of Work Orders, Requests, Preventive Maintenance and
the Calendar says the assets they show; its **Choose…** opens a picker of
every asset, searched, each with a box to tick: all (none ticked), one,
or several. Its **Area** column says where each asset is, and its **Area**
pop-up narrows it to a place, the places within it included. The choice
is the same on all of them. Each list has a search
field, and the inspector shows its chosen row.

## Places and crews

A **place** is a site, an area within a site, or a system within an area
(ISO 14224's levels 3 to 5): the Leipzig yard, its generator room. Places
are their own tree, apart from stock's locations; a warehouse may be at a
site.

On **Locations**, **New Place…** adds a site, or an area within the place
chosen. **Install…** puts an asset at the place chosen, and **Take
Away…** takes the asset chosen away from it. Each is an installation,
kept among the asset's records with its moment and a note, so the asset's
page says where it was and when. An asset lies in the place it is
installed at and in every place that is within. A place with assets or
places in it is not removed.

![Locations on macOS: the house and its garage, the generator installed there](images/macos-locations.png)

A **crew** keeps the places it covers. On **Crews**, **New Crew…** adds
one; **+** under Members adds a member from a day, until a day or for
good; **+** under Covers picks the places it covers. A membership is in
force from its first day to its last. While it is in force, the member
sees the assets in the crew's places, those within them too, and records
on them; the work orders assigned to them are theirs to do. Before it starts and after it ends, the member
sees none of it. Whoever **oversees** a place sees the same, and changes
nothing.

![Crews on macOS: the weekend crew, its members in force, the house it covers](images/macos-crews.png)

## Work at a place

A work order is on an asset or at a place, never both: cleaning the
generator room is the room's, a generator's repair the generator's,
wherever it stands. On **Locations**, **New Work Order…** makes one at the
place chosen: what it is for and its type. Its process
(`Model/PlaceWorkOrder.bpmn`) is an asset's work order's: **Plan the work**,
the task of the place's keeper (or the keeper of what it is within), sets
when, which crew and whom; **Do the work**, theirs or the assignee's, says
when it was done, by whom, and the tasks; done, it is closed. It has no
reading. Work Orders and the Calendar list it beside the assets' work, at
its place, with every asset shown. Whoever works at the place sees it
and records on it; whoever oversees the place sees it. A place's work
counts in no asset's indicators, and a place with work is not removed.

## Jobs

A **job** is the same work on several assets, often identical units: the
oil service of twenty generators. **New Job…** (Work Orders) asks for its
assets (those the Assets field has chosen, or Choose…), its title and
type, and makes the job and a work order of each asset. The job's page
lists its orders, and **Plan…** plans the job once (`Model/MaintenanceJob.bpmn`,
**Plan the job**, the task of whoever raised it): its date, crew, person
and type become each order's, and each order is planned, its own Plan the
work done. Each order is then done on its own, at its own reading, with
its own parts and failures, so that each asset's history and indicators
are its own. A job is done once each of its orders is done or cancelled.

**New Job from Due…** (Work Orders) offers the work of a maker's plan due
on two assets or more, overdue or within 30 days: "Oil service, 20
assets". The one chosen opens New Job filled in, its assets, title and type;
each order is raised from its asset's reminder, which it closes once done.
Work that has an open order already is not offered.

**Put Off…** (a job's page, its order chosen) takes one asset out of the
job to another day: its order is cancelled there, and raised again on its
own for the day given, with what it was for and what it was raised from.
The rest of the job goes on.

![A job's page on macOS: the spring check of two cars, its orders](images/macos-job.png)

## Labels

An asset and a place can each carry a **label**, its QR code read by a
phone's camera. An asset's code (its **Tag**) is its unit's in stock, so
one label does for both, and it goes where the asset goes. A place's code
is its own and stays there.

**Print Labels…** asks which: under Assets, those the Assets field has
chosen ticked; under Locations, the places with no label yet. Then it asks
which label printer (Settings > Printers, the same ones as stock's), the
server printing on it ([STOCK.md](STOCK.md#labels)), or for assets a sheet: A4, 3 by 8 labels of
70 by 37 mm (as Avery 3474's), printed by the desktop. What has no code is
given the next one first, by the server: `LB-00001` an asset's, `PL-00001`
a place's, or as Settings > Label Codes says ([STOCK.md](STOCK.md#codes)).
On the phone, an asset's page and a place's page print theirs.

A label already there is used as it is: its code typed on the asset's page
(Tag) or the place's (Code) on the desktop, or scanned on the phone (Scan
the Code on It…). One that is on something else is moved, asked first
([STOCK.md](STOCK.md#labels)).

**Scanned** on the phone, a place's label opens the place, its assets and
its open work; an asset's, the asset. On the desktop, a scanner's reading
in Stock's search opens the place under Locations.

Who may:

| | An asset's | A place's |
|---|---|---|
| print a label, say it is stuck on | who uses it, or keeps its warehouse | its keeper, its crews |
| give a code, or move it (both things') | its owner, its catalog's | its keeper |

## Meters

Each asset has a meter in one unit: km or mi, hours, charge cycles, kWh;
or none (a bicycle, whose distance is its trips'). The Asset tab's
**Meter** chooses it (a vehicle's a distance), and **No meter** takes it
away. Every event at a
reading (a fill-up, a service, a failure, a meter reading) reads it.
Schedules by usage, fuel consumption (L/h for an asset metered in hours)
and the cost per unit of usage go by it.

## Assets in assets

A unit fitted to an asset by a component change may be an asset itself,
with its own meter, records and warranty: a power station's extra
battery, an engine. Its records then **concern** what it was fitted in at
the time, however deep: the battery's failure while it was in the station
is the station's too, in its logbook report (marked with the battery's
name) and its indicators. Taken off, its later records are its own
again, and the station keeps those from while it was fitted. A service of
the station may repair the battery's failure from then; a failure from
before it was fitted, or after it was removed, is refused.

## The maker's plans

A product's **plan** (Stock > the item > **Plan**) is its maker's
maintenance: tasks or checklists, each every so many km or hours, every
so many months, or both. Every asset of the product follows it: each plan
task gives the asset a schedule, whose work and intervals are always the
plan's. A unit fitted to an asset brings its plan with it: a chain's
replacement every 3,000 km is the bicycle's while the chain is on it.

The owner cannot change or remove a plan's schedule; they add schedules
of their own beside it. Moving or cancelling one of the plan's reminders
is allowed, but it is recorded, and the app warns that it departs from
the maker's plan.

## Work orders

A **service is the work order**, from planned to done. Its states are
Draft, Planned, Released, In progress, Done, Closed and Cancelled, and its
**type** says why it is done (EN 13306): preventive, predetermined (by a
schedule) or condition-based (an inspection said so); or corrective,
immediate or deferred (after a failure).

A service recorded after the fact, as most are, is saved Done. One saved
as a Draft starts a maintenance order (`Model/MaintenanceOrder.bpmn`):

1. **Plan the work**, the asset's owner's task: when, by whom, its type,
   and the parts it takes from stock, which are reserved for it (they are
   committed, not available, until it is done).
2. **Do the work**, the assignee's or the owner's: when it was done, at what reading, the
   tasks done and their costs, the labour (hours, by a user or a garage),
   the failures it repaired.
3. Done, the order is closed by its process, and its parts leave the
   shelf.

**New Work Order…** asks for the asset, what the work is for and its
type (corrective, deferred, unless said), saves it as a draft, which
starts its order, and shows it with Plan the work's sheet over it.
**Go > Tasks** (the sidebar's **Work > Tasks**) lists the open steps; Open
shows the work order, its step's sheet over it. An order can be
cancelled at either step.

### Several work orders at once

Work Orders takes several rows chosen together. **Change…** gives them a
day, a person, or both: what is ticked is set on each, and a draft given a
day is planned by it. **Cancel Orders…** cancels them, once confirmed. Both are
for orders not done yet, and of the assets' owner or whom they are
assigned to.

### Work requests

A **work request** asks for work on an asset: what is wrong or wanted, how
urgently. Anyone who uses the asset may ask: **New Request…** on the page
Requests (Go > Requests). Inspections ask too (below). The asset's owner
answers it: **Make Work Order…** makes a draft order of it, which says
the request it came from, and goes on to plan it; **Turn Down** says no, and
**Ask Again** takes that back.

### On the phone

The phone's **Work Orders** tab lists the work orders of the assets
chosen (**Assets**, at its top left), Open, Done or All; **+** makes one,
then plans it. A work order's page offers **Plan…** (when, for whom, its
type; planned or cancelled) and **Do the Work…** (when, at what reading,
the tasks done and their costs; done or cancelled), as its state allows.
Each step is submitted to its task; without a connection it waits, and
goes after the next sync. The **Calendar** tab shows a month of the
chosen assets' reminders and work orders; a work order's row opens it.
Plans, schedules and the assets' data are the desktop's.

Work Orders' **Areas** lists your areas, each with its assets and open
work orders, the open work at them, and the open jobs. A job's page is its checklist of units;
**Scan** reads a unit's label and opens its order in the job. An order
of a job has **Put Off…**, for another day.

Work Orders' **Requests** lists the work asked for; a request's page makes
a work order of it or turns it down, for the asset's owner. **Request
Work…**, on an asset's page, asks for some. The asset's page has its details
too, each changed by a tap.

## Failures and downtime

A **failure** (ISO 14224) records what went wrong with an asset, when and
at what reading: its mode (what was seen), mechanism, cause, how it was
found, its impact (critical: it stopped; degraded; incipient), and the
part that failed, if known. A **downtime** is a time the asset could not
work: after a failure, or planned, for preventive work; one not ended yet
leaves the asset out of service. A corrective service names the failures
it repaired, which must have happened before it.

## Condition-based work

A checklist question may call for a task: an option ("the low beams are
not working": Lamp replacement), or a measurement out of its limits (a
battery's health under 80%: Battery replacement). An inspection that
answers so raises a work request for the task when it is saved.

## Warranties

A warranty is a document of its asset, ending on a date, at a usage
(800 cycles), or whichever comes first; one for a unit that is no asset (a
chain) covers the unit.

## Indicators

**Reports > Maintenance** gives, for each asset over a period, and summed
by class, EN 15341's indicators:

- **Downtime** and **uptime** (the hours it was kept, less its downtime);
- **failures**, and **MTBF** (uptime over failures) and **MTTR** (downtime
  after failures over failures);
- **availability**: uptime over uptime and downtime;
- **preventive share**: the preventive services' cost, and labour hours,
  over all services';
- **maintenance cost per usage**: the services' cost over the meter's
  difference;
- **backlog**: work orders neither done nor cancelled at the period's end;
- **schedule compliance**: the reminders due in the period done on time;

and the failures counted by mode and by maintainable item. An asset counts
its components' records from while they were fitted.

## Updating from 0.7

Logbooks kept before assets were units are updated once, by the server,
as it opens its store with the new version:

- each vehicle becomes a unit of its product, found in its owner's
  catalog by its make and model, or made there; its VIN is the unit's
  serial; it comes in by a purchase on the day it was acquired, for what
  it cost (from 'Previous owner'), or as opening stock where the cost is
  not known;
- its schedules become its product's plan, and each then follows its plan
  task, its reminders kept. Two vehicles of one product share one plan;
  the same task at other intervals (one Golf's oil every 15,000 km,
  another's every 20,000 km) is kept as two plan tasks, a conflict, said.

The update cannot know which schedules were the maker's and which the
owner's own, so it ends with a review, **Work > Review the Update** in the
sidebar:

- each schedule that follows a plan now, with its product, its work and
  intervals, and the conflict, if any; **Take Off the Plan** makes the
  chosen one the asset's own;
- the open reminders, the overdue first, for the services already done to
  be entered: **Show in Reminders** goes to the chosen one;
- **Done Reviewing** closes the review, and it leaves the sidebar.

The phone sets its own store aside (`Logbook-before-assets.sqlite`) and
syncs again from the server, so no two devices make the same product.
