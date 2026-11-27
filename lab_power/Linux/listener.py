#!/usr/bin/env python3
import http.server
import os
import socketserver
import threading

PORT = 8080

class LabPowerHandler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/ping'):
            self.send_response(200)
            self.send_header('Content-type', 'text/plain')
            self.end_headers()
            self.wfile.write(b'OK')
        elif self.path.startswith('/shutdown'):
            self.send_response(200)
            self.send_header('Content-type', 'text/plain')
            self.end_headers()
            self.wfile.write(b'OK')
            # Executes poweroff asynchronously after returning HTTP 200 OK
            threading.Thread(target=lambda: os.system('/sbin/poweroff || /sbin/shutdown -h now || shutdown -h now')).start()
        else:
            self.send_error(404)

    def log_message(self, format, *args):
        return  # Silence console HTTP logging

if __name__ == '__main__':
    with socketserver.TCPServer(('', PORT), LabPowerHandler) as httpd:
        httpd.serve_forever()