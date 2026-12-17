"""Company overview: online devices, active time, productivity, hourly activity."""
from collections import defaultdict
from datetime import timedelta

from fastapi import APIRouter, Depends
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..core.config import settings
from ..core.db import get_db, utcnow
from ..core.deps import current_user, device_query
from ..models import Activity, Alert, Device, User
from ..services.productivity import classify

router = APIRouter(prefix="/api", tags=["analytics"])


@router.get("/overview")
def overview(days: int = 1, tz_offset: int = 0, u: User = Depends(current_user), db: Session = Depends(get_db)):
    """tz_offset = browser minutes east of UTC, so the hourly chart uses local hours."""
    days = max(1, min(days, 31))
    now = utcnow()
    devs = device_query(db, u).all()
    ids = [d.id for d in devs] or [-1]
    names = {d.id: d.employee_name or d.hostname for d in devs}
    since = now - timedelta(days=days)
    online = sum(1 for d in devs if d.last_seen and now - d.last_seen < timedelta(seconds=settings.online_window_seconds))

    # aggregate in SQL by (device, app, domain, idle)
    rows = db.query(Activity.device_id, Activity.app, Activity.domain, Activity.idle, func.sum(Activity.seconds)) \
        .filter(Activity.device_id.in_(ids), Activity.started_at >= since) \
        .group_by(Activity.device_id, Activity.app, Activity.domain, Activity.idle).all()
    cats, apps, sites = defaultdict(int), defaultdict(int), defaultdict(int)
    per_dev = defaultdict(lambda: defaultdict(int))
    idle = 0
    for did, app, dom, is_idle, secs in rows:
        secs = int(secs or 0)
        if is_idle:
            idle += secs
            continue
        c = classify(app, dom)
        cats[c] += secs
        per_dev[did][c] += secs
        apps[app] += secs
        if dom:
            sites[dom] += secs

    hourly = [0] * 24
    for started, secs in db.query(Activity.started_at, Activity.seconds).filter(
            Activity.device_id.in_(ids), Activity.idle.is_(False), Activity.started_at >= now - timedelta(days=1)):
        hourly[(started + timedelta(minutes=tz_offset)).hour] += secs

    def score(c):
        p, n = c.get("productive", 0), c.get("unproductive", 0)
        return round(100 * p / (p + n)) if p + n else None

    people = sorted(({"device_id": did, "name": names.get(did, "?"), "active_seconds": sum(c.values()),
                      "score": score(c)} for did, c in per_dev.items()), key=lambda x: -x["active_seconds"])

    def top(d, is_site):
        return [{"name": k, "seconds": v, "category": classify("" if is_site else k, k if is_site else "")}
                for k, v in sorted(d.items(), key=lambda x: -x[1])[:8]]

    return {"devices": len(devs), "online": online, "active_seconds": sum(cats.values()), "idle_seconds": idle,
            "productivity": score(cats), "categories": dict(cats), "hourly": hourly,
            "top_apps": top(apps, False), "top_sites": top(sites, True), "people": people[:10],
            "alerts_24h": db.query(func.count(Alert.id)).filter(
                Alert.device_id.in_(ids), Alert.created_at >= now - timedelta(days=1)).scalar()}
