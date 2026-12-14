"""Multi-tenant data model: every row belongs to a Company (SaaS tenant)."""
import secrets
from datetime import datetime
from sqlalchemy import String, Integer, ForeignKey, DateTime, Text, Boolean
from sqlalchemy.orm import Mapped, mapped_column, relationship
from .db import Base


def now():
    return datetime.utcnow()


class Company(Base):
    __tablename__ = "companies"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(200))
    plan: Mapped[str] = mapped_column(String(30), default="free")  # free / pro / enterprise
    max_devices: Mapped[int] = mapped_column(Integer, default=5)
    retention_days: Mapped[int] = mapped_column(Integer, default=7)  # screenshots auto-deleted after
    enroll_token: Mapped[str] = mapped_column(String(64), unique=True, default=lambda: secrets.token_urlsafe(24))
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)
    users = relationship("User", back_populates="company")
    devices = relationship("Device", back_populates="company")


class Team(Base):
    __tablename__ = "teams"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    name: Mapped[str] = mapped_column(String(100))


class User(Base):
    __tablename__ = "users"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"))
    email: Mapped[str] = mapped_column(String(200), unique=True)
    name: Mapped[str] = mapped_column(String(200))
    password_hash: Mapped[str] = mapped_column(String(200))
    role: Mapped[str] = mapped_column(String(20), default="admin")  # owner|admin|manager|viewer
    token_version: Mapped[int] = mapped_column(Integer, default=0)  # bump to log out all sessions
    team_id: Mapped[int | None] = mapped_column(ForeignKey("teams.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)
    company = relationship("Company", back_populates="users")


class Device(Base):
    __tablename__ = "devices"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"))
    hostname: Mapped[str] = mapped_column(String(200))
    employee_name: Mapped[str] = mapped_column(String(200), default="")
    team_id: Mapped[int | None] = mapped_column(ForeignKey("teams.id"), nullable=True)
    os: Mapped[str] = mapped_column(String(100), default="Windows")
    agent_key_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)  # sha256 of agent key
    last_seen: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    current_app: Mapped[str] = mapped_column(String(300), default="")
    current_title: Mapped[str] = mapped_column(String(500), default="")
    idle_seconds: Mapped[int] = mapped_column(Integer, default=0)
    # screen recording (periodic screenshots) + live view
    recording_enabled: Mapped[bool] = mapped_column(Boolean, default=False)
    recording_interval: Mapped[int] = mapped_column(Integer, default=60)  # seconds between shots
    live_until: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)  # any viewer (wall)
    live_hq_until: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)  # single full view
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)
    company = relationship("Company", back_populates="devices")


class Activity(Base):
    """One time-slice of usage: which app / site was in focus and for how long."""
    __tablename__ = "activities"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    device_id: Mapped[int] = mapped_column(ForeignKey("devices.id"), index=True)
    started_at: Mapped[datetime] = mapped_column(DateTime, index=True)
    seconds: Mapped[int] = mapped_column(Integer)
    app: Mapped[str] = mapped_column(String(300))
    title: Mapped[str] = mapped_column(String(500), default="")
    domain: Mapped[str] = mapped_column(String(300), default="")
    idle: Mapped[bool] = mapped_column(Boolean, default=False)


class Rule(Base):
    """Block rule for a website domain or an application exe."""
    __tablename__ = "rules"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    kind: Mapped[str] = mapped_column(String(10))  # "site" | "app"
    value: Mapped[str] = mapped_column(String(300))  # e.g. facebook.com | steam.exe
    device_id: Mapped[int | None] = mapped_column(ForeignKey("devices.id"), nullable=True)  # None = all


class Command(Base):
    """Remote action queued for a device; the agent polls and executes it."""
    __tablename__ = "commands"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    device_id: Mapped[int] = mapped_column(ForeignKey("devices.id"), index=True)
    action: Mapped[str] = mapped_column(String(20))  # lock|restart|shutdown|message|logoff
    payload: Mapped[str] = mapped_column(Text, default="")
    status: Mapped[str] = mapped_column(String(15), default="pending")  # pending|sent|done|failed
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)


class Alert(Base):
    __tablename__ = "alerts"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    device_id: Mapped[int] = mapped_column(ForeignKey("devices.id"))
    message: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now)


class Screenshot(Base):
    __tablename__ = "screenshots"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    device_id: Mapped[int] = mapped_column(ForeignKey("devices.id"), index=True)
    taken_at: Mapped[datetime] = mapped_column(DateTime, index=True, default=now)
    path: Mapped[str] = mapped_column(String(400))


class AuditLog(Base):
    """Who did what - every admin action (live view, lock, rule change...) is recorded."""
    __tablename__ = "audit_logs"
    id: Mapped[int] = mapped_column(primary_key=True)
    company_id: Mapped[int] = mapped_column(ForeignKey("companies.id"), index=True)
    user_name: Mapped[str] = mapped_column(String(200))
    action: Mapped[str] = mapped_column(String(100))
    target: Mapped[str] = mapped_column(String(300), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=now, index=True)
