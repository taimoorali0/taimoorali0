"""Rules (websites / apps), per-person restrictions, access requests and alerts."""
from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session

from ..core.config import CAN_ADMIN
from ..core.db import get_db, utcnow
from ..core.deps import audit, current_user, device_query, require, visible_device
from ..models import AccessRequest, Alert, Device, Rule, RuleState, User
from ..schemas import DecisionIn, RestrictionAction, RuleIn, RulePatch
from ..services import restrictions as rs

MODE_TEXT = {"block": "Blocked", "warn": "Warn-then-block", "alert": "Monitored"}

router = APIRouter(prefix="/api", tags=["policies"])


@router.get("/rules")
def list_rules(u: User = Depends(current_user), db: Session = Depends(get_db)):
    return [{"id": r.id, "kind": r.kind, "value": r.value, "device_id": r.device_id, "mode": r.mode,
             "warn_limit": r.warn_limit}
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
        if (exists.mode, exists.warn_limit) != (data.mode, data.warn_limit):
            exists.mode, exists.warn_limit = data.mode, data.warn_limit
            audit(db, u, f"Rule changed to {MODE_TEXT[data.mode]}", data.value, request)
            db.commit()
        return {"id": exists.id}
    r = Rule(company_id=u.company_id, kind=data.kind, value=data.value, device_id=data.device_id,
             mode=data.mode, warn_limit=data.warn_limit)
    db.add(r)
    audit(db, u, f"{MODE_TEXT[data.mode]} {data.kind}", data.value, request)
    db.commit()
    return {"id": r.id}


@router.patch("/rules/{rule_id}")
def patch_rule(rule_id: int, data: RulePatch, request: Request, u: User = Depends(current_user),
               db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    r = db.query(Rule).filter_by(id=rule_id, company_id=u.company_id).first()
    if not r:
        raise HTTPException(404, "Rule not found")
    if data.mode:
        r.mode = data.mode
    if data.warn_limit:
        r.warn_limit = data.warn_limit
    audit(db, u, f"Rule changed to {MODE_TEXT[r.mode]}", r.value, request)
    db.commit()
    return {"ok": True}


@router.delete("/rules/{rule_id}")
def delete_rule(rule_id: int, request: Request, u: User = Depends(current_user), db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    r = db.query(Rule).filter_by(id=rule_id, company_id=u.company_id).first()
    if not r:
        raise HTTPException(404, "Rule not found")
    audit(db, u, f"Removed {r.kind} rule", r.value, request)
    for M in (RuleState, AccessRequest):
        db.query(M).filter(M.rule_id == r.id).delete(synchronize_session=False)
    db.delete(r)
    db.commit()
    return {"ok": True}


# ---------- per-person restrictions (one device) ----------
@router.get("/devices/{device_id}/restrictions")
def device_restrictions(device_id: int, u: User = Depends(current_user), db: Session = Depends(get_db)):
    d = visible_device(db, u, device_id)
    now, sts = utcnow(), rs.states(db, d.id)
    return [rs.describe(r, sts.get(r.id), now) for r in rs.device_rules(db, d)]


@router.post("/devices/{device_id}/restrictions/{rule_id}")
def change_restriction(device_id: int, rule_id: int, data: RestrictionAction, request: Request,
                       u: User = Depends(current_user), db: Session = Depends(get_db)):
    """Only owners/admins can lift a block or allow a site for one person."""
    require(u, CAN_ADMIN)
    d = visible_device(db, u, device_id)
    rule = next((r for r in rs.device_rules(db, d) if r.id == rule_id), None)
    if not rule:
        raise HTTPException(404, "Rule not found")
    st, now, who = rs.state_for(db, d, rule), utcnow(), d.employee_name or d.hostname
    if data.action == "unblock":
        rs.unblock(st)
        audit(db, u, "Unblocked for one person", f"{rule.value} for {who}", request)
    elif data.action == "allow":
        rs.allow(st, data.minutes, u.name, now)
        audit(db, u, f"Allowed ({rs.duration_text(data.minutes)})", f"{rule.value} for {who}", request)
    else:
        rs.revoke(st)
        audit(db, u, "Removed exception", f"{rule.value} for {who}", request)
    db.commit()
    return rs.describe(rule, st, now)


# ---------- access requests from employees ----------
@router.get("/access-requests")
def list_requests(status: str = "pending", u: User = Depends(current_user), db: Session = Depends(get_db)):
    ids = [d.id for d in device_query(db, u).with_entities(Device.id)]
    if not ids:
        return []
    q = db.query(AccessRequest, Device.hostname, Device.employee_name) \
        .join(Device, AccessRequest.device_id == Device.id).filter(AccessRequest.device_id.in_(ids))
    if status != "all":
        q = q.filter(AccessRequest.status == status)
    rows = q.order_by(AccessRequest.id.desc()).limit(200).all()
    return [{"id": r.id, "device_id": r.device_id, "device": e or h, "rule_id": r.rule_id, "target": r.target,
             "reason": r.reason, "status": r.status, "minutes": r.minutes, "decided_by": r.decided_by,
             "decided_at": r.decided_at, "created_at": r.created_at} for r, h, e in rows]


@router.post("/access-requests/{req_id}")
def decide_request(req_id: int, data: DecisionIn, request: Request, u: User = Depends(current_user),
                   db: Session = Depends(get_db)):
    require(u, CAN_ADMIN)
    r = db.query(AccessRequest).filter_by(id=req_id, company_id=u.company_id).first()
    if not r:
        raise HTTPException(404, "Request not found")
    d = visible_device(db, u, r.device_id)
    if r.status != "pending":
        raise HTTPException(400, f"Already {r.status}")
    rule = db.get(Rule, r.rule_id)
    now, who = utcnow(), d.employee_name or d.hostname
    r.status, r.decided_by, r.decided_at = ("approved" if data.approve else "denied"), u.name, now
    if data.approve:
        r.minutes = data.minutes
        rs.allow(rs.state_for(db, d, rule), data.minutes, u.name, now)
        audit(db, u, f"Approved access ({rs.duration_text(data.minutes)})", f"{r.target} for {who}", request)
    else:
        audit(db, u, "Denied access", f"{r.target} for {who}", request)
    db.commit()
    return {"ok": True, "status": r.status}


@router.get("/alerts")
def list_alerts(limit: int = 100, after_id: int = 0, u: User = Depends(current_user), db: Session = Depends(get_db)):
    ids = [d.id for d in device_query(db, u).with_entities(Device.id)]
    if not ids:
        return []
    q = db.query(Alert, Device.hostname, Device.employee_name).join(Device, Alert.device_id == Device.id) \
        .filter(Alert.device_id.in_(ids))
    if after_id:
        q = q.filter(Alert.id > after_id)
    rows = q.order_by(Alert.id.desc()).limit(max(1, min(limit, 500))).all()
    return [{"id": a.id, "device_id": a.device_id, "device": e or h, "message": a.message, "level": a.level,
             "created_at": a.created_at} for a, h, e in rows]
