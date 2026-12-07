#!/usr/bin/env python3
"""A logbook to look at: two cars and their last four months, written to a
server as a user's (the README's pictures are of it). Every date is counted
back from today, so it is never stale.

    Tests/sample-logbook.py http://127.0.0.1:8080/odata/ you@example.org

The Golf: a fill-up every twelve days or so, an oil change and its
schedule (and the brake fluid's, and the yearly inspection's, which come
due soon), a one-off reminder of the winter tyres, parking, a car wash,
its insurance, a trip, and Sam driving it too, a work order for its
brakes waiting to be planned and its wipers planned for the coming days;
the Octavia: a few fill-ups of diesel, its oil's schedule and an
inspection planned; the garage's generator, metered in hours: serviced
by its maker's plan, then failed to start, down until its repair; its
oil every 50 h, its next service planned. Their spare parts in stock, on
shelves of the Main warehouse: an order of them partly received, a sale
shipped, a count one short, a reorder drafted. A server with no sign-in
takes the email as the user's.
"""
import datetime
import json
import sys
import urllib.error
import urllib.request
import uuid

root, email = sys.argv[1], sys.argv[2]
today = datetime.datetime.now(datetime.timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)


def request(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(root + path, data=data, method=method,
                               headers={"Content-Type": "application/json", "Accept": "application/json"})
    try:
        with urllib.request.urlopen(r, timeout=30) as response:
            return json.loads(response.read() or b"{}")
    except urllib.error.HTTPError as e:
        sys.exit("%s %s: %d %s" % (method, path, e.code, e.read().decode()))


def moment(days_ago, hour=9):
    return (today - datetime.timedelta(days=days_ago, hours=-hour)).strftime("%Y-%m-%dT%H:%M:%SZ")


def day(days_ago):
    return (today - datetime.timedelta(days=days_ago)).strftime("%Y-%m-%d")


def record(vehicle, kind, **fields):
    body = {"@odata.type": "#Default." + kind, "Id": str(uuid.uuid4()),
            "EnteredBy@odata.bind": "Users('%s')" % email, "Vehicle@odata.bind": "Assets(%s)" % vehicle}
    body.update(fields)
    request("POST", "Records", body)
    return body["Id"]


def event(vehicle, kind, days_ago, km, **fields):
    fields.update({"Timestamp": moment(days_ago, fields.pop("hour", 9)), "Driver@odata.bind": "Users('%s')" % email})
    if km is not None:
        fields.update({"MileageQuantity": km, "MileageDistanceUnit@odata.bind": "DistanceUnits('km')"})
    return record(vehicle, kind, **fields)


def vehicle(name, make, model, year, fuel, plate):
    """Made as Stock makes an asset (the user's MakeAsset: its product, a
    unit of it, bought, put in service), then what only a vehicle has."""
    made = request("POST", "Users('%s')/Default.MakeAsset" % email,
                   {"Name": name, "Make": make, "Model": model, "Kind": "Car", "Year": year, "Fuel": fuel,
                    "Day": moment(4000)})["Id"].lower()
    request("PATCH", "Assets(%s)" % made, {"@odata.type": "#Default.Vehicle", "RegistrationNumber": plate})
    return made


request("POST", "Users", {"Email": email, "PersonName": "Alex Morgan", "Currency": "EUR"})
for name in ("Parking", "Car wash"):
    request("POST", "CostKinds", {"@odata.type": "#Default.ExpenseKind", "Name": name})

golf = vehicle("Family Golf", "Volkswagen", "Golf VII", 2016, "Petrol", "B-AM 2016")
# Driven by Sam too, whom the owner shares it with.
request("POST", "Users", {"Email": "sam@example.org", "PersonName": "Sam Morgan"})
request("POST", "VehicleDrivers", {"Vehicle@odata.bind": "Assets(%s)" % golf, "User@odata.bind": "Users('sam@example.org')"})
octavia = vehicle("Work Octavia", "Skoda", "Octavia Combi", 2019, "Diesel", "B-AM 4719")

# The Golf's fill-ups: 41 to 47 litres, every twelve days, about 560 km apart.
km = 61840
stations = ["Shell", "Aral", "TotalEnergies", "Aral", "Shell"]
prices = [1.79, 1.76, 1.82, 1.74, 1.77, 1.81, 1.78, 1.75, 1.80, 1.73]
for i, days_ago in enumerate(range(118, 0, -12)):
    litres = 41 + (i * 3) % 7
    km += 540 + (i * 37) % 60
    event(golf, "FillUp", days_ago, km, hour=13, Fuel="Petrol", Station=stations[i % len(stations)], FilledTheTank=True,
          VolumeQuantity=litres, **{"VolumeVolumeUnit@odata.bind": "VolumeUnits('L')"},
          TotalAmount=round(litres * prices[i % len(prices)], 2), TotalCurrency="EUR")

# The oil changed 100 days ago, and its schedule started from it; the brake
# fluid's every two years, last 22 months ago; the inspection yearly.
service_km = 63520
service = {"@odata.type": "#Default.Service", "Id": str(uuid.uuid4()), "Timestamp": moment(100, 10),
           "MileageQuantity": service_km, "MileageDistanceUnit@odata.bind": "DistanceUnits('km')",
           "Garage": "Garage Müller", "Title": "Yearly service", "MaintenanceType@odata.bind": "MaintenanceTypes('Preventive, predetermined')", "WorkState": "Done",
           "Currency": "EUR", "Driver@odata.bind": "Users('%s')" % email, "EnteredBy@odata.bind": "Users('%s')" % email,
           "Vehicle@odata.bind": "Assets(%s)" % golf}
items = [("Oil change", 89), ("Oil filter", 18.5), ("Air filter", 32), ("Wiper blades", 27)]
batch = {"requests": [dict(id="0", atomicityGroup="service", method="POST", url="Records", body=service)] + [
    dict(id=str(i + 1), atomicityGroup="service", method="POST", url="ServiceItems",
         body={"Id": str(uuid.uuid4()), "Task": task, "CostAmount": cost, "CostCurrency": "EUR",
               "Service@odata.bind": "Records(%s)" % service["Id"]}) for i, (task, cost) in enumerate(items)]}
answer = request("POST", "$batch", batch)
if any(r["status"] >= 300 for r in answer["responses"]):
    sys.exit("the service: %s" % answer)

for task, every_km, months, last_days, last_km in (("Oil change", 15000, 12, 100, service_km),
                                                  ("Brake fluid", None, 24, 670, 41200),
                                                  ("Inspection", None, 12, 340, 54300)):
    fields = {"Task": task, "Duration": months}
    if every_km:
        fields.update({"IntervalQuantity": every_km, "IntervalDistanceUnit@odata.bind": "DistanceUnits('km')"})
    schedule = record(golf, "Schedule", **fields)
    request("POST", "Records(%s)/Default.Start" % schedule,
            {"LastDoneAt": moment(last_days, 10), "LastDoneMileage": last_km, "LastDoneMileageUnit": "km"})

record(golf, "Reminder", Task="Winter tyres on", DueDate=day(-19), SetAt=moment(30))

for days_ago, kind, amount in ((96, "Parking", 4.5), (81, "Car wash", 14.9), (63, "Parking", 6), (44, "Car wash", 14.9),
                               (37, "Parking", 3.5), (15, "Parking", 7.5), (6, "Car wash", 16.9)):
    event(golf, "Expense", days_ago, None, hour=8, TotalAmount=amount, TotalCurrency="EUR",
          **{"ExpenseKind@odata.bind": "CostKinds('%s')" % kind})

record(golf, "Document", DocumentKind="Insurance", DocumentNumber="KH-2210-4471", Issuer="Allianz", Date=day(75),
       ExpiresOnDate=day(75 - 365), TotalAmount=486, TotalCurrency="EUR")

# A trip: from its start (the event's moment and mileage) to its end.
event(golf, "Trip", 52, 64480, hour=8, Moment=moment(52, 12), DistanceQuantity=64792,
      **{"DistanceDistanceUnit@odata.bind": "DistanceUnits('km')"}, Place="Berlin", WentToPlace="Leipzig",
      Purpose="Visiting family")

# The Octavia's fill-ups: diesel, fortnightly.
km = 88210
for i, days_ago in enumerate(range(110, 0, -15)):
    litres = 48 + (i * 5) % 6
    km += 780 + (i * 41) % 90
    event(octavia, "FillUp", days_ago, km, hour=6, Fuel="Diesel", Station=stations[(i + 1) % len(stations)],
          FilledTheTank=True, VolumeQuantity=litres, **{"VolumeVolumeUnit@odata.bind": "VolumeUnits('L')"},
          TotalAmount=round(litres * 1.69, 2), TotalCurrency="EUR")

# A work order for the Golf's brakes, a draft: its process waits for it to
# be planned (Go > Tasks, Plan the work).
record(golf, "Service", Title="Brake pads squeal", WorkState="Draft", Currency="EUR",
       **{"MaintenanceType@odata.bind": "MaintenanceTypes('Corrective, deferred')"})

# The generator: bought for a price from a shop, of the class Generator,
# metered in hours from 0, critical (the house has no other power).
generator = request("POST", "Users('%s')/Default.MakeAsset" % email,
                    {"Name": "Garage generator", "Make": "Honda", "Model": "EU22i", "Kind": "Generator", "Fuel": "Petrol",
                     "Serial": "EAJJ-1234567", "Day": moment(400), "Price": 1099, "Currency": "EUR",
                     "Seller": "Power Shop", "Meter": "h", "Reading": 0})["Id"].lower()
request("PATCH", "Assets(%s)" % generator, {"Criticality": "High"})


def hours(n):
    return {"MileageQuantity": n, "MileageDistanceUnit@odata.bind": "DistanceUnits('h')"}


# Its yearly oil change, done as planned, at 48 h.
oil = event(generator, "Service", 120, None, hour=10, Title="Oil change", WorkState="Done", Currency="EUR",
            **dict(hours(48), **{"MaintenanceType@odata.bind": "MaintenanceTypes('Preventive, predetermined')"}))
request("POST", "ServiceItems", {"Id": str(uuid.uuid4()), "Task": "Oil change", "CostAmount": 14.5, "CostCurrency": "EUR",
                                 "Service@odata.bind": "Records(%s)" % oil})
# It failed to start at 61 h, and was down until the spark plug was
# replaced two days later, in 45 minutes.
failure = event(generator, "Failure", 9, None, hour=18, FailureMode="Fails to start on demand",
                FailureMechanism="Contamination", FailureCause="Operation", DetectionMethod="On demand",
                FailureImpact="Critical", **hours(61))
event(generator, "Downtime", 9, None, hour=18, EndedAt=moment(7, 11), **{"Failure@odata.bind": "Records(%s)" % failure})
repair = event(generator, "Service", 7, None, hour=10, Title="Won't start", WorkState="Done", Currency="EUR",
               **dict(hours(61), **{"MaintenanceType@odata.bind": "MaintenanceTypes('Corrective, immediate')",
                                    "Failures@odata.bind": ["Records(%s)" % failure]}))
request("POST", "ServiceItems", {"Id": str(uuid.uuid4()), "Task": "Spark plug replacement", "CostAmount": 6.9,
                                 "CostCurrency": "EUR", "Service@odata.bind": "Records(%s)" % repair})
request("POST", "Labours", {"Id": str(uuid.uuid4()), "WorkTime": 0.75, "Worker@odata.bind": "Users('%s')" % email,
                            "Service@odata.bind": "Records(%s)" % repair})

# Work planned for the coming days, each assigned to the user (the
# calendars show them on their days), and the schedules the maintenance
# pages list.
def planned(asset, title, in_days, kind="Preventive, predetermined"):
    record(asset, "Service", Title=title, WorkState="Planned", Currency="EUR", PlannedDate=day(-in_days),
           **{"MaintenanceType@odata.bind": "MaintenanceTypes('%s')" % kind, "Assignee@odata.bind": "Users('%s')" % email})


planned(golf, "Wiper blades", 3, "Corrective, deferred")
planned(octavia, "Inspection", 9)
planned(generator, "Oil and filter", 5)
for asset, task, months, every, unit, last_days, last in ((octavia, "Oil change", 12, 15000, "km", 80, 88900),
                                                          (generator, "Oil change", 12, 50, "h", 120, 48)):
    schedule = record(asset, "Schedule", Task=task, Duration=months, IntervalQuantity=every,
                      **{"IntervalDistanceUnit@odata.bind": "DistanceUnits('%s')" % unit})
    request("POST", "Records(%s)/Default.Start" % schedule,
            {"LastDoneAt": moment(last_days, 10), "LastDoneMileage": last, "LastDoneMileageUnit": unit})

# The stock: the spare parts of the catalog the assets are in (My assets,
# its Main warehouse), in categories, on shelves, from a supplier; what was
# on the shelves to begin with; an order of parts, partly received; a sale
# to a neighbour, shipped; a count of the cabinet, one plug short; and the
# reorder rules, whose run drafts an order of what fell short.
def one(path):
    return request("GET", path)["value"][0]["Id"].lower()


def made(path, body):
    body = dict(body, Id=str(uuid.uuid4()))
    request("POST", path, body)
    return body["Id"]


def action(path, name, body):
    return request("POST", "%s/Default.%s" % (path, name), body)


catalog = one("Catalogs")
in_catalog = {"Catalog@odata.bind": "Catalogs(%s)" % catalog}
warehouse = one("Warehouses")
shelves = {name: made("Locations", {"LocationName": name, "Warehouse@odata.bind": "Warehouses(%s)" % warehouse})
           for name in ("Shelf A", "Shelf B", "Cabinet")}
categories = {name: made("Categories", dict(in_catalog, CategoryName=name))
              for name in ("Filters", "Fluids", "Wear parts", "Ignition")}
weber = made("Contacts", dict(in_catalog, ContactName="Autoteile Weber", IsACompany=True,
                              EmailAddress="orders@weber.example", PhoneNumber="+49 30 5550 1234"))
supplier = made("Suppliers", dict(in_catalog, **{"Contact@odata.bind": "Contacts(%s)" % weber}))
parts = {}
numbered = len(request("GET", "StockItems")["value"])
# name, maker, its number, category, unit cost, price, where, on hand at first, reorder below and up to
for name, maker, mpn, category, cost, price, shelf, on_hand, point, level in (
        ("Engine oil 5W-30, 5 L", "Castrol", "EDGE 5W-30 LL", "Fluids", 32, 45, "Shelf A", 3, 2, 6),
        ("Oil filter, Golf VII", "Mann", "W 712/95", "Filters", 7.5, 12, "Shelf A", 1, 1, 3),
        ("Oil filter, Octavia", "Mann", "HU 7020 z", "Filters", 9, 14, "Shelf A", 1, 2, 4),
        ("Air filter, Golf VII", "Mann", "C 27 009", "Filters", 14, 22, "Shelf A", 2, 1, 2),
        ("Wiper blades, 600/450 mm", "Bosch", "A 863 S", "Wear parts", 19, 29, "Shelf B", 0, 1, 2),
        ("Brake pads, front, Golf VII", "ATE", "13.0460-2799.2", "Wear parts", 38, 55, "Shelf B", 1, 1, 2),
        ("Spark plug", "NGK", "BKR6E", "Ignition", 3.2, 5, "Cabinet", 12, 4, 12),
        ("Generator oil 10W-30, 0.6 L", "Honda", "08221-888-061", "Fluids", 6.5, 9, "Cabinet", 3, 2, 4),
        ("AdBlue, 10 L", "BASF", "AdBlue 10", "Fluids", 12, 18, "Shelf B", 2, 1, 3)):
    numbered += 1
    item = made("StockItems", dict(in_catalog, ItemName=name, Sku="SKU-%05d" % numbered, Manufacturer=maker, Mpn=mpn,
                                   Created=moment(60),
                                   UnitCostAmount=cost, UnitCostCurrency="EUR", PriceAmount=price, PriceCurrency="EUR",
                                   **{"Category@odata.bind": "Categories(%s)" % categories[category]}))
    bought = made("SupplierItems", {"SupplierCostAmount": cost, "SupplierCostCurrency": "EUR", "LeadDays": 3,
                                    "StockItem@odata.bind": "StockItems(%s)" % item,
                                    "Supplier@odata.bind": "Suppliers(%s)" % supplier})
    request("PATCH", "StockItems(%s)" % item, {"PreferredSupplierItem@odata.bind": "SupplierItems(%s)" % bought})
    made("ReorderRules", {"ReorderPoint": point, "ReorderLevel": level, "StockItem@odata.bind": "StockItems(%s)" % item,
                          "Warehouse@odata.bind": "Warehouses(%s)" % warehouse})
    if on_hand:
        action("StockItems(%s)" % item, "Adjust", {"Quantity": on_hand, "At": {"@odata.id": "Locations(%s)" % shelves[shelf]},
                                                     "Reason": "Opening"})
    parts[name] = item

# Ordered ten days ago, confirmed; the oil and the filters came five days
# ago, the wiper blades are still to come.
order = made("PurchaseOrders", dict(in_catalog, RunningNumber=2, Ordered=moment(10), OrderState="Confirmed",
                                    SupplierReference="AW-88213", **{"Supplier@odata.bind": "Suppliers(%s)" % supplier}))
lines = {name: made("PurchaseLines", {"Quantity": quantity, "LineUnitCostAmount": cost, "LineUnitCostCurrency": "EUR",
                                      "PurchaseOrder@odata.bind": "PurchaseOrders(%s)" % order,
                                      "StockItem@odata.bind": "StockItems(%s)" % parts[name]})
         for name, quantity, cost in (("Engine oil 5W-30, 5 L", 2, 32), ("Oil filter, Golf VII", 2, 7.5),
                                      ("Wiper blades, 600/450 mm", 2, 19))}
action("PurchaseOrders(%s)" % order, "Receive",
       {"Lines": {lines["Engine oil 5W-30, 5 L"]: 2, lines["Oil filter, Golf VII"]: 2},
        "At": {"@odata.id": "Locations(%s)" % shelves["Shelf A"]}, "Day": moment(5)})

# Four spark plugs sold to a neighbour, shipped from the cabinet.
jamie = made("Contacts", dict(in_catalog, ContactName="Jamie Lee", PhoneNumber="+49 30 5550 9876"))
customer = made("Customers", dict(in_catalog, **{"Contact@odata.bind": "Contacts(%s)" % jamie}))
sale = made("SaleOrders", dict(in_catalog, RunningNumber=1, SaleOrdered=moment(4), OrderState="Confirmed",
                               **{"Customer@odata.bind": "Customers(%s)" % customer}))
plugs = made("SaleLines", {"Quantity": 4, "LinePriceAmount": 5, "LinePriceCurrency": "EUR",
                           "SaleOrder@odata.bind": "SaleOrders(%s)" % sale,
                           "StockItem@odata.bind": "StockItems(%s)" % parts["Spark plug"]})
action("SaleOrders(%s)" % sale, "Ship", {"Lines": {plugs: 4}, "From": {"@odata.id": "Locations(%s)" % shelves["Cabinet"]},
                                         "Day": moment(3)})

# The cabinet counted yesterday: 7 spark plugs found of the 8 there should
# be; the generator oil as it should.
action("Warehouses(%s)" % warehouse, "Count",
       {"Location": {"@odata.id": "Locations(%s)" % shelves["Cabinet"]}, "Day": moment(1),
        "Found": [{"Item": parts["Spark plug"], "Location": shelves["Cabinet"], "Quantity": 7},
                  {"Item": parts["Generator oil 10W-30, 0.6 L"], "Location": shelves["Cabinet"], "Quantity": 3}]})

# What fell below its reorder point (the Octavia's oil filter) drafted
# onto an order: its process waits for it to be confirmed.
action("Warehouses(%s)" % warehouse, "Reorder", {"Day": moment(0)})

# The places: the house, a site, and its garage within it, where the
# generator stands; a crew of the user and Sam covering the house, Sam a
# member from last month; the garage swept by the crew next week (work at
# the place, on no one asset); and a job, the spring check of the Golf and
# the Octavia, planned for the crew for next Saturday.
kept = {"Keeper@odata.bind": "Users('%s')" % email}
house = made("FunctionalLocations", dict(kept, PlaceName="Morgan house", PlaceKind="Site"))
garage = made("FunctionalLocations", dict(kept, PlaceName="Garage", PlaceKind="Area",
                                          **{"Container@odata.bind": "FunctionalLocations(%s)" % house}))
for asset, place in ((generator, garage), (golf, house)):
    record(asset, "Installation", Timestamp=moment(60), **{"InstalledAt@odata.bind": "FunctionalLocations(%s)" % place,
                                                          "Driver@odata.bind": "Users('%s')" % email})
crew = made("Crews", dict(kept, CrewName="Weekend crew"))
for member, since in ((email, 90), ("sam@example.org", 30)):
    made("CrewMemberships", {"FromDate": day(since), "Member@odata.bind": "Users('%s')" % member, "Crew@odata.bind": "Crews(%s)" % crew})
made("CrewCoverages", {"Crew@odata.bind": "Crews(%s)" % crew, "FunctionalLocation@odata.bind": "FunctionalLocations(%s)" % house})
request("POST", "Records", {"@odata.type": "#Default.Service", "Id": str(uuid.uuid4()), "Title": "Sweep the garage", "WorkState": "Planned",
                            "Currency": "EUR", "PlannedDate": day(-6),
                            "MaintenanceType@odata.bind": "MaintenanceTypes('Preventive, predetermined')",
                            "Crew@odata.bind": "Crews(%s)" % crew, "Assignee@odata.bind": "Users('sam@example.org')",
                            "EnteredBy@odata.bind": "Users('%s')" % email, "WorkPlace@odata.bind": "FunctionalLocations(%s)" % garage})
job = made("Jobs", {"Title": "Spring check", "PlannedDate": day(-8), "MaintenanceType@odata.bind": "MaintenanceTypes('Preventive, predetermined')",
                    "Crew@odata.bind": "Crews(%s)" % crew, "EnteredBy@odata.bind": "Users('%s')" % email})
for asset in (golf, octavia):
    record(asset, "Service", Title="Spring check", WorkState="Planned", Currency="EUR", PlannedDate=day(-8),
           **{"MaintenanceType@odata.bind": "MaintenanceTypes('Preventive, predetermined')", "Job@odata.bind": "Jobs(%s)" % job,
              "Crew@odata.bind": "Crews(%s)" % crew})

print("a sample logbook: Family Golf, Work Octavia and Garage generator, their spare parts, the house and its crew, for %s" % email)
