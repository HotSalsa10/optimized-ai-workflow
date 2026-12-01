#!/usr/bin/env python3
"""A stand-in for the API, for the relay's tests only (step 10.3):

    python3 test-upstream.py --port-file FILE --seen FILE [--pause S]

It answers every POST with a short streamed answer in two parts, PAUSE
seconds apart, with a usage line and a rate-limit header, and writes each
request's method, path, header names and values, and body size, as a JSON
line to SEEN, so a test can see exactly what the relay forwarded."""

import argparse
import http.server
import json
import os
import sys
import time


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.0"

    def log_message(self, fmt, *args):
        pass

    def do_POST(self):
        length = int(self.headers.get("content-length", "0"))
        body = self.rfile.read(length)
        with open(self.server.seen, "a") as f:
            f.write(json.dumps({"method": "POST", "path": self.path, "headers": [[k.lower(), v] for k, v in self.headers.items()], "size": len(body)}) + "\n")
        self.send_response(200)
        self.send_header("content-type", "text/event-stream")
        self.send_header("anthropic-ratelimit-unified-status", "allowed")
        self.send_header("x-other", "dropped")
        self.end_headers()
        self.wfile.write(b'event: message_start\ndata: {"type":"message_start","message":{"usage":{"input_tokens":12,"output_tokens":1}}}\n\n')
        self.wfile.flush()
        time.sleep(self.server.pause)
        self.wfile.write(b'event: message_delta\ndata: {"type":"message_delta","usage":{"output_tokens":7}}\n\nevent: message_stop\ndata: {"type":"message_stop"}\n\n')
        self.wfile.flush()


def main(argv):
    p = argparse.ArgumentParser()
    p.add_argument("--port-file", required=True)
    p.add_argument("--seen", required=True)
    p.add_argument("--pause", type=float, default=0)
    args = p.parse_args(argv)
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    server.daemon_threads = True
    server.seen = args.seen
    server.pause = args.pause
    with open(args.port_file + ".tmp", "w") as f:
        f.write("%d\n" % server.server_address[1])
    os.replace(args.port_file + ".tmp", args.port_file)
    server.serve_forever()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
