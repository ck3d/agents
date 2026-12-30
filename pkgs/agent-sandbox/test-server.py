# HTTP server on port 3000 that survives Ctrl+C.
import signal
from http.server import HTTPServer, SimpleHTTPRequestHandler

signal.signal(signal.SIGINT, lambda *_: print("interrupted", flush=True))
HTTPServer(("127.0.0.1", 3000), SimpleHTTPRequestHandler).serve_forever()
