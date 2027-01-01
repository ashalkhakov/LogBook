#!/usr/bin/env python3
"""Labels printed by the server (Server/LBPrintActions.h).

    Tests/print-check.py build/logbook-server [labels.pdf]

On a server of its own, signed in by a proxy's header, a temporary store;
a print server of its own here stands in for CUPS: what is posted to it by
IPP is read back. Nothing is printed. labels.pdf, when given, is where the
labels sent are kept, to be looked at. Anna owns a catalog, Bob keeps its
warehouse, Carl is no one of it.

- a printer's address is one the server's settings allow (LB_PRINTERS):
  another machine, another port, another queue of a server of which one is
  named, or an address of no queue is refused, and nothing is sent there;
- Anna sets a printer up, and tries it; Bob does neither, and prints;
  Carl does not;
- a location's and a unit's label are printed: one job, a PDF of two pages
  of the printer's label's size, its media named so, unscaled; each has a
  code of its own from then on, and is to be stuck on;
- printed again, a label is the same one, to be stuck on again; Bob says
  it is stuck on, Carl does not;
- where the print server refuses the job, or sends us elsewhere, or is not
  there, the action is refused, in words that say so, and nothing is saved;
- no code is on both a location and a unit; a location removed takes its
  label with it;
- a server with no printers in its settings prints nothing, and says so;
- a place is labelled as a shelf is; only who works there prints its label,
  only who is responsible gives a code or moves one, for both things; each
  code given is kept, with who gave it, and no one changes that.
"""
import concurrent.futures
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import uuid
import zlib

from print_queue import Queue, attributes, serve

SERVER = sys.argv[1] if len(sys.argv) > 1 else "build/logbook-server"
KEPT = sys.argv[2] if len(sys.argv) > 2 else None
ANNA, BOB, CARL, DAVE, ERIN = "anna@example.org", "bob@example.org", "carl@example.org", "dave@example.org", "erin@example.org"
failures = []


def check(what, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + what + ("" if ok else ": " + str(detail)))
    if not ok:
        failures.append(what)


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def page_boxes(pdf):
    """Each page's size, in points; the pages of a PDF whose objects may be
    in compressed streams."""
    text = pdf
    for stream in re.finditer(rb"stream\r?\n(.*?)endstream", pdf, re.S):
        try:
            text += zlib.decompress(stream.group(1))
        except zlib.error:
            pass
    pages = len(re.findall(rb"/Type\s*/Page[^s]", text))
    boxes = [tuple(float(x) for x in m.split()) for m in re.findall(rb"/MediaBox\s*\[([^\]]*)\]", text)]
    return pages, [(round(b[2] - b[0], 1), round(b[3] - b[1], 1)) for b in boxes]


def request(method, url, body=None, user=ANNA):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method,
                               headers={"Content-Type": "application/json", "Accept": "application/json", "X-User": user})
    try:
        with urllib.request.urlopen(r, timeout=60) as response:
            text = response.read().decode()
            return response.status, json.loads(text) if text else None
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            return e.code, json.loads(text) if text else None
        except ValueError:
            return e.code, text


def said(answer):
    return answer["error"]["message"] if isinstance(answer, dict) and "error" in answer else str(answer)


