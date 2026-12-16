# OfficeGuard — QA Test Plan & Test Cases

All automated tests run with one command each (see bottom) and on every push in
GitHub Actions (`.github/workflows/officeguard.yml`) on **Linux + PostgreSQL** and **real Windows**.

| Suite | Where | What it covers |
|---|---|---|
| Server API (`server/tests`, pytest) | Linux (SQLite + PostgreSQL), Windows | every API endpoint, roles, tenant isolation, security, retention |
| Agent (`agent/tests`, pytest) | Linux (Xvfb), Windows | activity tracking, website/app blocking, commands, offline buffer, screen worker |
| Agent ↔ Server E2E (`agent/tests/test_e2e.py`) | Linux (Xvfb), Windows | real server + real agent + **real screen capture** |
| Dashboard E2E (`dashboard/tests/e2e.mjs`, Playwright) | Linux | every page clicked through as owner / manager / viewer, desktop + phone |
| Windows installer smoke (`agent/tests/windows_smoke.py`) | Windows runner | silent install → enrolls → **live frame from real Windows desktop** → command → block → uninstall |
| Migrations (`alembic upgrade head && alembic check`) | PostgreSQL | schema created by migrations equals the models |
| Docker | Linux | image builds, migrates an empty DB, serves |

## Test cases

### 1. Accounts & sign-in
| ID | Case | Expected | Test |
|---|---|---|---|
| A1 | Sign up company | owner created, free plan, 5 devices, enrollment token | `test_signup_creates_owner_and_company` |
| A2 | Invalid email / blank company / weak password (`12345678`, `abcdefgh`, short) | 400/422 with readable message | `test_signup_validation` |
| A3 | Duplicate email | 400 | `test_duplicate_email_rejected` |
| A4 | Login right / wrong password / unknown user / upper-case email | 200 / 401 / 401 / 200 | `test_login_success_and_failure` |
| A5 | 10 wrong passwords | 9th+ blocked (429), even with correct password | `test_login_bruteforce_lockout` |
| A6 | API without / with bad token | 401 | `test_protected_routes_need_token` |
| A7 | Change password | other sessions signed out, new token works | `test_password_change_revokes_other_sessions` |
| A8 | Wrong current / weak new password | 400 | `test_password_change_validation` |
| A9 | Sign out everywhere | token stops working | `test_logout_all` |
| A10 | Invited user first sign-in | forced to choose own password | `test_invite_user_must_change_password`, dashboard E2E |

### 2. Windows agent ↔ server
| ID | Case | Expected | Test |
|---|---|---|---|
| G1 | Enroll with wrong token | 401 | `test_enroll_requires_valid_token` |
| G2 | Enroll + heartbeat | device online with app, title, name, agent version | `test_enroll_and_heartbeat` |
| G3 | Missing / wrong agent key; key storage | 422 / 401; only SHA-256 stored | `test_agent_key_required_and_hashed` |
| G4 | Reinstall on same PC | same device, history kept, old key revoked | `test_reenroll_rotates_key_and_keeps_device` |
| G5 | 6th device on free plan | 402 | `test_device_limit` |
| G6 | Agent sends local time (UTC+5) | stored as correct UTC | `test_activity_timezone_normalised` |
| G7 | Negative durations | 422 | `test_heartbeat_validation` |
| G8 | Same alert 5× | stored once | `test_alerts_deduplicated` |
| G9 | Server offline | activity buffered on disk, delivered later, nothing lost | `test_offline_buffering_then_delivery` |
| G10 | Device deleted in dashboard | agent re-enrolls automatically | `test_auth_error_triggers_reenroll` |
| G11 | Agent starts | fetches block list before tracking | `test_e2e::test_full_flow` |

### 3. Activity tracking (agent)
| ID | Case | Expected | Test |
|---|---|---|---|
| T1 | Website from browser title (Chrome, Edge, Firefox, Brave; "YouTube", "Home / X", domain in title) | correct domain; non-browsers ignored | `test_domain_from_titles` |
| T2 | Same window over time / switch / idle | merged, split, idle flagged | `test_tracker_merges_and_splits` |
| T3 | Very long session | split into ≤10 min segments | `test_tracker_caps_segment_length` |
| T4 | Huge window title | truncated to 500 chars | `test_segment_json_truncates_title` |

