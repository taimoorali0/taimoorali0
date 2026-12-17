# OfficeGuard

Laptop monitoring & control for companies: one SaaS server for many companies, a Windows
client app on each laptop, and a dashboard that works on desktop and phone (installable app).

```
officeguard/
├── server/          FastAPI + PostgreSQL API (multi-company)          → server/README section below
│   ├── app/core/        config, database, security, auth/roles
│   ├── app/routers/     auth · agent · devices (live/recordings/commands) · policies · org · analytics
│   ├── app/services/    productivity scoring · live frames · retention jobs
│   ├── migrations/      Alembic database migrations
│   └── tests/           53 API tests
├── agent/           Windows client app (officeguard.exe + OfficeGuard-Setup.exe)
│   ├── officeguard_agent/  activity · blocking · commands · screen · tray/badge · supervisor
│   ├── installer/          Inno Setup installer + scheduled task
│   └── tests/              20 tests incl. end-to-end with real screen capture + Windows install smoke test
├── dashboard/       Web + mobile app (PWA): HTML/CSS/JS, service worker, icons, Playwright E2E
├── deploy/          Ubuntu installer, backups, public access guide
├── docs/            QA test plan (every function + test case)
└── docker-compose.yml   cloud deployment with automatic HTTPS
```

## Features
- **Live screen** (single, full size, 1 frame/s) and **Live wall** (all screens, 1×–6× grid); ◀ ▶ through screens
- **Screen recording** (screenshot every 10 s–5 min), day timeline player, auto-delete after N days
- **Activity**: apps & websites used, active vs idle, productivity score, activity by hour, people ranking
- **Blocking**: websites (all browsers, incl. www/m. sub-domains) and apps (.exe), presets, per-device rules
- **Remote control**: lock, restart, shut down, sign out, on-screen message; history with status
- **Warn first, then block**: per rule choose *Block*, *Warn then block* (1–5 warnings) or *Alert only*.
  The employee gets a warning pop-up; next time the site is blocked **on that computer only** and the admin
  is alerted. Only an admin can unblock it or allow it for one person (30 min … always)
- **Access requests**: employees click *Request access* with a reason; admins approve/deny from the bell
- **Notifications everywhere**: live pop-ups + bell notification center in the dashboard, phone/desktop
  notifications (PWA), app badge, and modern pop-ups on the laptops (warning, blocked, approved, admin message)
- **Alerts**: info / warning / critical levels, blocked-site attempts, blocked apps closed
- **Roles**: Owner · Admin · Manager (own team only) · Viewer (read-only); **Teams**; invites with forced password change
- **Audit log** of every sensitive action (who watched which screen, who locked which laptop…)
- **SaaS**: unlimited companies, fully isolated; plans with device limits
- **Transparency**: employees see a notice, a tray icon, and a LIVE badge while their screen is viewed
- **Look**: 2027 black + green/yellow design, glass cards, dark by default (light theme available)

## Download button for the laptop app
Copy `OfficeGuard-Setup.exe` to your home folder on the Ubuntu server, e.g. from a Windows PC:
`scp -P 2222 %USERPROFILE%\Downloads\OfficeGuard-Setup.exe <user>@<server-ip>:~` — then run
`sudo bash deploy/install_ubuntu.sh` again. Settings → **Download installer** (and a link on the sign-in page)
then downloads it straight from your server: `http://<server>/download/OfficeGuard-Setup.exe`.

## Security
bcrypt passwords + policy · brute-force lockout · 24 h sessions, revoked on password/role change ·
device keys stored only as SHA-256 · strict security headers (CSP, HSTS, no framing) · input validation on
every field · per-company isolation tested on every endpoint · agent runs as SYSTEM (employees can't close it) ·
data folder locked to SYSTEM/Admins · firewall, fail2ban, auto security updates, sandboxed service on Ubuntu.

## Install the server
**Ubuntu laptop/server (office network or public):**
```bash
git clone https://github.com/taimoorali0/taimoorali0.git && cd taimoorali0/officeguard
sudo bash deploy/install_ubuntu.sh
```
Installs PostgreSQL, Nginx, firewall, runs migrations, starts on boot, daily backups. For access from
anywhere see [deploy/PUBLIC_ACCESS.md](deploy/PUBLIC_ACCESS.md) (Cloudflare Tunnel = free HTTPS).

**Cloud VPS with Docker (automatic HTTPS):**
```bash
cp .env.example .env    # set DOMAIN, DB_PASSWORD, JWT_SECRET
docker compose up -d
```

## Install on Windows laptops
Download **OfficeGuard-Setup.exe** (built automatically by GitHub Actions → *Artifacts*, or run
`agent/build_windows.ps1` on Windows). Run it as administrator and paste the server address and enrollment
token from *Dashboard → Settings*. Mass deployment:
```
OfficeGuard-Setup.exe /VERYSILENT /SERVER=https://og.company.com /TOKEN=<token>
```
How it runs: a scheduled task starts `officeguard.exe supervisor` as SYSTEM at boot; it launches the agent on
the logged-in user's desktop (as SYSTEM, so a normal employee cannot close it) and restarts it if needed.
`officeguard.exe check` tests the server connection and screen capture (log in `C:\ProgramData\OfficeGuard\logs`).

## Mobile app
Open the dashboard on Android/iPhone → *Add to Home screen* (Chrome: *Install app*). It runs full-screen with
its own icon, bottom tab bar, and opens instantly (service worker).

## Development & tests
```bash
cd server && pip install -r requirements-dev.txt && uvicorn app.main:app --reload    # http://localhost:8000
pytest -q                                   # server
cd ../agent && xvfb-run -a pytest -q        # agent (on Windows: pytest -q)
cd ../dashboard/tests && node e2e.mjs       # dashboard in a real browser
```
Full test plan: [docs/QA_TEST_PLAN.md](docs/QA_TEST_PLAN.md). CI: `.github/workflows/officeguard.yml`.

## Use responsibly
Only on company-owned devices, with employees informed in writing according to local law.