class Server:
    def __init__(self, printers):
        port = free_port()
        self.root = "http://127.0.0.1:%d/odata/" % port
        self.log = tempfile.TemporaryFile(mode="w+")
        env = dict(os.environ)
        env.pop("DISPLAY", None)  # as in its image: no display
        if printers:
            env["LB_PRINTERS"] = printers
        if os.environ.get("LB_FRAMEWORK_PATH"):
            env["DYLD_FRAMEWORK_PATH"] = os.environ["LB_FRAMEWORK_PATH"]
        self.process = subprocess.Popen([SERVER, "-StoreURL", "Temporary", "-Port", str(port), "-Localhost", "YES", "-TrustedUserHeader", "X-User"],
                                        stdout=self.log, stderr=subprocess.STDOUT, text=True, env=env)

    def __enter__(self):
        for _ in range(600):
            try:
                urllib.request.urlopen(urllib.request.Request(self.root, headers={"X-User": ANNA}), timeout=1).read()
                return self
            except Exception:
                if self.process.poll() is not None:
                    self.log.seek(0)
                    sys.exit("the server stopped: " + self.log.read())
                time.sleep(0.1)
        sys.exit("the server did not start")

    def __exit__(self, *_):
        self.process.terminate()
        self.process.wait()
        if failures:
            self.log.seek(0)
            print("the server's log:\n" + self.log.read())

    def made(self, entity_set, body, user=ANNA):
        body = dict(body, Id=str(uuid.uuid4()))
        status, answer = request("POST", self.root + entity_set, body, user)
        if status >= 300:
            sys.exit("%s not made: %s %s" % (entity_set, status, answer))
        return body["Id"]

    def printer(self, address, name=None, user=ANNA, size=(58, 40)):
        return request("POST", self.root + "Printers",
                       {"Id": str(uuid.uuid4()), "PrinterName": name or "Printer " + uuid.uuid4().hex[:6],
                        "PrinterAddress": address, "LabelWidth": size[0], "LabelHeight": size[1], "DotsPerInch": 203}, user)

    def act(self, printer, action, body=None, user=ANNA):
        return request("POST", self.root + "Printers(%s)/Default.%s" % (printer, action), body or {}, user)

    def catalog(self):
        """A catalog of Anna's: a warehouse Bob keeps, a shelf, a unit."""
        catalog = self.made("Catalogs", {"CatalogName": "Garage", "Currency": "EUR"})
        warehouse = self.made("Warehouses", {"Catalog@odata.bind": "Catalogs(%s)" % catalog, "WarehouseName": "Main"})
        request("POST", self.root + "Users", {"Email": BOB})
        self.made("WarehouseStaffs", {"Warehouse@odata.bind": "Warehouses(%s)" % warehouse, "User@odata.bind": "Users('%s')" % BOB,
                                     "StaffRole": "Keeper"})
        shelf = self.made("Locations", {"Warehouse@odata.bind": "Warehouses(%s)" % warehouse, "LocationName": "Shelf A"})
        item = self.made("StockItems", {"Catalog@odata.bind": "Catalogs(%s)" % catalog, "ItemName": "Принтер этикеток", "Sku": "GAR-1", "Created": "2026-12-30T10:00:00Z"})
        unit = self.made("StockUnits", {"StockItem@odata.bind": "StockItems(%s)" % item, "SerialNumber": "SN-0001"})
        return catalog, warehouse, shelf, unit