### 4. Website & app blocking
| ID | Case | Expected | Test |
|---|---|---|---|
| B1 | Add `https://www.Facebook.com/home` | normalised to `facebook.com`; no duplicates; agent receives it | `test_rules_crud_and_normalisation` |
| B2 | Invalid rule (no dot, not .exe, spaces, wrong kind) | rejected | `test_rule_validation` |
| B3 | Rule for one device only | only that device blocks | `test_device_specific_rule` |
| B4 | hosts file: add / update / remove block | user's own entries untouched; www/m. sub-domains blocked | `test_render_hosts_adds_and_removes_block`, `test_apply_site_blocks_on_file` |
| B5 | No admin rights | reported, no crash | `test_apply_site_blocks_permission_denied` |
| B6 | Blocked app running | killed; system processes never killed | `test_kill_blocked_apps`, `test_protected_processes_never_killed` |
| B7 | Visit blocked site | alert in dashboard | `test_sync_sends_activity_and_alerts`, E2E |
| B8 | Unblock | hosts entry removed on laptop | `test_e2e::test_full_flow`, Windows smoke |
| B9 | Uninstall | hosts cleaned, task removed | Windows smoke |

### 5. Remote control
| ID | Case | Expected | Test |
|---|---|---|---|
| C1 | Lock, restart, shutdown, logoff, message | delivered once in order, reported done, history shows who sent | `test_commands_flow` |
| C2 | Unknown action / empty message / other device | 422 / 400 / 404 | `test_command_validation` |
| C3 | Shutdown queued while laptop off for 3h | **not** executed later; marked expired | `test_stale_commands_not_delivered` |
| C4 | Agent dispatch | correct Windows command per action | `test_run_command_dispatch` |
| C5 | Message on real Windows | delivered & done | Windows smoke |

### 6. Live screen & recordings
| ID | Case | Expected | Test |
|---|---|---|---|
| S1 | Single live view | agent switches to 1280px every 1s; frame visible in dashboard | `test_screen_status_and_live_frame`, `test_screen_worker_modes` |
| S2 | Live wall | only online devices, small 640px every 3s, team filter, audited once | `test_live_wall`, `test_live_wall_team_filter` |
| S3 | Non-JPEG / > 3 MB upload | 400 | `test_rejects_non_jpeg_and_oversize` |
| S4 | Recording off | uploads refused; on → saved, listed, viewable | `test_screenshot_only_when_recording` |
| S5 | Recordings by local day (Pakistan UTC+5) | correct day | `test_screenshots_local_day_filter` |
| S6 | Interval below 5s | 422 | `test_recording_validation` |
| S7 | Real screen capture | JPEG produced from a real desktop | `test_e2e` (Xvfb), Windows smoke (real Windows) |
| S8 | Employee transparency | red "screen is being viewed" badge while live | manual (see below) |

### 7. Roles & multi-company security
| ID | Case | Expected | Test |
|---|---|---|---|
| R1 | Manager | only own team's devices, can view/control/live; cannot see other team | `test_manager_scoped_to_team` |
| R2 | Manager admin actions | rules, users, teams, audit, settings, delete, recording → 403; no enroll token | `test_manager_cannot_administer` |
| R3 | Manager opens other team's screenshot by id | 404 | `test_manager_cannot_see_other_team_screenshots` |
| R4 | Viewer | reports only; commands, live, wall, recordings, rules → 403 | `test_viewer_read_only` |
| R5 | Viewer assigned to team | team only | `test_viewer_with_team_scoped` |
| R6 | **Another company** tries every id-based URL | 404/400, sees nothing | `test_tenant_isolation` |
| R7 | Admin vs owner | admin cannot create/modify/remove owners; nobody changes own role/deletes self | `test_user_management_rules` |
| R8 | Role changed | user signed out to pick up new rights | `test_role_change_signs_user_out` |
| R9 | Password reset / delete user | old sessions end; deleted user cannot sign in | `test_reset_password_and_delete_user` |

