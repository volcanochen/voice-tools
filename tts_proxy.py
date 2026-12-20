"""
TTS format adapter proxy for speech.cpp + Read Aloud browser extension.

Why this exists:
  The Read Aloud extension (ken107/read-aloud) hardcodes `response_format=mp3`
  in its OpenAI TTS engine, but speech.cpp only serves `wav` / `pcm`.
  This proxy rewrites `response_format` to "wav" on POST /v1/audio/speech
  and passes everything else through untouched. No audio transcoding happens:
  speech.cpp natively synthesizes WAV/PCM, the proxy only touches the
  request JSON.

Listen 127.0.0.1:18766 -> forward 127.0.0.1:18765 by default.

Usage:
  python tts_proxy.py [--port 18766] [--upstream http://127.0.0.1:18765]

Stdlib only, no third-party dependencies. Python 3.8+.
"""
import argparse
import json
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOP_HEADERS = {"connection", "keep-alive", "transfer-encoding", "te", "trailer",
               "proxy-authenticate", "proxy-authorization", "upgrade"}


def build_handler(upstream):
    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def _forward(self, method):
            length = int(self.headers.get("Content-Length") or 0)
            body = self.rfile.read(length) if length else None

            if method == "POST" and self.path.startswith("/v1/audio/speech") and body:
                try:
                    data = json.loads(body)
                    if isinstance(data, dict):
                        data["response_format"] = "wav"
                        body = json.dumps(data).encode("utf-8")
                except (ValueError, UnicodeDecodeError):
                    pass

            req = urllib.request.Request(upstream + self.path, data=body, method=method)
            for key, value in self.headers.items():
                # content-length must not be copied: urllib re-sets it from the
                # (possibly rewritten) body; copying the old one truncates the JSON
                if key.lower() not in HOP_HEADERS and key.lower() != "content-length":
                    req.add_header(key, value)

            try:
                resp = urllib.request.urlopen(req, timeout=600)
                status, headers, payload = resp.status, resp.headers, resp.read()
            except urllib.error.HTTPError as e:
                status, headers, payload = e.code, e.headers, e.read()
            except Exception as e:  # upstream down
                msg = json.dumps({"error": {"message": f"proxy: upstream ({upstream}) unreachable: {e}"}}).encode()
                self.send_response(502)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(msg)))
                self.end_headers()
                self.wfile.write(msg)
                return

            self.send_response(status)
            for key, value in headers.items():
                if key.lower() not in HOP_HEADERS and key.lower() != "content-length":
                    self.send_header(key, value)
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)

        def do_GET(self):
            self._forward("GET")

        def do_POST(self):
            self._forward("POST")

        def do_OPTIONS(self):
            self._forward("OPTIONS")

        def log_message(self, fmt, *args):
            print(f"{self.address_string()} {fmt % args}", flush=True)

    return Handler


def main():
    parser = argparse.ArgumentParser(description="TTS format adapter proxy (mp3 request -> wav)")
    parser.add_argument("--port", type=int, default=18766, help="port to listen on (default 18766)")
    parser.add_argument("--upstream", default="http://127.0.0.1:18765", help="speech.cpp serve URL (default http://127.0.0.1:18765)")
    args = parser.parse_args()

    print(f"TTS proxy listening on 127.0.0.1:{args.port} -> {args.upstream}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", args.port), build_handler(args.upstream)).serve_forever()


if __name__ == "__main__":
    main()
