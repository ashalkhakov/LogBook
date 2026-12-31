#!/usr/bin/env python3
"""A print server that prints nothing, in place of CUPS: what is posted to
it by IPP is kept (Queue.jobs). Tests/print-check.py's; and the app suites'
(Tests/app-check.sh, Tests/server-pool.py), whose servers print on it.

    Tests/print_queue.py <file> [<host> <port>]
                                    its queue's address written to the file,
                                    then serving till it is stopped, each
                                    document kept beside it (<file>-1.pdf);
                                    on loopback, or as the host in a network
                                    (.github/release/docker-test.sh)
"""
import http.server
import os
import struct
import sys
import threading
import time


class Queue(http.server.BaseHTTPRequestHandler):
    """A print server: keeps what it is sent; /printers/Broken refuses it,
    /printers/Moved sends the client to /printers/Labels."""
    jobs = []

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if self.path == "/printers/Moved":
            self.send_response(307)
            self.send_header("Location", "/printers/Labels")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        Queue.jobs.append((self.path, self.headers.get("Content-Type"), body))
        broken = self.path == "/printers/Broken"
        said = b"Out of labels"
        answer = struct.pack(">HHI", 0x0101, 0x0506 if broken else 0, 1) + b"\x01"
        for tag, name, value in ((0x47, b"attributes-charset", b"utf-8"), (0x48, b"attributes-natural-language", b"en")) + (
                ((0x41, b"status-message", said),) if broken else ()):
            answer += struct.pack(">BH", tag, len(name)) + name + struct.pack(">H", len(value)) + value
        answer += b"\x03"
        self.send_response(200)
        self.send_header("Content-Type", "application/ipp")
        self.send_header("Content-Length", str(len(answer)))
        self.end_headers()
        self.wfile.write(answer)

    def log_message(self, *args):
        pass


def attributes(body):
    """An IPP request's attributes, and the document after them."""
    at, found = 8, {}
    while body[at] != 3:
        if body[at] < 0x10:
            at += 1
            continue
        n = struct.unpack(">H", body[at + 1:at + 3])[0]
        name = body[at + 3:at + 3 + n].decode()
        at += 3 + n
        v = struct.unpack(">H", body[at:at + 2])[0]
        found[name] = body[at + 2:at + 2 + v].decode()
        at += 2 + v
    return found, body[at + 1:]


def serve(address="127.0.0.1", port=0):
    """One started, on a free port of loopback unless told: its port."""
    server = http.server.ThreadingHTTPServer((address, port), Queue)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server.server_address[1]


if __name__ == "__main__":
    host = sys.argv[2] if len(sys.argv) > 2 else "127.0.0.1"
    port = serve("0.0.0.0", int(sys.argv[3])) if len(sys.argv) > 3 else serve()
    with open(sys.argv[1] + ".tmp", "w") as f:
        f.write("ipp://%s:%d/printers/Labels" % (host, port))
    os.replace(sys.argv[1] + ".tmp", sys.argv[1])
    kept = 0
    while True:
        time.sleep(0.2)
        while kept < len(Queue.jobs):
            document = attributes(Queue.jobs[kept][2])[1]
            kept += 1
            with open("%s-%d.pdf" % (sys.argv[1], kept), "wb") as f:
                f.write(document)
