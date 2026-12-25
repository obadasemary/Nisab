import http.server
import sys

folder, log, port_file = sys.argv[1:]


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args):
        super().__init__(*args, directory=folder)

    def end_headers(self):
        self.send_header("Set-Cookie", "_octo=test; Max-Age=31536000; Path=/")
        super().end_headers()

    def log_message(self, *args):
        with open(log, "a", encoding="utf-8") as file:
            file.write(f"{self.path} {dict(self.headers.items())}\n")


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(port_file, "w", encoding="utf-8") as file:
    file.write(str(server.server_port))
server.serve_forever()
