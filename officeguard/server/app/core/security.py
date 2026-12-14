"""Passwords, tokens, rate limiting and HTTP security headers."""
import hashlib
import secrets
import threading
import time
from collections import defaultdict, deque
from datetime import timedelta

import bcrypt
from fastapi import HTTPException, Request
from jose import JWTError, jwt
from starlette.middleware.base import BaseHTTPMiddleware

from .config import settings
from .db import utcnow


# ---------- passwords ----------
def hash_password(p: str) -> str:
    return bcrypt.hashpw(p.encode()[:72], bcrypt.gensalt(rounds=12)).decode()


def verify_password(p: str, h: str) -> bool:
    try:
        return bcrypt.checkpw(p.encode()[:72], h.encode())
    except ValueError:
        return False


_DUMMY_HASH = hash_password("timing-equaliser-1")


def verify_password_timing_safe(p: str, h: str | None) -> bool:
    """Always spend bcrypt time so attackers can't detect which emails exist."""
    if h is None:
        verify_password(p, _DUMMY_HASH)
        return False
    return verify_password(p, h)


def validate_password(p: str):
    if len(p) < 8 or len(p) > 128 or p.isdigit() or p.isalpha():
        raise HTTPException(400, "Password must be 8-128 characters with letters and numbers")


def sha256(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


def new_secret(n: int = 32) -> str:
    return secrets.token_urlsafe(n)


# ---------- JWT ----------
def make_token(user_id: int, version: int) -> str:
    exp = utcnow() + timedelta(hours=settings.token_hours)
    return jwt.encode({"sub": str(user_id), "v": version, "exp": exp}, settings.secret(), algorithm="HS256")


def decode_token(token: str) -> tuple[int, int]:
    try:
        c = jwt.decode(token, settings.secret(), algorithms=["HS256"])
        return int(c["sub"]), int(c.get("v", -1))
    except (JWTError, KeyError, ValueError):
        raise HTTPException(401, "Invalid or expired session")


# ---------- rate limiting ----------
class RateLimiter:
    """In-memory sliding window limiter (the app runs as a single process)."""

    def __init__(self):
        self.hits: dict[str, deque] = defaultdict(deque)
        self.lock = threading.Lock()

    def check(self, key: str, limit: int, window: int):
        now = time.time()
        with self.lock:
            q = self.hits[key]
            while q and q[0] < now - window:
                q.popleft()
            if len(q) >= limit:
                retry = int(q[0] + window - now) + 1
                raise HTTPException(429, f"Too many attempts. Try again in {retry} seconds.",
                                    headers={"Retry-After": str(retry)})
            q.append(now)
            if len(self.hits) > 50_000:
                for k in [k for k, v in self.hits.items() if not v or v[-1] < now - 3600]:
                    del self.hits[k]

    def reset(self):
        with self.lock:
            self.hits.clear()


limiter = RateLimiter()


def client_ip(req: Request) -> str:
    return req.client.host if req.client else "unknown"


class SecurityHeaders(BaseHTTPMiddleware):
    async def dispatch(self, request, call_next):
        resp = await call_next(request)
        h = resp.headers
        h["X-Content-Type-Options"] = "nosniff"
        h["X-Frame-Options"] = "DENY"
        h["Referrer-Policy"] = "no-referrer"
        h["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()"
        h["Content-Security-Policy"] = (
            "default-src 'self'; img-src 'self' blob: data:; style-src 'self' 'unsafe-inline'; "
            "script-src 'self' 'unsafe-inline'; connect-src 'self'; worker-src 'self'; "
            "manifest-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'")
        if request.url.scheme == "https" or request.headers.get("x-forwarded-proto") == "https":
            h["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
        if request.url.path.startswith("/api/"):
            h["Cache-Control"] = "no-store"
        return resp