def printing(port):
    host = "127.0.0.1:%d" % port
    gone = "127.0.0.1:%d" % free_port()
    with Server("ipp://%s/printers/Labels, ipp://%s/printers/Broken http://%s/printers/Moved ipp://%s/printers/Gone"
                % (host, host, host, gone)) as s:
        catalog, warehouse, shelf, unit = s.catalog()
        both = {"Locations": [shelf], "Units": [unit]}

        for what, address in (("another machine", "ipp://localhost:%d/printers/Labels" % port),
                              ("another port", "ipp://127.0.0.1:1/printers/Labels"),
                              ("a queue not named", "ipp://%s/printers/Secret" % host),
                              ("no queue", "ipp://%s/" % host),
                              ("a file", "file:///etc/passwd")):
            status, made = s.printer(address)
            status, answer = s.act(made["Id"], "TestPrint")
            check("%s is refused, and not asked" % what, status == 400 and not Queue.jobs, (status, answer, len(Queue.jobs)))

        status, made = s.printer("ipp://%s/printers/Labels" % host, "Zebra")
        check("Anna sets a printer up", status == 201, made)
        printer = made["Id"]
        status, answer = s.printer("ipp://%s/printers/Labels" % host, user=BOB)
        check("Bob sets one up too: they are everyone's", status == 201, (status, answer))
        status, answer = request("PATCH", s.root + "Printers(%s)" % printer, {"LabelWidth": 50}, BOB)
        check("but he changes not Anna's", status == 403, (status, answer))
        check("he sees hers", printer in [p["Id"] for p in request("GET", s.root + "Printers", user=BOB)[1]["value"]])
        status, answer = request("PATCH", s.root + "Printers(%s)" % printer, {"LabelWidth": 5000}, ANNA)
        check("a label five metres wide is refused", status == 400, (status, answer))
        status, answer = s.act(printer, "TestPrint")
        check("Anna tries it", status in (200, 204) and len(Queue.jobs) == 1, (status, answer))
        status, answer = s.act(printer, "TestPrint", user=BOB)
        check("Bob does not", status == 403 and len(Queue.jobs) == 1, (status, answer))
        status, answer = s.act(printer, "PrintLabels", both, CARL)
        check("Carl prints nothing", status in (403, 404) and len(Queue.jobs) == 1, (status, answer))

        del Queue.jobs[:]
        status, answer = s.act(printer, "PrintLabels", both, BOB)
        labels = answer.get("value", []) if status == 200 else []
        check("Bob prints two labels, in one job", len(labels) == 2 and len(Queue.jobs) == 1, (status, answer))
        if Queue.jobs:
            path, kind, body = Queue.jobs[0]
            said_of_it, pdf = attributes(body)
            check("the job is sent to the queue, by IPP", path == "/printers/Labels" and kind == "application/ipp" and body[2:4] == b"\0\2"
                  and said_of_it.get("printer-uri") == "ipp://%s/printers/Labels" % host, (path, kind, said_of_it))
            check("a PDF, unscaled, on the label's size", pdf[:4] == b"%PDF" and said_of_it.get("print-scaling") == "none"
                  and said_of_it.get("media") == "custom_58x40mm_58x40mm", said_of_it)
            pages, boxes = page_boxes(pdf)
            check("two pages, 58 by 40 mm", pages == 2 and boxes and all(abs(b[0] - 164.4) < 0.6 and abs(b[1] - 113.4) < 0.6 for b in boxes), (pages, boxes))
            if KEPT:
                open(KEPT, "wb").write(pdf)
        code = request("GET", s.root + "Locations(%s)" % shelf)[1].get("AssetTag") or ""
        tag = request("GET", s.root + "StockUnits(%s)" % unit)[1].get("AssetTag") or ""
        check("the shelf has a code now", code == "LC-00001", code)
        check("and the unit", tag == "LB-00001", tag)
        check("both are to be stuck on", all(l["PrintedAt"] and l["StuckOnAt"] is None for l in labels), labels)

        label = request("GET", s.root + "Locations(%s)/Label" % shelf)[1]
        stuck = {"StuckOnAt": "2026-12-30T12:00:00Z"}
        status, answer = request("PATCH", s.root + "Labels(%s)" % label["Id"], stuck, CARL)
        check("Carl sticks none on", status >= 400 and not request("GET", s.root + "Labels(%s)" % label["Id"])[1]["StuckOnAt"], (status, answer))
        status, answer = request("PATCH", s.root + "Labels(%s)" % label["Id"], stuck, BOB)
        check("Bob sticks the shelf's on", status in (200, 204), (status, answer))
        status, answer = s.act(printer, "PrintLabels", {"Locations": [shelf]}, BOB)
        again = answer["value"] if status == 200 else []
        check("printed again, it is the same label, to be stuck on again, its code kept",
              [l["Id"] for l in again] == [label["Id"]] and again[0]["StuckOnAt"] is None
              and request("GET", s.root + "Locations(%s)" % shelf)[1]["AssetTag"] == code, (status, answer))

        labelled = lambda one: request("GET", s.root + "Locations(%s)?$expand=Label" % one)[1]["Label"]
        bench = s.made("Locations", {"Warehouse@odata.bind": "Warehouses(%s)" % warehouse, "LocationName": "Bench"})
        for queue, words in (("Broken", "Out of labels"), ("Moved", "307"), ("Gone", "does not answer")):
            address = "ipp://%s/printers/%s" % (gone if queue == "Gone" else host, queue)
            made = s.printer(address)[1]
            before = len(Queue.jobs)
            status, answer = s.act(made["Id"], "PrintLabels", {"Locations": [bench]})
            row = request("GET", s.root + "Locations(%s)" % bench)[1]
            check("a job %s: refused, no label kept; its code is, for the next try" % {"Broken": "refused", "Moved": "sent elsewhere", "Gone": "no one takes"}[queue],
                  status == 400 and words in said(answer) and row["AssetTag"] == "LC-00002" and not labelled(bench) and len(Queue.jobs) - before == (queue == "Broken"),
                  (status, answer, row["AssetTag"]))
        status, answer = s.act(printer, "PrintLabels", {})
        check("nothing to print is refused", status == 400, (status, answer))
        status, answer = s.act(printer, "PrintLabels", {"Locations": [str(uuid.uuid4())]})
        check("a location of none is refused", status == 400, (status, answer))

        status, answer = request("PATCH", s.root + "Locations(%s)" % bench, {"AssetTag": tag})
        check("a unit's code is no location's too", status == 400 and "already" in said(answer), (status, answer))
        status, answer = request("DELETE", s.root + "Locations(%s)" % shelf)
        left = [l["Id"] for l in request("GET", s.root + "Labels")[1]["value"]]
        check("the shelf removed, its label is too", status == 204 and label["Id"] not in left and len(left) == 1, (status, answer, left))


