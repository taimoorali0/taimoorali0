"""Turns periodic samples of the active window into time segments."""
import re
from dataclasses import dataclass
from datetime import datetime, timezone

BROWSERS = {"chrome.exe", "msedge.exe", "firefox.exe", "brave.exe", "opera.exe", "vivaldi.exe", "iexplore.exe"}
DOMAIN_RE = re.compile(
    r"\b((?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+(?:com|net|org|io|pk|co|tv|me|app|dev|gov|edu|info|uk|in|ai|ae|sa|biz|xyz))\b",
    re.I)
# Many sites don't show their domain in the tab title, so recognise them by name.
KNOWN_TITLES = [
    ("youtube", "youtube.com"), ("facebook", "facebook.com"), ("instagram", "instagram.com"),
    ("whatsapp", "web.whatsapp.com"), ("netflix", "netflix.com"), ("gmail", "mail.google.com"),
    ("linkedin", "linkedin.com"), ("tiktok", "tiktok.com"), ("reddit", "reddit.com"),
    ("chatgpt", "chatgpt.com"), ("twitch", "twitch.tv"), ("google docs", "docs.google.com"),
    ("google sheets", "docs.google.com"), ("github", "github.com"), ("stack overflow", "stackoverflow.com"),
    ("outlook", "outlook.office.com"), ("pinterest", "pinterest.com"), ("snapchat", "snapchat.com"),
    (" / x", "x.com"), ("on x:", "x.com"), ("twitter", "x.com"),
]
# A search for "youtube" is not a visit to youtube.com.
SEARCH_PAGE = [(re.compile(r"\s[-—–]\s(google search)$", re.I), "google.com"),
               (re.compile(r"\s[-—–]\s(bing|search)$", re.I), "bing.com"),
               (re.compile(r"\s(at|[-—–])\sduckduckgo$", re.I), "duckduckgo.com"),
               (re.compile(r"\s[-—–]\syahoo search( results)?$", re.I), "search.yahoo.com")]
BROWSER_SUFFIX = re.compile(r"\s+[-—–]\s+(google chrome|microsoft​? edge|mozilla firefox|brave|opera|vivaldi).*$", re.I)


def domain_from(app: str, title: str) -> str:
    if app not in BROWSERS or not title:
        return ""
    t = BROWSER_SUFFIX.sub("", title).strip()
    for pat, engine in SEARCH_PAGE:
        if pat.search(t):
            return engine
    m = DOMAIN_RE.search(t)
    if m:
        return m.group(1).lower().removeprefix("www.")
    low = t.lower()
    for key, dom in KNOWN_TITLES:
        if key in low:
            return dom
    return ""


def matches_blocked(domain: str, blocked: list[str]) -> bool:
    return bool(domain) and any(domain == b or domain.endswith("." + b) for b in blocked)


@dataclass
class Segment:
    started_at: str
    app: str
    title: str
    domain: str
    idle: bool
    seconds: int

    def key(self):
        return self.app, self.title, self.domain, self.idle

    def to_json(self):
        return {"started_at": self.started_at, "app": self.app, "title": self.title[:500],
                "domain": self.domain, "idle": self.idle, "seconds": self.seconds}


class Tracker:
    """Call sample() every interval; collect() returns finished segments."""

    MAX_SEGMENT = 600  # split long segments so live data stays fresh

    def __init__(self, idle_after: int = 120):
        self.idle_after = idle_after
        self.current: Segment | None = None
        self.done: list[Segment] = []

    def sample(self, app: str, title: str, idle_secs: int, interval: int, now: datetime | None = None) -> Segment:
        now = now or datetime.now(timezone.utc)
        idle = idle_secs >= self.idle_after
        dom = "" if idle else domain_from(app, title)
        key = (app, title, dom, idle)
        c = self.current
        if c and c.key() == key and c.seconds < self.MAX_SEGMENT:
            c.seconds += interval
        else:
            if c:
                self.done.append(c)
            self.current = Segment(now.isoformat(), app, title, dom, idle, interval)
        return self.current

    def collect(self) -> list[Segment]:
        """Finished segments plus a snapshot of the running one (which then restarts)."""
        out = self.done
        if self.current:
            out = out + [self.current]
            self.current = None
        self.done = []
        return out
