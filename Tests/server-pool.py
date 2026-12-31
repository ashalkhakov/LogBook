#!/usr/bin/env python3
"""Servers made to order, for suites that cannot start one themselves (the
iOS app's, in a simulator, which shares this Mac's network): each test asks
for a server of its own, on a temporary store, seeded (Tests/seed.py), and
lets it go after.

    Tests/server-pool.py build/logbook-server <port file>

It listens on loopback, on a free port it writes to <port file>; then

    POST   /servers           a server started: {"root": "http://127.0.0.1:<port>/odata/",
                              "printer": the address of a queue it may print on}
    DELETE /servers/<port>    that server stopped
    POST   /pictures/<name>   the simulator's screen taken (LB_SIMULATOR, its
                              udid) into LB_PICTURES/ios-<name>.png
                              (Tests/ios-pictures.sh)

Every server it started is stopped as it is (SIGTERM, SIGINT).
"""
import http.server
import json
import os
import signal
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request

from print_queue import serve

server_path, port_file = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
servers = {}
# Where they may print (Server/LBPrintQueue.h): nothing is printed.
printer = "ipp://127.0.0.1:%d/printers/Labels" % serve()


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


def start():
    port = free_port()
    log = tempfile.NamedTemporaryFile(prefix="lb-pool-", suffix=".log", delete=False)
    process = subprocess.Popen([server_path, "-StoreURL", "Temporary", "-Port", str(port), "-Localhost", "YES", "-AccessLog", "NO"],
                               stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ, LB_PRINTERS=printer))
    root = "http://127.0.0.1:%d/odata/" % port
    # Up to a minute: a CI runner can be slow to start it.
    for _ in range(600):
        if process.poll() is not None:
            break
        try:
            urllib.request.urlopen(root, timeout=2).read()
            break
        except Exception:
            time.sleep(0.1)
    else:
        process.kill()
        raise RuntimeError("the server did not answer in 60 s")
    if process.poll() is not None:
        raise RuntimeError("the server quit: " + open(log.name).read())
    subprocess.run([sys.executable, os.path.join(here, "seed.py"), root], check=True, stdout=subprocess.DEVNULL)
    servers[port] = (process, log.name)
    return root


def stop(port):
    process, log = servers.pop(port, (None, None))
    if process:
        process.terminate()
        try:
            process.wait(10)
        except subprocess.TimeoutExpired:
            process.kill()
        os.unlink(log)


class Handler(http.server.BaseHTTPRequestHandler):
    def answer(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        parts = self.path.strip("/").split("/")
        if len(parts) == 2 and parts[0] == "pictures" and parts[1].replace("-", "").isalnum():
            folder, device = os.environ.get("LB_PICTURES"), os.environ.get("LB_SIMULATOR")
            if not folder or not device:
                return self.answer(404, {"error": "no pictures asked for (LB_PICTURES, LB_SIMULATOR)"})
            taken = subprocess.run(["xcrun", "simctl", "io", device, "screenshot",
                                    os.path.join(folder, "ios-%s.png" % parts[1])], capture_output=True)
            return self.answer(200 if taken.returncode == 0 else 500, {"taken": taken.returncode == 0})
        if self.path != "/servers":
            return self.answer(404, {"error": "no such path"})
        try:
            self.answer(201, {"root": start(), "printer": printer})
        except Exception as e:
            self.answer(500, {"error": str(e)})

    def do_DELETE(self):
        parts = self.path.strip("/").split("/")
        if len(parts) != 2 or parts[0] != "servers" or not parts[1].isdigit():
            return self.answer(404, {"error": "no such path"})
        stop(int(parts[1]))
        self.answer(200, {})

    def log_message(self, *args):
        pass


def stop_all(*_):
    for port in list(servers):
        stop(port)
    sys.exit(0)


signal.signal(signal.SIGTERM, stop_all)
signal.signal(signal.SIGINT, stop_all)
pool = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(port_file + ".tmp", "w") as f:
    f.write(str(pool.server_address[1]))
os.replace(port_file + ".tmp", port_file)
try:
    pool.serve_forever()
finally:
    stop_all()
