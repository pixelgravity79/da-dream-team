"""A tiny stand-in for the Supabase auth endpoints the online accounts use, for
tests/cloud_test.gd.

Run: python3 tests/cloud_mock_server.py PORT
Accounts and their user metadata live in memory. Like Supabase, every call needs the
apikey header, tokens belong to one user, and PUT /auth/v1/user changes only the caller's
own metadata. GET/PUT /debug/rows read and write each account's saved progress (tests only).
"""
import json, sys, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

USERS = {}      # email -> {id, password}
TOKENS = {}     # access or refresh token -> user id
META = {}       # user id -> user_metadata


def session(user_id):
    access, refresh = uuid.uuid4().hex, uuid.uuid4().hex
    TOKENS[access] = user_id
    TOKENS["r:" + refresh] = user_id
    return {"access_token": access, "refresh_token": refresh, "token_type": "bearer",
            "user": {"id": user_id, "user_metadata": META.get(user_id, {})}}


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, body):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def body(self):
        length = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(length) or b"{}")

    def caller(self):
        token = (self.headers.get("Authorization") or "").replace("Bearer ", "")
        return TOKENS.get(token)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/debug/rows":
            # Each account's saved progress (its user_metadata.progress).
            return self.reply(200, {uid: m.get("progress", {}) for uid, m in META.items()})
        if not self.headers.get("apikey"):
            return self.reply(401, {"message": "No API key"})
        self.reply(404, {})

    def do_PUT(self):
        url = urlparse(self.path)
        data = self.body()
        if url.path == "/debug/rows":
            META.setdefault(data["user_id"], {})["progress"] = data["progress"]
            return self.reply(200, {})
        if not self.headers.get("apikey"):
            return self.reply(401, {"message": "No API key"})
        if url.path == "/auth/v1/user":
            user = self.caller()
            if not user:
                return self.reply(401, {"msg": "invalid JWT"})
            META.setdefault(user, {}).update(data.get("data", {}))
            return self.reply(200, {"id": user, "user_metadata": META[user]})
        self.reply(404, {})

    def do_POST(self):
        url = urlparse(self.path)
        if not self.headers.get("apikey"):
            return self.reply(401, {"message": "No API key"})
        data = self.body()
        query = parse_qs(url.query)
        if url.path == "/auth/v1/signup":
            if data["email"] in USERS:
                return self.reply(422, {"msg": "User already registered"})
            if len(data.get("password", "")) < 6:
                return self.reply(422, {"msg": "Password should be at least 6 characters"})
            user_id = str(uuid.uuid4())
            USERS[data["email"]] = {"id": user_id, "password": data["password"]}
            return self.reply(200, session(user_id))
        if url.path == "/auth/v1/token":
            grant = query.get("grant_type", [""])[0]
            if grant == "password":
                user = USERS.get(data.get("email"))
                if not user or user["password"] != data.get("password"):
                    return self.reply(400, {"error_description": "Invalid login credentials"})
                return self.reply(200, session(user["id"]))
            if grant == "refresh_token":
                user_id = TOKENS.pop("r:" + data.get("refresh_token", ""), None)
                if not user_id:
                    return self.reply(400, {"error_description": "Invalid Refresh Token"})
                return self.reply(200, session(user_id))
        self.reply(404, {})


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
