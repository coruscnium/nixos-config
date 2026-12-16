#!/usr/bin/env python3
"""Password gate for the Fursonal wiki.

Serves one password field on auth.coruscnium.me and a signed session cookie
for .coruscnium.me. nginx checks /api/auth via auth_request before serving any
file from /srv/fursonal.
"""

import hashlib
import hmac
import html
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOST = "127.0.0.1"
PORT = int(os.environ.get("PORT", "3000"))
CREDENTIALS = os.environ.get("CREDENTIALS_DIRECTORY", "")

VAULT_URL = "https://vault.coruscnium.me"
AUTH_URL = "https://auth.coruscnium.me"
COOKIE_NAME = "fursonal-auth"
COOKIE_DOMAIN = "coruscnium.me"
SESSION_SECONDS = 30 * 24 * 60 * 60


def read_credential(name):
    with open(os.path.join(CREDENTIALS, name), encoding="utf-8") as f:
        return f.read().strip()


PASSWORD_HASH = read_credential("password-hash")
SECRET = read_credential("secret").encode("utf-8")

FAILURES = {}
MAX_FAILURES = 10
FAILURE_WINDOW = 5 * 60


def safe_redirect(target):
    if target and (target == VAULT_URL or target.startswith(VAULT_URL + "/") or target.startswith(VAULT_URL + "?")):
        return target
    return VAULT_URL + "/"


def signature(expires):
    return hmac.new(SECRET, str(expires).encode("ascii"), hashlib.sha256).hexdigest()


def make_cookie():
    expires = int(time.time()) + SESSION_SECONDS
    return f"{expires}.{signature(expires)}"


def has_valid_cookie(header):
    if not header:
        return False
    for part in header.split(";"):
        name, _, value = part.strip().partition("=")
        if name != COOKIE_NAME:
            continue
        try:
            expires_text, sig = value.split(".", 1)
            expires = int(expires_text)
        except ValueError:
            return False
        if expires < time.time():
            return False
        return hmac.compare_digest(sig, signature(expires))
    return False


def client_ip(handler):
    return (
        handler.headers.get("CF-Connecting-IP")
        or handler.headers.get("X-Forwarded-For", "").split(",")[0].strip()
        or handler.client_address[0]
    )


def rate_limited(ip):
    now = time.time()
    count, reset = FAILURES.get(ip, (0, 0))
    if now > reset:
        FAILURES[ip] = (0, now + FAILURE_WINDOW)
        return False
    return count >= MAX_FAILURES


def record_failure(ip):
    now = time.time()
    count, reset = FAILURES.get(ip, (0, now + FAILURE_WINDOW))
    if now > reset:
        count, reset = 0, now + FAILURE_WINDOW
    FAILURES[ip] = (count + 1, reset)


