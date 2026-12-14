"""Security helpers: rate limiting, security headers, production checks."""
import hashlib
import os
import threading
import time
from collections import defaultdict, deque

from fastapi import HTTPException, Request
from starlette.middleware.base import BaseHTTPMiddleware

PRODUCTION = os.getenv("OG_ENV", "development") == "production"


def sha256(s: str) -> str:
    return hashlib.sha256(s.encode()).hexdigest()


class RateLimiter:
    """Simple in-memory sliding window limiter (single server process)."""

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
            if len(self.hits) > 50000:  # avoid unbounded growth
                for k in [k for k, v in self.hits.items() if not v or v[-1] < now - 3600]:
                    del self.hits[k]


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
        h["Content-Security-Policy"] = ("default-src 'self'; img-src 'self' blob: data:; "
                                        "style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; "
                                        "connect-src 'self'; frame-ancestors 'none'")
        if request.url.scheme == "https" or request.headers.get("x-forwarded-proto") == "https":
            h["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
        if request.url.path.startswith("/api/"):
            h["Cache-Control"] = "no-store"
        return resp
