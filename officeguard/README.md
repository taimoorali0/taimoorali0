# OfficeGuard — Laptop Monitoring & Control (SaaS)

Multi-company (SaaS) system for monitoring and controlling **Windows** office laptops.
Works for your own office and for other companies (each company only sees its own data).

## Parts
| Folder | What |
|---|---|
| `server/` | FastAPI backend (multi-tenant, JWT auth, plans/device limits) |
| `agent/` | Windows agent installed on each laptop |
| `dashboard/` | Admin web panel (mobile responsive, installable as phone app / PWA) |

## Features (v1)
- Live status: online/offline, current app & window, idle time
- Activity reports: time per app and per website, active vs idle
- Website blocking (hosts file, all browsers) and app blocking (kills blocked .exe)
- Remote control: lock, restart, shutdown, logoff, on-screen message
- **Live screen view**: watch a laptop's screen in real time (~1 frame/sec). A red
  "Screen is being viewed" badge shows on the laptop while an admin watches.
- **Live wall**: all online screens at once (1×–6× grid, team filter, small frames every ~3s);
  click any screen for full-size single view, ◀ ▶ or arrow keys to go screen by screen.
- **Screen recording**: turn on per laptop, screenshot every 10s–5min, replay any day
  with a play/slider timeline. Auto-deleted after `retention_days` (default 7).
- Alerts: blocked site attempts, blocked apps closed
- SaaS: company signup, enrollment token per company, plan device limits (free = 5)
- Transparency: agent shows employees a notice that monitoring is active

## Security
- Passwords hashed with bcrypt; password policy (8+ chars, letters and numbers)
- Login brute-force protection (per IP and per account) + Nginx rate limit
- Sessions expire after 24h; changing password or role signs out all other sessions
- Device keys stored only as SHA-256 hashes
- Strict security headers (CSP, no framing, HSTS on HTTPS), API docs off in production
- Every company's data isolated; every sensitive action in the audit log
- Server: firewall (SSH/80/443 only), fail2ban, auto security updates, sandboxed systemd service
- Use HTTPS when public (see deploy/PUBLIC_ACCESS.md)

## Roles
| Role | Can do |
|---|---|
| **Owner** | Everything, incl. managing other owners |
| **Admin** | All devices, policies, users, teams, recordings settings, audit log |
| **Manager** | Only their team's devices: reports, live screen, recordings, lock/restart/message |
| **Viewer** | Read-only reports (their team if assigned, otherwise all) |

Every sensitive action (live view, remote commands, policy/role changes) is written to the **Audit log**.

## Dashboard (v2 design)
Sidebar app with dark/light mode, Overview analytics (online devices, active time, productivity
score, activity-by-hour chart, top apps/sites, people ranking), device drawer with controls,
Ctrl+K command palette, policy presets (social media / video / gaming), teams, user invites,
and a bottom tab bar on phones (installable as an app).

## Install on an Ubuntu server / laptop (production)
```bash
git clone <this repo> && cd <repo>/officeguard
sudo bash deploy/install_ubuntu.sh
```
Installs Python, **PostgreSQL**, Nginx, firewall (ufw), fail2ban and automatic security updates;
creates the database with random passwords, runs OfficeGuard as a sandboxed service that starts on
boot, disables sleep/lid-close suspend, and sets daily backups.
It prints the dashboard address, e.g. `http://192.168.1.10`. For access from anywhere see
[deploy/PUBLIC_ACCESS.md](deploy/PUBLIC_ACCESS.md).

## Run the server (development)
```bash
cd server
pip install -r requirements.txt
JWT_SECRET=some-long-secret uvicorn app.main:app --host 0.0.0.0 --port 8000
```
Open http://localhost:8000 → create company account. For production set
`DATABASE_URL=postgresql://...` (add `psycopg2-binary`) and serve over HTTPS.

## Install agent on a Windows laptop
1. Dashboard → **Setup** → copy the `config.json` shown.
2. Copy `agent/` folder to the laptop, save `config.json` inside it.
3. Right-click `install_windows.bat` → **Run as administrator**.

## Legal
Only use on company-owned devices, with written employee consent / policy.

## Roadmap
USB blocking, schedules (work hours), Stripe billing, teams & manager role,
native mobile app (React Native), Windows service + tamper protection, email/push alerts.