def codes(port):
    """Codes and labels of shelves, units (assets) and places alike: who
    prints, who gives and takes a code, and what is kept of it. Dave
    manages the warehouse; Erin keeps another, and is of the crew of the
    garage, a place Anna keeps; Carl is no one."""
    with Server("ipp://127.0.0.1:%d/printers/Labels" % port) as s:
        catalog, warehouse, shelf, unit = s.catalog()
        get = lambda path, user=ANNA: request("GET", s.root + path, user=user)[1]
        code_of = lambda kind, one: get("%s(%s)" % (kind, one))["AssetTag"]

        def take(kind, one, code, user, source=None):
            return request("POST", s.root + "%s(%s)/Default.TakeCode" % (kind, one), dict({"Code": code}, **({"From": source} if source else {})), user)

        for user in (CARL, DAVE, ERIN):
            request("POST", s.root + "Users", {"Email": user})
        other = s.made("Warehouses", {"Catalog@odata.bind": "Catalogs(%s)" % catalog, "WarehouseName": "Annex"})
        for who, where, role in ((DAVE, warehouse, "Manager"), (ERIN, other, "Keeper")):
            s.made("WarehouseStaffs", {"Warehouse@odata.bind": "Warehouses(%s)" % where, "User@odata.bind": "Users('%s')" % who, "StaffRole": role})
        house = s.made("FunctionalLocations", dict(PlaceName="House", PlaceKind="Site"))
        garage = s.made("FunctionalLocations", dict(PlaceName="Garage", PlaceKind="Area",
                                                    **{"Container@odata.bind": "FunctionalLocations(%s)" % house}))
        crew = s.made("Crews", {"CrewName": "Crew"})
        s.made("CrewMemberships", {"FromDate": "2026-01-01", "Member@odata.bind": "Users('%s')" % ERIN, "Crew@odata.bind": "Crews(%s)" % crew})
        s.made("CrewCoverages", {"Crew@odata.bind": "Crews(%s)" % crew, "FunctionalLocation@odata.bind": "FunctionalLocations(%s)" % garage})
        printer = s.printer("ipp://127.0.0.1:%d/printers/Labels" % port)[1]["Id"]

        status, answer = s.act(printer, "PrintLabels", {"Places": [garage]}, BOB)
        check("Bob, who does not work at the garage, prints it no label", status == 403 and not code_of("FunctionalLocations", garage), (status, answer))
        status, answer = s.act(printer, "PrintLabels", {"Places": [garage]}, ERIN)
        garage_code = code_of("FunctionalLocations", garage)
        check("Erin, of its crew, does, and it has a code", status == 200 and (garage_code or "").startswith("PL-"), (status, answer, garage_code))
        status, answer = s.act(printer, "PrintLabels", {"Locations": [shelf]}, ERIN)
        check("a shelf of a warehouse she does not keep: refused", status == 403 and not code_of("Locations", shelf), (status, answer))
        label = answer = get("FunctionalLocations(%s)/Label" % garage)
        status, answer = request("PATCH", s.root + "Labels(%s)" % label["Id"], {"StuckOnAt": "2026-12-30T12:00:00Z"}, ERIN)
        check("she sticks the garage's on", status in (200, 204), (status, answer))

        status, answer = take("Locations", shelf, "SHELF-1", BOB)
        check("Bob, a keeper, gives the shelf no code", status == 403, (status, answer))
        status, answer = take("Locations", shelf, "SHELF-1", DAVE)
        check("Dave, its manager, does", status == 204 and code_of("Locations", shelf) == "SHELF-1", (status, answer))
        status, answer = take("StockUnits", unit, "SHELF-1", ANNA)
        check("a code in use is not taken unless it is said from what", status == 400 and "Shelf A" in said(answer), (status, answer))
        status, answer = take("Locations", shelf, garage_code, DAVE, garage)
        check("Dave does not take the garage's: he does not keep it", status == 403 and code_of("FunctionalLocations", garage) == garage_code, (status, answer))
        status, answer = take("StockUnits", unit, "SHELF-1", ANNA, shelf)
        check("Anna moves the shelf's to the unit: the shelf has none", status == 204 and code_of("StockUnits", unit) == "SHELF-1" and code_of("Locations", shelf) is None,
              (status, answer, code_of("Locations", shelf)))
        second = s.made("Locations", {"Warehouse@odata.bind": "Warehouses(%s)" % warehouse, "LocationName": "Shelf B", "AssetTag": "SHELF-2"}, DAVE)
        status, answer = take("Locations", shelf, "SHELF-2", DAVE, second)
        check("and one shelf's to another", status == 204 and code_of("Locations", shelf) == "SHELF-2" and code_of("Locations", second) is None, (status, answer))
        status, answer = take("StockUnits", unit, garage_code, ANNA, garage)
        left = get("Labels")["value"]
        check("the garage's to the unit: its old label is no longer its", status == 204 and code_of("StockUnits", unit) == garage_code
              and label["Id"] not in [l["Id"] for l in left], (status, answer, left))
        status, answer = request("PATCH", s.root + "FunctionalLocations(%s)" % garage, {"AssetTag": "SHELF-2"})
        check("a shelf's code typed on a place: refused", status == 400 and "already" in said(answer), (status, answer))

        kept = sorted(get("TagAssignments?$expand=AssignedBy,Location,StockUnit,FunctionalLocation")["value"], key=lambda g: g["AssignedAt"])
        told = [(g["AssetTag"], g["AssignedBy"] and g["AssignedBy"]["Email"],
                 next((g[k]["Id"].lower() for k in ("Location", "StockUnit", "FunctionalLocation") if g[k]), None)) for g in kept]
        check("each code given is kept, with who gave it", told == [
            (garage_code, ERIN, garage), ("SHELF-1", DAVE, shelf), ("SHELF-1", ANNA, unit), ("SHELF-2", DAVE, second), ("SHELF-2", DAVE, shelf),
            (garage_code, ANNA, unit)], told)
        status, answer = request("PATCH", s.root + "TagAssignments(%s)" % kept[0]["Id"], {"AssetTag": "OTHER"})
        gone, _ = request("DELETE", s.root + "TagAssignments(%s)" % kept[0]["Id"])
        check("and no one changes that, its owner neither", status == 403 and gone == 403, (status, gone, answer))
        status, answer = request("POST", s.root + "Labels", {"Id": str(uuid.uuid4()), "PrintedAt": "2026-12-30T12:00:00Z",
                                                             "Location@odata.bind": "Locations(%s)" % second}, DAVE)
        check("a label is made by printing alone", status == 403, (status, answer))
        check("Carl sees none of it", not get("TagAssignments", CARL)["value"] and not get("Labels", CARL)["value"])


