"""All configuration comes from environment variables (see .env.example)."""
import os
from dataclasses import dataclass, field
from pathlib import Path


def _int(name: str, default: int) -> int:
    return int(os.getenv(name, str(default)))


@dataclass(frozen=True)
class Settings:
    env: str = field(default_factory=lambda: os.getenv("OG_ENV", "development"))
    database_url: str = field(default_factory=lambda: os.getenv("DATABASE_URL", "sqlite:///./officeguard.db"))
    jwt_secret: str = field(default_factory=lambda: os.getenv("JWT_SECRET", ""))
    token_hours: int = field(default_factory=lambda: _int("TOKEN_HOURS", 24))
    data_dir: Path = field(default_factory=lambda: Path(os.getenv("DATA_DIR", "./data")).resolve())
    cors_origins: tuple = field(default_factory=lambda: tuple(o for o in os.getenv("CORS_ORIGINS", "").split(",") if o))
    dashboard_dir: Path = field(default_factory=lambda: Path(os.getenv(
        "DASHBOARD_DIR", Path(__file__).resolve().parents[3] / "dashboard")))
    live_seconds: int = field(default_factory=lambda: _int("LIVE_SECONDS", 20))
    max_upload_bytes: int = field(default_factory=lambda: _int("MAX_UPLOAD_MB", 3) * 1024 * 1024)
    command_ttl_minutes: int = field(default_factory=lambda: _int("COMMAND_TTL_MINUTES", 10))
    activity_retention_days: int = field(default_factory=lambda: _int("ACTIVITY_RETENTION_DAYS", 180))
    online_window_seconds: int = 90
    run_background_jobs: bool = field(default_factory=lambda: os.getenv("OG_BACKGROUND_JOBS", "1") == "1")

    @property
    def production(self) -> bool:
        return self.env == "production"

    def secret(self) -> str:
        if self.jwt_secret:
            if self.production and len(self.jwt_secret) < 32:
                raise RuntimeError("JWT_SECRET must be at least 32 characters in production")
            return self.jwt_secret
        if self.production:
            raise RuntimeError("JWT_SECRET must be set in production")
        return "dev-only-secret-do-not-use-in-production-0000"


settings = Settings()

PLANS = {"free": 5, "pro": 50, "business": 250, "enterprise": 100000}
ROLES = ("owner", "admin", "manager", "viewer")
CAN_CONTROL = frozenset({"owner", "admin", "manager"})
CAN_ADMIN = frozenset({"owner", "admin"})
COMMAND_ACTIONS = frozenset({"lock", "restart", "shutdown", "logoff", "message"})
