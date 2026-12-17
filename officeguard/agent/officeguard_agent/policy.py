"""Warn-then-block on the laptop.

The server sends, per rule, its status for this computer:
  warn    - show the employee a warning on each visit; after `limit` warnings the next visit blocks it
  blocked - blocked here (hosts file / app closed); the open tab is closed
  watch   - allowed, every visit is reported to the admin (no pop-up)
The agent acts at once (no waiting for the server) and reports each visit as a "violation";
the server stays in charge: its answer replaces anything decided locally.
"""
import time
from dataclasses import dataclass

from .activity import matches_blocked

VISIT_GAP = 120   # seconds away from a site before coming back counts as a new visit
KEEP_GOING = 60   # still on a warned site this long after the warning = another strike


@dataclass
class Event:
    kind: str          # warn | blocked | close
    rule: dict
    strikes: int = 0


class Restrictions:
    def __init__(self, items: list[dict] | None = None, clock=time.monotonic):
        self.clock = clock
        self.items: dict[int, dict] = {}
        self.local_block: set[int] = set()     # blocked here, server not told yet
        self.local_strikes: dict[int, int] = {}
        self.last_seen: dict[tuple, float] = {}    # keyed by (rule id, kind, value)
        self.last_strike: dict[tuple, float] = {}
        self.violations: list[int] = []        # rule ids to report on next sync
        self.requests: list[dict] = []         # access requests to send
        self.update(items or [])

    # ---------- server answer ----------
    def update(self, items: list[dict]):
        self.items = {int(r["rule_id"]): r for r in items}
        self.local_block.clear()
        self.local_strikes.clear()
        live = {self._key(r) for r in self.items.values()}
        for d in (self.last_seen, self.last_strike):  # forget rules that were removed or changed
            for k in [k for k in d if k not in live]:
                del d[k]

    @staticmethod
    def _key(r: dict) -> tuple:
        return int(r["rule_id"]), r["kind"], r["value"]

    def sent(self, n_violations: int, n_requests: int):
        del self.violations[:n_violations]
        del self.requests[:n_requests]

    # ---------- what is blocked right now ----------
    def status(self, rid: int) -> str:
        return "blocked" if rid in self.local_block else self.items[rid]["status"]

    def blocked_values(self, kind: str) -> set[str]:
        return {r["value"] for rid, r in self.items.items() if r["kind"] == kind and self.status(rid) == "blocked"}

    def find(self, kind: str, value: str) -> dict | None:
        return next((r for r in self.items.values() if r["kind"] == kind and r["value"] == value), None)

    def matching(self, app: str, domain: str) -> list[dict]:
        return [r for r in self.items.values()
                if (r["kind"] == "site" and matches_blocked(domain, [r["value"]]))
                or (r["kind"] == "app" and app == r["value"])]

    # ---------- called every sample ----------
    def check(self, app: str, domain: str) -> list[Event]:
        now, events = self.clock(), []
        for r in self.matching(app, domain):
            rid, key = int(r["rule_id"]), self._key(r)
            prev = self.last_seen.get(key)
            self.last_seen[key] = now
            new_visit = prev is None or not 0 <= now - prev <= VISIT_GAP
            st = self.status(rid)
            if st == "blocked":
                if r["kind"] == "app":
                    continue  # blocked apps are closed by the app killer, which raises its own alert
                if new_visit:
                    self.violations.append(rid)
                    events.append(Event("blocked", r))
                else:
                    events.append(Event("close", r))  # came back to it: just close the tab again
            elif st == "warn":
                if new_visit or now - self.last_strike.get(key, now) >= KEEP_GOING:
                    self.last_strike[key] = now
                    self.violations.append(rid)
                    self.local_strikes[rid] = self.local_strikes.get(rid, 0) + 1
                    strikes = int(r.get("strikes", 0)) + self.local_strikes[rid]
                    if strikes <= int(r.get("limit", 1)):
                        events.append(Event("warn", r, strikes))
                    else:
                        self.local_block.add(rid)
                        events.append(Event("blocked", r, strikes))
            elif st == "watch" and new_visit:
                self.violations.append(rid)
        return events

    def request_access(self, rule_id: int, reason: str):
        self.requests.append({"rule_id": int(rule_id), "reason": reason.strip()[:500]})


def message_for(ev: Event) -> tuple[str, str]:
    """(heading, text) shown to the employee."""
    r = ev.rule
    what = r["value"] if r["kind"] == "site" else r["value"].removesuffix(".exe")
    if ev.kind == "warn":
        left = int(r.get("limit", 1)) - ev.strikes
        nxt = ("If you open it again, it will be BLOCKED on this computer and your admin will be notified."
               if left <= 0 else f"{left} more warning(s) and it will be blocked on this computer.")
        return (f"Warning {ev.strikes} of {r.get('limit', 1)}",
                f"{what} is not allowed on this work computer.\n\nPlease close it now. {nxt}")
    return ("Blocked",
            f"{what} is blocked on this computer and your admin has been notified.\n\n"
            "Only your admin can open it again. If you need it for work, request access below.")
