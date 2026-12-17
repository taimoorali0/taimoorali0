"""Background housekeeping: retention for screenshots/activity, expire stale commands."""
import logging
import threading
import time
from datetime import timedelta

from ..core.config import settings
from ..core.db import SessionLocal, utcnow
from ..models import Activity, Alert, Command, Company, Screenshot
from . import live

log = logging.getLogger("officeguard.maintenance")


def delete_screenshot_files(rows):
    for s in rows:
        try:
            (settings.data_dir / s.path).unlink(missing_ok=True)
        except OSError as e:
            log.warning("could not delete %s: %s", s.path, e)


def run_once() -> dict:
    stats = {"screenshots": 0, "activities": 0, "commands": 0}
    db = SessionLocal()
    try:
        now = utcnow()
        for c in db.query(Company).all():
            old = db.query(Screenshot).filter(Screenshot.company_id == c.id,
                                              Screenshot.taken_at < now - timedelta(days=c.retention_days)).all()
            delete_screenshot_files(old)
            for s in old:
                db.delete(s)
            stats["screenshots"] += len(old)
        cutoff = now - timedelta(days=settings.activity_retention_days)
        stats["activities"] = db.query(Activity).filter(Activity.started_at < cutoff).delete()
        db.query(Alert).filter(Alert.created_at < cutoff).delete()
        stats["commands"] = db.query(Command).filter(
            Command.status == "pending",
            Command.created_at < now - timedelta(minutes=settings.command_ttl_minutes)).update({"status": "expired"})
        db.commit()
        live.purge_stale()
    finally:
        db.close()
    return stats


def start_background():
    def loop():
        while True:
            try:
                s = run_once()
                if any(s.values()):
                    log.info("maintenance: %s", s)
            except Exception:
                log.exception("maintenance failed")
            time.sleep(3600)
    threading.Thread(target=loop, daemon=True, name="maintenance").start()
