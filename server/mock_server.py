#!/usr/bin/env python3
import json
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

def sse_line(payload: dict) -> bytes:
    return f"data: {json.dumps(payload, ensure_ascii=False)}\n\n".encode("utf-8")


class ExplainMockHandler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path != "/v1/explain":
            self.send_error(404, "Not Found")
            return

        length = int(self.headers.get("Content-Length", 0))
        raw_body = self.rfile.read(length).decode("utf-8") if length > 0 else "{}"
        print(f"--> POST {self.path}: {raw_body}")

        if "test_500" in raw_body:
            self.send_response(500)
            self.end_headers()
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.end_headers()

        try:
            if "test_timeout" in raw_body:
                for _ in range(30):
                    self.wfile.write(b": keep-alive\n\n")
                    self.wfile.flush()
                    time.sleep(1.0)
                return

            if "test_interrupt" in raw_body:
                self.wfile.write(sse_line({"type": "confidence", "value": "high"}))
                self.wfile.write(delta("meaning", "Ой, всё пропало..."))
                self.wfile.flush()
                time.sleep(0.2)
                return

            events = [
                sse_line({"type": "confidence", "value": "high"}),
                delta("meaning", "Это "),
                delta("meaning", "тестовый стрим ответа. "),
                delta("joke", "Шутка в том, что "),
                delta("joke", "сервер ненастоящий."),
                delta("usage", "Для отладки интерфейса."),
                delta("origin", "Python-скрипт."),
                delta("reply1", "Понял, спасибо!"),
                delta("reply2", "Ха-ха, забавно."),
                sse_line({"type": "done"}),
            ]
            for chunk in events:
                self.wfile.write(chunk)
                self.wfile.flush()
                time.sleep(1)
            print("<-- Stream finished cleanly")

        except (BrokenPipeError, ConnectionResetError):
            print("<-- Client cancelled / closed connection")

def delta(section: str, text: str) -> bytes:
    return sse_line({"type": "delta", "section": section, "text": text})


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", 8080), ExplainMockHandler)
    print("Mock SSE server listening on http://127.0.0.1:8080")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")