def pools(port):
    """Where codes come from: the users' to set, the first who does; the
    server takes each once, however many ask at once."""
    with Server("ipp://127.0.0.1:%d/printers/Labels" % port) as s:
        catalog, warehouse, shelf, unit = s.catalog()
        get = lambda path, user=ANNA: request("GET", s.root + path, user=user)[1]
        pool = {p["CodedKind"]: p for p in get("CodePools")["value"]}
        check("one for each kind", sorted(pool) == ["Location", "Place", "Unit"] and len(get("CodePools", CARL)["value"]) == 3, pool)
        where = s.root + "CodePools(%s)" % pool["Location"]["Id"]
        status, answer = request("PATCH", where, {"CodePrefix": "W", "CodeDigits": 4, "NextNumber": 100})
        check("Anna sets the locations'", status in (200, 204), (status, answer))
        status, answer = request("PATCH", where, {"CodePrefix": "X"}, BOB)
        check("Bob does not, after her", status == 403, (status, answer))
        status, answer = request("PATCH", where, {"CodeDigits": 0})
        check("no digits: refused", status == 400, (status, answer))
        status, _ = request("DELETE", where)
        check("and it is not removed", status == 403, status)
        status, answer = request("POST", s.root + "StockUnits(%s)/Default.MakeCode" % unit, {}, CARL)
        check("Carl gives the unit no code", status in (403, 404) and not get("StockUnits(%s)" % unit)["AssetTag"], (status, answer))
        status, answer = request("POST", s.root + "StockUnits(%s)/Default.MakeCode" % unit, {})
        check("Anna does, with no label printed", status == 204 and get("StockUnits(%s)" % unit)["AssetTag"] == "LB-00001", (status, answer))
        printer = s.printer("ipp://127.0.0.1:%d/printers/Labels" % port)[1]["Id"]
        shelves = [s.made("Locations", {"Warehouse@odata.bind": "Warehouses(%s)" % warehouse, "LocationName": "Shelf %d" % n}) for n in range(24)]
        with concurrent.futures.ThreadPoolExecutor(8) as several:
            answers = list(several.map(lambda n: s.act(printer, "PrintLabels", {"Locations": shelves[n:n + 3]}), range(0, 24, 3)))
        given = sorted(get("Locations(%s)" % one)["AssetTag"] or "" for one in shelves)
        check("eight print at once: each label a code of its own, in a row", all(a[0] == 200 for a in answers) and given == ["W%04d" % n for n in range(100, 124)],
              ([a for a in answers if a[0] != 200], given))
        status, answer = request("DELETE", s.root + "Locations(%s)" % shelves[0])
        request("PATCH", where, {"NextNumber": 100})
        s.act(printer, "PrintLabels", {"Locations": [shelf]})
        check("counted from 100 again: none is given twice, a removed shelf's neither", get("Locations(%s)" % shelf)["AssetTag"] == "W0124", get("Locations(%s)" % shelf))
        tall = s.printer("ipp://127.0.0.1:%d/printers/Labels" % port, size=(76.2, 89.96))[1]["Id"]
        del Queue.jobs[:]
        s.act(tall, "PrintLabels", {"Locations": [shelf]})
        pages, boxes = page_boxes(attributes(Queue.jobs[0][2])[1]) if Queue.jobs else (0, [])
        check("and a tall label is one page too", pages == 1 and set(boxes) == {(216.0, 255.0)}, (pages, boxes))
        if KEPT and Queue.jobs:
            open(KEPT + ".tall.pdf", "wb").write(attributes(Queue.jobs[0][2])[1])


def main():
    port = serve()
    pools(port)
    del Queue.jobs[:]
    printing(port)
    codes(port)
    with Server(None) as s:
        _, _, shelf, _ = s.catalog()
        made = s.printer("ipp://127.0.0.1:%d/printers/Labels" % port)[1]
        before = len(Queue.jobs)
        status, answer = s.act(made["Id"], "PrintLabels", {"Locations": [shelf]})
        check("a server not set up to print says so", status == 400 and "LB_PRINTERS" in said(answer) and len(Queue.jobs) == before, (status, answer))
    if failures:
        sys.exit("%d failed" % len(failures))
    print("labels are printed as they should be")


main()