def login_page(redirect_uri, error=""):
    error_html = f'<p class="error">{html.escape(error)}</p>' if error else ""
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Fursonal — Password Required</title>
  <meta name="robots" content="noindex, nofollow, noarchive, nosnippet, noimageindex">
  <style>
    :root {{ color-scheme: light dark; }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0; min-height: 100vh; display: grid; place-items: center;
      font-family: Arial, "Archivo", sans-serif;
      background: #f6f6f6; color: #222;
    }}
    main {{
      width: min(360px, calc(100vw - 2rem)); padding: 2rem;
      border: 1px solid #a2a9b1; background: #fafafa;
    }}
    h1 {{
      margin: 0 0 .5rem; font-family: "Linux Libertine", Georgia, serif;
      font-weight: 500; font-size: 2rem; border-bottom: 1px solid #a2a9b1;
      padding-bottom: .25rem;
    }}
    p {{ margin: 0 0 1.25rem; line-height: 1.5; }}
    input[type=password] {{
      width: 100%; padding: .65rem .75rem; margin-bottom: .75rem;
      border: 1px solid #a2a9b1; background: #fff; color: #222; font: inherit;
    }}
    button {{
      width: 100%; padding: .65rem .75rem; border: 0; cursor: pointer;
      background: hsl(220, 79%, 45%); color: #fff; font: inherit; font-weight: 700;
    }}
    .error {{ color: rgb(232, 41, 41); }}
    @media (prefers-color-scheme: dark) {{
      body {{ background: #1e1f21; color: #d8dce3; }}
      main {{ border-color: #dae1ea31; background: #242629; }}
      h1 {{ border-color: #dae1ea31; }}
      input[type=password] {{ border-color: #dae1ea31; background: #1e1f21; color: #d8dce3; }}
      button {{ background: hsl(220, 79%, 65%); color: #1e1f21; }}
      .error {{ color: rgb(255, 130, 130); }}
    }}
  </style>
</head>
<body>
  <main>
    <h1>Fursonal</h1>
    <p>This site is private. Enter the password to continue.</p>
    {error_html}
    <form method="post" action="/login">
      <input type="hidden" name="redirect_uri" value="{html.escape(redirect_uri, quote=True)}">
      <input type="password" name="password" autocomplete="current-password" autofocus required aria-label="Password">
      <button type="submit">Unlock</button>
    </form>
  </main>
</body>
</html>
"""


class Handler(BaseHTTPRequestHandler):
    server_version = "fursonal-auth"

    def send(self, status, body=b"", headers=None):
        self.send_response(status)
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Robots-Tag", "noindex, nofollow, noarchive, nosnippet, noimageindex")
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path == "/robots.txt":
            self.send(
                200,
                b"User-agent: *\nDisallow: /\n",
                {"Content-Type": "text/plain; charset=utf-8"},
            )
            return
        if parsed.path == "/api/auth":
            self.send(200 if has_valid_cookie(self.headers.get("Cookie")) else 401)
            return
        if parsed.path == "/favicon.ico":
            self.send(204)
            return
        if parsed.path == "/logout":
            self.send(
                302,
                headers={
                    "Location": AUTH_URL + "/login",
                    "Set-Cookie": f"{COOKIE_NAME}=; Domain={COOKIE_DOMAIN}; Path=/; Max-Age=0; HttpOnly; Secure; SameSite=Lax",
                },
            )
            return
        if parsed.path in ("/", "/login"):
            redirect_uri = safe_redirect(parse_qs(parsed.query).get("redirect_uri", [""])[0])
            if has_valid_cookie(self.headers.get("Cookie")):
                self.send(302, headers={"Location": redirect_uri})
                return
            body = login_page(redirect_uri).encode("utf-8")
            self.send(200, body, {"Content-Type": "text/html; charset=utf-8"})
            return
        self.send(404, b"Not Found")

    def do_POST(self):
        parsed = urlparse(self.path)
        if parsed.path != "/login":
            self.send(404, b"Not Found")
            return

        ip = client_ip(self)
        if rate_limited(ip):
            self.send(429, b"Too many attempts. Try again in a few minutes.", {"Content-Type": "text/plain; charset=utf-8"})
            return

        try:
            length = min(int(self.headers.get("Content-Length", "0")), 4096)
        except ValueError:
            length = 0
        form = parse_qs(self.rfile.read(length).decode("utf-8", errors="replace"))
        password = form.get("password", [""])[0]
        redirect_uri = safe_redirect(form.get("redirect_uri", [""])[0])

        if hmac.compare_digest(hashlib.sha256(password.encode("utf-8")).hexdigest(), PASSWORD_HASH):
            FAILURES.pop(ip, None)
            cookie = f"{COOKIE_NAME}={make_cookie()}; Domain={COOKIE_DOMAIN}; Path=/; Max-Age={SESSION_SECONDS}; HttpOnly; Secure; SameSite=Lax"
            self.send(303, headers={"Location": redirect_uri, "Set-Cookie": cookie})
            return

        record_failure(ip)
        time.sleep(0.4)
        body = login_page(redirect_uri, "Incorrect password.").encode("utf-8")
        self.send(401, body, {"Content-Type": "text/html; charset=utf-8"})

    def log_message(self, fmt, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer((HOST, PORT), Handler).serve_forever()
