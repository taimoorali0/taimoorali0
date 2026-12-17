from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy.orm import Session

from ..core.config import PLANS
from ..core.db import get_db
from ..core.deps import audit, current_user
from ..core.security import (client_ip, hash_password, limiter, make_token, validate_password,
                             verify_password, verify_password_timing_safe)
from ..models import Company, User
from ..schemas import PasswordIn, SignupIn

router = APIRouter(prefix="/api", tags=["auth"])


@router.post("/auth/signup")
def signup(data: SignupIn, request: Request, db: Session = Depends(get_db)):
    limiter.check("signup:" + client_ip(request), 5, 3600)
    validate_password(data.password)
    if db.query(User).filter_by(email=data.email).first():
        raise HTTPException(400, "Email already registered")
    company = Company(name=data.company, plan="free", max_devices=PLANS["free"])
    db.add(company)
    db.flush()
    user = User(company_id=company.id, email=data.email, name=data.name,
                password_hash=hash_password(data.password), role="owner")
    db.add(user)
    db.flush()
    audit(db, user, "Created workspace", company.name, request)
    db.commit()
    return {"token": make_token(user.id, user.token_version)}


@router.post("/auth/login")
def login(request: Request, form: OAuth2PasswordRequestForm = Depends(), db: Session = Depends(get_db)):
    email = form.username.lower().strip()[:200]
    limiter.check("login-ip:" + client_ip(request), 20, 300)
    limiter.check("login-user:" + email, 8, 900)
    user = db.query(User).filter_by(email=email).first()
    if not verify_password_timing_safe(form.password[:128], user.password_hash if user else None):
        raise HTTPException(401, "Wrong email or password")
    return {"access_token": make_token(user.id, user.token_version), "token_type": "bearer",
            "must_change_password": user.must_change_password}


@router.get("/me")
def me(u: User = Depends(current_user)):
    c = u.company
    return {"id": u.id, "name": u.name, "email": u.email, "role": u.role, "team_id": u.team_id,
            "must_change_password": u.must_change_password,
            "company": {"name": c.name, "plan": c.plan, "max_devices": c.max_devices,
                        "retention_days": c.retention_days, "device_count": len(c.devices),
                        "enroll_token": c.enroll_token if u.role in ("owner", "admin") else None}}


@router.post("/me/password")
def change_password(data: PasswordIn, request: Request, u: User = Depends(current_user),
                    db: Session = Depends(get_db)):
    limiter.check(f"pw:{u.id}", 10, 900)
    if not verify_password(data.current, u.password_hash):
        raise HTTPException(400, "Current password is wrong")
    validate_password(data.new)
    u.password_hash = hash_password(data.new)
    u.token_version += 1
    u.must_change_password = False
    audit(db, u, "Changed own password", "", request)
    db.commit()
    return {"ok": True, "token": make_token(u.id, u.token_version)}


@router.post("/me/logout-all")
def logout_all(u: User = Depends(current_user), db: Session = Depends(get_db)):
    u.token_version += 1
    db.commit()
    return {"ok": True}
