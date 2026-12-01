#!/usr/bin/env python3
"""
事项追踪器 PWA 本地服务：静态文件 + 彩票开奖 API 代理。

官方开奖接口未开放跨域，浏览器无法直接请求，因此通过本代理转发。

用法：
    python3 server.py            # 默认 0.0.0.0:8080
    python3 server.py 9000       # 指定端口

接口：
    GET /api/lottery?type=ssq&count=6
    type: ssq(双色球) / dlt(大乐透) / 3d(福彩3D) / qlc(七乐彩) / kl8(快乐8) / pl3(排列3)
"""
import json
import os
import sys
import urllib.parse
import urllib.request
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent

CWL_URL = "https://www.cwl.gov.cn/cwl_admin/front/cwlkj/search/kjxx/findDrawNotice?name={param}&issueCount={count}"
SPORT_URL = "https://webapi.sporttery.cn/gateway/lottery/getHistoryPageListV1.qry?gameNo={param}&provinceId=0&pageSize={count}&isVerify=1&pageNo=1"

# type -> (provider, api param)
PROVIDERS = {
    "ssq": ("cwl", "ssq"),
    "dlt": ("sporttery", "85"),
    "3d": ("cwl", "3d"),
    "qlc": ("cwl", "qlc"),
    "kl8": ("cwl", "kl8"),
    "pl3": ("sporttery", "35"),
}

HEADERS = {
    "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
    "Accept": "application/json, text/plain, */*",
}


class TrackerHandler(SimpleHTTPRequestHandler):
    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == "/api/lottery":
            self.handle_lottery(urllib.parse.parse_qs(parsed.query))
        else:
            super().do_GET()

    def handle_lottery(self, query):
        lotto_type = (query.get("type") or ["ssq"])[0]
        try:
            count = max(1, min(int((query.get("count") or ["6"])[0]), 20))
        except ValueError:
            count = 6

        provider, param = PROVIDERS.get(lotto_type, ("cwl", "ssq"))
        if provider == "cwl":
            url = CWL_URL.format(param=param, count=count)
            referer = "https://www.cwl.gov.cn/"
        else:
            url = SPORT_URL.format(param=param, count=count)
            referer = "https://www.sporttery.cn/"

        headers = dict(HEADERS)
        headers["Referer"] = referer

        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=15) as resp:
                raw = resp.read()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(raw)
        except Exception as exc:  # noqa: BLE001
            self.send_json({"error": str(exc), "type": lotto_type}, 502)

    def send_json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, fmt, *args):
        sys.stderr.write("[tracker] " + (fmt % args) + "\n")


def main():
    # 发布环境通过 PORT 注入；本地可命令行指定；默认 8080
    env_port = os.environ.get("PORT")
    if env_port and env_port.isdigit():
        port = int(env_port)
    else:
        port = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
    handler = partial(TrackerHandler, directory=str(ROOT))
    server = ThreadingHTTPServer(("0.0.0.0", port), handler)
    print(f"事项追踪器服务已启动: http://localhost:{port}/index.html")
    print(f"彩票代理接口: http://localhost:{port}/api/lottery?type=ssq")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n已停止")
        server.shutdown()


if __name__ == "__main__":
    main()
