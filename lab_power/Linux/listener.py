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
            threading.Thread(
                target=lambda: os.system('/sbin/poweroff || /sbin/shutdown -h now || shutdown -h now'),
                daemon=True,
            ).start()
        else:
            self.send_error(404)

    def log_message(self, format, *args):
        return


class ReusableTCPServer(socketserver.TCPServer):
    allow_reuse_address = True


if __name__ == '__main__':
    with ReusableTCPServer(('', PORT), LabPowerHandler) as httpd:
        httpd.serve_forever()
