"""Request bodies with validation (length limits, allowed values)."""
import re
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, field_validator

from .core.db import to_naive_utc

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$")
Role = Literal["owner", "admin", "manager", "viewer"]


def _email(v: str) -> str:
    v = v.strip().lower()
    if not EMAIL_RE.match(v) or len(v) > 200:
        raise ValueError("Enter a valid email address")
    return v


class SignupIn(BaseModel):
    company: str = Field(min_length=1, max_length=200)
    name: str = Field(min_length=1, max_length=200)
    email: str
    password: str = Field(max_length=128)
    _e = field_validator("email")(_email)

    @field_validator("company", "name")
    @classmethod
    def _strip(cls, v):
        v = v.strip()
        if not v:
            raise ValueError("Required")
        return v


class TokenCheckIn(BaseModel):
    enroll_token: str = Field(max_length=100)


class EnrollIn(BaseModel):
    enroll_token: str = Field(max_length=100)
    hostname: str = Field(min_length=1, max_length=200)
    employee_name: str = Field(default="", max_length=200)
    os: str = Field(default="Windows", max_length=100)
    agent_version: str = Field(default="", max_length=30)


class ActivityItem(BaseModel):
    started_at: datetime
    seconds: int = Field(ge=0, le=86400)
    app: str = Field(max_length=300)
    title: str = Field(default="", max_length=2000)
    domain: str = Field(default="", max_length=300)
    idle: bool = False

    @field_validator("started_at")
    @classmethod
    def _utc(cls, v):
        return to_naive_utc(v)


class ViolationIn(BaseModel):
    rule_id: int


class AccessRequestIn(BaseModel):
    rule_id: int
    reason: str = Field(default="", max_length=500)


class HeartbeatIn(BaseModel):
    current_app: str = Field(default="", max_length=300)
    current_title: str = Field(default="", max_length=2000)
    idle_seconds: int = Field(default=0, ge=0)
    agent_version: str = Field(default="", max_length=30)
    activities: list[ActivityItem] = Field(default=[], max_length=5000)
    alerts: list[str] = Field(default=[], max_length=100)
    done_commands: list[int] = Field(default=[], max_length=100)
    violations: list[ViolationIn] = Field(default=[], max_length=100)
    access_requests: list[AccessRequestIn] = Field(default=[], max_length=20)


RuleMode = Literal["block", "warn", "alert"]


class RuleIn(BaseModel):
    kind: Literal["site", "app"]
    value: str = Field(min_length=1, max_length=300)
    device_id: int | None = None
    mode: RuleMode = "block"
    warn_limit: int = Field(default=1, ge=1, le=5)

    @field_validator("value")
    @classmethod
    def _norm(cls, v):
        v = v.strip().lower()
        for p in ("https://", "http://", "www."):
            v = v.removeprefix(p)
        v = v.split("/")[0].strip()
        if not v or not re.fullmatch(r"[a-z0-9._\-]+", v):
            raise ValueError("Enter a domain like facebook.com or an app like steam.exe")
        return v


class RulePatch(BaseModel):
    mode: RuleMode | None = None
    warn_limit: int | None = Field(default=None, ge=1, le=5)


class RestrictionAction(BaseModel):
    action: Literal["unblock", "allow", "revoke"]
    minutes: int | None = Field(default=None, ge=1, le=30 * 24 * 60)  # allow: None = always


class DecisionIn(BaseModel):
    approve: bool
    minutes: int | None = Field(default=None, ge=1, le=30 * 24 * 60)  # None = always


class CommandIn(BaseModel):
    action: Literal["lock", "restart", "shutdown", "logoff", "message"]
    payload: str = Field(default="", max_length=500)


class RecordingIn(BaseModel):
    enabled: bool
    interval: int = Field(default=60, ge=5, le=3600)


class InviteIn(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    email: str
    role: Role = "viewer"
    team_id: int | None = None
    _e = field_validator("email")(_email)


class UserPatch(BaseModel):
    role: Role | None = None
    team_id: int | None = None
    clear_team: bool = False


class TeamIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)


class DevicePatch(BaseModel):
    employee_name: str | None = Field(default=None, max_length=200)
    team_id: int | None = None
    clear_team: bool = False


class CompanyPatch(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=200)
    retention_days: int | None = Field(default=None, ge=1, le=365)


class PasswordIn(BaseModel):
    current: str = Field(max_length=128)
    new: str = Field(max_length=128)