### 8. Organisation, analytics, platform
| ID | Case | Expected | Test |
|---|---|---|---|
| O1 | Teams create / duplicate / delete | delete unassigns devices | `test_teams` |
| O2 | Company settings, retention range, rotate token | old token rejected, installed agents keep working | `test_company_settings_and_token_rotation` |
| O3 | Audit trail | commands, rules, signup recorded | `test_audit_log_records_actions` |
| O4 | Overview numbers | active/idle, productivity 75%, categories, hourly, top sites, people, alerts | `test_overview`, `test_overview_empty` |
| O5 | Device rename/team/delete | recordings deleted from disk, agent key revoked | `test_patch_and_delete_device` |
| P1 | Health check | `/api/health` OK | `test_health` |
| P2 | Security headers / HSTS on HTTPS | present | `test_security_headers` |
| P3 | Dashboard, manifest, service worker served | 200 | `test_dashboard_served` |
| P4 | Retention job | old screenshots (files too) and 180-day activity removed | `test_retention_cleanup` |
| P5 | Production without / short secret | refuses to start | `test_production_requires_secret` |

### 9. Dashboard (browser E2E)
Wrong password message · overview KPIs & chart · device search & team filter · device drawer & report ·
lock command + history · live screen + ◀ ▶ · recordings player · live wall (3 screens) · block site + preset +
agent receives rules · readable validation errors · teams · invite + one-time credentials · audit log ·
settings/installer token · Ctrl+K · light/dark · PWA manifest/icons/service worker · manager forced password
change + team-only view + no admin menus · viewer on iPhone: bottom nav, read-only · **no JavaScript errors**.

## Manual checks on a real office laptop (once, before go-live)
1. Install `OfficeGuard-Setup.exe` on a laptop with a **standard (non-admin) employee account**.
2. Employee sees the monitoring notice and tray icon. Employee tries to end `officeguard.exe` in Task Manager → **Access denied**.
3. Open live view → red badge appears on the laptop; close → badge disappears.
4. Block `facebook.com` → site stops loading within ~30 s (restart browser if it was already open).
5. Block `notepad.exe` → Notepad closes when opened; alert appears.
6. Send Message, Lock, Restart → each works; sign in as a different Windows user → agent follows the new session.
7. Unplug network for 10 minutes, reconnect → that time appears in the report (offline buffer).
8. Uninstall from *Apps & features* → hosts file clean, nothing left running.
9. Policies → add `youtube.com` as **Warn then block (1 warning)** → open YouTube on the laptop → dark warning
   pop-up "Warning 1 of 1", dashboard shows a yellow pop-up + bell badge. Open YouTube again → tab closes,
   red "Blocked" pop-up, critical alert on the dashboard. Other laptops can still open YouTube.
10. On the blocked pop-up click **Request access**, type a reason, send → the request appears in the bell and
    on Alerts. Approve for 1 hour → laptop shows a green "Access approved" pop-up and YouTube opens.
11. Device → *Website & app rules* → **Unblock** → strikes reset; **Remove exception** → blocked again next visit.
12. Send Message → modern card with an OK button in the bottom-right corner; it stays until OK is clicked.

### Automated tests for these features
| Area | Tests |
|---|---|
| Warn → block → unblock, per-person, limits 1–5, block/alert modes, allow expiry/always/revoke, approve/deny + notices, admin-only, tenant isolation, cleanup | `server/tests/test_restrictions.py` (11) |
| Visit counting, keep-going strikes, local block, search pages not counted, messages | `agent/tests/test_policy.py` (12) |
| Real agent ↔ real server: warn → block → request → approve | `agent/tests/test_e2e.py` |
| Dashboard: rule modes, warn-then-block flow, unblock for one person, approve from Alerts and from the bell, live pop-ups + badge | `dashboard/tests/e2e.mjs` (25) |

## How to run
```bash
cd server && pip install -r requirements-dev.txt && pytest -q                    # 65 tests
cd agent  && pip install -r requirements-dev.txt && xvfb-run -a pytest -q        # 32 tests (Windows: pytest -q)
cd dashboard/tests && npm i playwright && npx playwright install chromium && node e2e.mjs
```
