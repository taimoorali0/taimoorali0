"""Block rules (websites / apps) and alerts."""
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session

from ..core.config import CAN_ADMIN
from ..core.db import get_db
from ..core.deps import audit, current_user, device_query, require, visible_device
from ..models import Alert, Device, Rule, User
from ..schemas import RuleIn

router = APIRouter(prefix="/api", tags=["policies"])


@router.get("/rules")
def list_rules(u: User = Depends(current_user), db: Session = Depends(get_db)):
    return [{"id": r.id, "kind": r.kind, "value": r.value, "device_id": r.device_id}
            for r in db.query(Rule).filter_by(company_id=u.company_id).order_by(Rule.kind, Rule.value)]


@router.post("/rules")
def add_rule(data: RuleIn, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    if data.kind == "app" and not data.value.endswith(".exe"):
        raise HTTPException(400, "App rules must be an .exe name, e.g. steam.exe")
    if data.kind == "site" and "." not in data.value:
        raise HTTPException(400, "Enter a full domain, e.g. facebook.com")
    if data.device_id:
        visible_device(db, u, data.device_id)
    exists = db.query(Rule).filter_by(company_id=u.company_id, kind=data.kind, value=data.value,
                                      device_id=data.device_id).first()
    if exists:
        return {"id": exists.id}
    r = Rule(company_id=u.company_id, kind=data.kind, value=data.value, device_id=data.device_id)
    db.add(r)
    audit(db, u, f"Blocked {data.kind}", data.value, request)
    db.commit()
    return {"id": r.id}


@router.delete("/rules/{rule_id}")
def delete_rule(rule_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    r = db.query(Rule).filter_by(id=rule_id, company_id=u.company_id).first()
    if not r:
        raise HTTPException(404, "Rule not found")
    audit(db, u, f"Unblocked {r.kind}", r.value, request)
    db.delete(r)
    db.commit()
    return {"ok": True}


@router.get("/alerts")
def list_alerts(limit: int = 100, u: User = Depends(current_user), db: Session = Depends(get_db)):
    ids = [d.id for d in device_query(db, u).with_entities(Device.id)]
    if not ids:
        return []
    rows = db.query(Alert, Device.hostname, Device.employee_name).join(Device, Alert.device_id == Device.id) \
        .filter(Alert.device_id.in_(ids)).order_by(Alert.id.desc()).limit(min(limit, 500)).all()
    return [{"id": a.id, "device_id": a.device_id, "device": e or h, "message": a.message, "created_at": a.created_at}
            for a, h, e in rows]
