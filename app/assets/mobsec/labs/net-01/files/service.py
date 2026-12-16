import socketserver
class H(socketserver.StreamRequestHandler):
    def handle(self):
        self.wfile.write(b'MOBSEC lab service. Say HELLO.\n')
        line = self.rfile.readline().strip()
        if line == b'HELLO':
            self.wfile.write(b'Hi. The flag is MOBSEC{you_spoke_the_protocol}\n')
        else:
            self.wfile.write(b'I only understand HELLO.\n')
socketserver.TCPServer.allow_reuse_address = True
socketserver.TCPServer(('127.0.0.1', 9001), H).serve_forever()
