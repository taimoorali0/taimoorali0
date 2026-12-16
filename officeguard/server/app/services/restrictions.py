"""Per-device site/app restrictions: warn first, block after N warnings, admin-only exceptions.

Rule modes
  block - blocked straight away
  warn  - the employee is warned on each visit; after `warn_limit` warnings the next visit
          blocks it on that computer and the admin gets a critical alert
  alert - allowed, but every visit raises an alert for the admin
Only an admin (owner/admin) can unblock it again or allow it for one person, for a while or always.
"""
from datetime import datetime, timedelta

from sqlalchemy.orm import Session

from ..models import AccessRequest, Alert, Device, Rule, RuleState

MAX_ALLOW_MINUTES = 30 * 24 * 60


def device_rules(db: Session, dev: Device) -> list[Rule]:
    return db.query(Rule).filter(Rule.company_id == dev.company_id,
                                 (Rule.device_id.is_(None)) | (Rule.device_id == dev.id)) \
        .order_by(Rule.kind, Rule.value).all()


def states(db: Session, device_id: int) -> dict[int, RuleState]:
    return {s.rule_id: s for s in db.query(RuleState).filter_by(device_id=device_id)}


def state_for(db: Session, dev: Device, rule: Rule) -> RuleState:
    st = db.query(RuleState).filter_by(device_id=dev.id, rule_id=rule.id).first()
    if not st:
        st = RuleState(company_id=dev.company_id, device_id=dev.id, rule_id=rule.id, strikes=0, blocked=False,
                       allow_forever=False)
        db.add(st)
        db.flush()
    return st


def is_allowed(st: RuleState | None, now: datetime) -> bool:
    return bool(st and (st.allow_forever or (st.allowed_until and st.allowed_until > now)))


def status(rule: Rule, st: RuleState | None, now: datetime) -> str:
    """allowed | blocked | warn | watch"""
    if is_allowed(st, now):
        return "allowed"
    if rule.mode == "warn":
        return "blocked" if st and st.blocked else "warn"
    if rule.mode == "alert":
        return "watch"
    return "blocked"


def describe(rule: Rule, st: RuleState | None, now: datetime) -> dict:
    return {"rule_id": rule.id, "kind": rule.kind, "value": rule.value, "mode": rule.mode,
            "limit": rule.warn_limit, "strikes": st.strikes if st else 0, "status": status(rule, st, now),
            "device_only": rule.device_id is not None,
            "allowed_until": st.allowed_until if st and not st.allow_forever else None,
            "allow_forever": bool(st and st.allow_forever), "allowed_by": st.allowed_by if st else "",
            "blocked_at": st.blocked_at if st else None,
            "last_violation_at": st.last_violation_at if st else None}


def policy_for(db: Session, dev: Device, now: datetime) -> dict:
    """What the agent must enforce right now."""
    sts = states(db, dev.id)
    items = [describe(r, sts.get(r.id), now) for r in device_rules(db, dev)]
    active = [i for i in items if i["status"] != "allowed"]
    return {
        "blocked_sites": sorted({i["value"] for i in active if i["kind"] == "site" and i["status"] == "blocked"}),
        "blocked_apps": sorted({i["value"] for i in active if i["kind"] == "app" and i["status"] == "blocked"}),
        "restrictions": [{k: i[k] for k in ("rule_id", "kind", "value", "mode", "status", "strikes", "limit")}
                         for i in active],
    }


def _alert(db: Session, dev: Device, level: str, msg: str):
    db.add(Alert(company_id=dev.company_id, device_id=dev.id, level=level, message=msg[:500]))


def _label(rule: Rule) -> str:
    return rule.value if rule.kind == "site" else f"app {rule.value}"


def record_violation(db: Session, dev: Device, rule: Rule, now: datetime) -> str:
    """The employee opened a restricted site/app. Returns the resulting status."""
    st = state_for(db, dev, rule)
    st.last_violation_at = now
    target = _label(rule)
    if is_allowed(st, now):
        return "allowed"
    if rule.mode == "alert":
        _alert(db, dev, "warning", f"Opened {target} (monitored)")
        return "watch"
    if rule.mode == "warn" and not st.blocked:
        st.strikes += 1
        if st.strikes <= rule.warn_limit:
            _alert(db, dev, "warning", f"Warning {st.strikes} of {rule.warn_limit}: opened {target}")
            return "warn"
        st.blocked, st.blocked_at = True, now
        _alert(db, dev, "critical",
               f"Opened {target} again after {rule.warn_limit} warning(s) - now BLOCKED on this computer")
        return "blocked"
    _alert(db, dev, "critical", f"Tried to open blocked {target}")
    return "blocked"


def unblock(st: RuleState):
    st.blocked, st.blocked_at, st.strikes = False, None, 0


def allow(st: RuleState, minutes: int | None, by: str, now: datetime):
    st.allow_forever = minutes is None
    st.allowed_until = None if minutes is None else now + timedelta(minutes=minutes)
    st.allowed_by = by


def revoke(st: RuleState):
    st.allow_forever, st.allowed_until, st.allowed_by = False, None, ""


def add_request(db: Session, dev: Device, rule: Rule, reason: str):
    reason = reason.strip()[:500]
    req = db.query(AccessRequest).filter_by(device_id=dev.id, rule_id=rule.id, status="pending").first()
    if req:
        req.reason = reason or req.reason
        return req
    req = AccessRequest(company_id=dev.company_id, device_id=dev.id, rule_id=rule.id, target=rule.value,
                        reason=reason, status="pending")
    db.add(req)
    _alert(db, dev, "warning", f"Asks to open {_label(rule)}" + (f': "{reason}"' if reason else ""))
    return req


def duration_text(minutes: int | None) -> str:
    if minutes is None:
        return "always"
    if minutes < 60:
        return f"{minutes} min"
    if minutes < 24 * 60:
        h = minutes / 60
        return f"{h:g} hour" + ("" if h == 1 else "s")
    d = minutes / (24 * 60)
    return f"{d:g} day" + ("" if d == 1 else "s")


def take_notices(db: Session, dev: Device) -> list[str]:
    """Answers to the employee's access requests, delivered once."""
    out = []
    for r in db.query(AccessRequest).filter(AccessRequest.device_id == dev.id, AccessRequest.status != "pending",
                                            AccessRequest.delivered.is_(False)):
        if r.status == "approved":
            out.append(f"Your request was approved: {r.target} is open for you ({duration_text(r.minutes)}).")
        else:
            out.append(f"Your request to open {r.target} was not approved.")
        r.delivered = True
    return out
