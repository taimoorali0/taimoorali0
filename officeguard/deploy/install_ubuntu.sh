#!/usr/bin/env bash
# OfficeGuard server installer for Ubuntu 22.04 / 24.04 (server or laptop).
# Usage:  sudo bash deploy/install_ubuntu.sh
#         sudo OG_DOMAIN=og.yourcompany.com bash deploy/install_ubuntu.sh   (serve on a domain name)
#         sudo OG_HTTP_PORT=8080 bash deploy/install_ubuntu.sh             (choose the dashboard port)
# Re-running is safe: it updates the code and keeps your database and settings.
# Shares the server nicely: if other websites already use Nginx / port 80, OfficeGuard
# takes a free port (or your domain) and does not touch their settings or the firewall policy.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
SRC="$(cd "$(dirname "$0")/.." && pwd)"
cd /   # so "sudo -u postgres ..." never complains about your home folder
APP=/opt/officeguard
ENVF=/etc/officeguard.env
PORTSF=/etc/officeguard.ports   # remembers the ports chosen on the first install

echo "==> Installing packages (Python, PostgreSQL, Nginx, firewall, auto security updates)"
apt-get update -q
DEBIAN_FRONTEND=noninteractive apt-get install -y -q python3 python3-venv python3-pip postgresql nginx \
  ufw fail2ban unattended-upgrades openssl

echo "==> Choosing ports"
port_busy() { ss -ltnH "( sport = :$1 )" 2>/dev/null | grep -q .; }
# other websites in Nginx (ours and Ubuntu's stock "Welcome to nginx" page don't count)
other_sites() { ls /etc/nginx/sites-enabled/* /etc/nginx/conf.d/*.conf 2>/dev/null | grep -v -e '/officeguard$' -e '/sites-enabled/default$' || true; }
nginx_uses() {  # does another Nginx site (not ours) listen on this port?
  local f; f="$(other_sites)"; [ -n "$f" ] || return 1
  grep -sqE "^\s*listen\s+([^;]*:)?$1([ ;]|$)" $f
}
APP_PORT=""; HTTP_PORT=""; DOMAIN=""
[ -f "$PORTSF" ] && . "$PORTSF"
systemctl stop officeguard 2>/dev/null || true
if [ -z "$APP_PORT" ]; then
  APP_PORT=8000; while port_busy "$APP_PORT"; do APP_PORT=$((APP_PORT + 1)); done
fi
DOMAIN="${OG_DOMAIN:-$DOMAIN}"
if [ -n "${OG_HTTP_PORT:-}" ]; then HTTP_PORT="$OG_HTTP_PORT"
elif [ -n "$DOMAIN" ]; then HTTP_PORT=80
elif [ -z "$HTTP_PORT" ]; then
  HTTP_PORT=80
  # another website already owns port 80 -> use a free port instead of fighting over it
  if nginx_uses 80 || ss -ltnpH "( sport = :80 )" 2>/dev/null | grep -v '"nginx"' | grep -q .; then
    for p in 8080 8088 8090 8888 9080 9090; do
      if ! port_busy "$p" && ! nginx_uses "$p"; then HTTP_PORT=$p; break; fi
    done
    [ "$HTTP_PORT" = 80 ] && { echo "No free port found. Run again with OG_HTTP_PORT=<port>"; exit 1; }
  fi
fi
SHARED=0
other_sites | grep -q . && SHARED=1
printf 'APP_PORT=%s\nHTTP_PORT=%s\nDOMAIN=%s\n' "$APP_PORT" "$HTTP_PORT" "$DOMAIN" > "$PORTSF"
echo "    app port $APP_PORT (internal), dashboard port $HTTP_PORT${DOMAIN:+, domain $DOMAIN}"

echo "==> Copying app to $APP"
id officeguard >/dev/null 2>&1 || useradd --system --home "$APP" --shell /usr/sbin/nologin officeguard
mkdir -p "$APP" "$APP/data"
rm -rf "$APP/server" "$APP/dashboard"
cp -r "$SRC/server" "$SRC/dashboard" "$SRC/deploy" "$APP/"
rm -rf "$APP/server/tests" "$APP/dashboard/tests"
python3 -m venv "$APP/venv"
"$APP/venv/bin/pip" install -q --upgrade pip
"$APP/venv/bin/pip" install -q -r "$APP/server/requirements.txt"

if [ ! -f "$ENVF" ]; then
  echo "==> Creating PostgreSQL database and secrets"
  systemctl enable -q --now postgresql
  DBPASS="$(openssl rand -hex 24)"
  sudo -u postgres psql -qtc "SELECT 1 FROM pg_roles WHERE rolname='officeguard'" | grep -q 1 \
    || sudo -u postgres psql -qc "CREATE ROLE officeguard LOGIN"
  sudo -u postgres psql -qc "ALTER ROLE officeguard PASSWORD '$DBPASS'"
  sudo -u postgres psql -qtc "SELECT 1 FROM pg_database WHERE datname='officeguard'" | grep -q 1 \
    || sudo -u postgres psql -qc "CREATE DATABASE officeguard OWNER officeguard ENCODING 'UTF8'"
  cat > "$ENVF" <<CONF
OG_ENV=production
DATABASE_URL=postgresql+psycopg://officeguard:$DBPASS@127.0.0.1/officeguard
JWT_SECRET=$(openssl rand -hex 32)
DATA_DIR=$APP/data
CONF
  chmod 600 "$ENVF"
fi
echo "==> Applying database migrations"
set -a; . "$ENVF"; set +a
(cd "$APP/server" && "$APP/venv/bin/alembic" upgrade head)

echo "==> Laptop installer (Download button in the dashboard)"
mkdir -p "$APP/data/downloads"
UHOME="$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)"
EXE="${OG_INSTALLER:-$(ls -t "$SRC"/OfficeGuard-Setup*.exe "$UHOME"/OfficeGuard-Setup*.exe \
       "$UHOME"/Downloads/OfficeGuard-Setup*.exe 2>/dev/null | head -1 || true)}"
if [ -n "$EXE" ] && [ -f "$EXE" ] && [ "$(head -c2 "$EXE")" = "MZ" ]; then
  install -m 644 "$EXE" "$APP/data/downloads/OfficeGuard-Setup.exe"
  echo "    using $EXE"
elif [ -f "$APP/data/downloads/OfficeGuard-Setup.exe" ]; then
  echo "    keeping the installer already on the server"
else
  echo "    not found: copy OfficeGuard-Setup.exe to your home folder and run this again"
fi

chown -R root:root "$APP"; chown -R officeguard:officeguard "$APP/data"; chmod 750 "$APP/data"

echo "==> Creating service (auto-starts on boot)"
cat > /etc/systemd/system/officeguard.service <<UNIT
[Unit]
Description=OfficeGuard server
After=network-online.target postgresql.service
Wants=network-online.target

[Service]
User=officeguard
EnvironmentFile=$ENVF
WorkingDirectory=$APP/server
# one worker: live screen frames are kept in memory
ExecStart=$APP/venv/bin/uvicorn app.main:app --host 127.0.0.1 --port $APP_PORT --workers 1 --proxy-headers
Restart=always
RestartSec=3
# sandboxing
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=$APP/data
ProtectKernelTunables=true
ProtectControlGroups=true
RestrictSUIDSGID=true

[Install]
WantedBy=multi-user.target
UNIT

if [ -n "$DOMAIN" ]; then LISTEN="listen $HTTP_PORT;"; NAME="$DOMAIN"
elif [ "$HTTP_PORT" = 80 ]; then LISTEN="listen 80 default_server;"; NAME="_"
else LISTEN="listen $HTTP_PORT;"; NAME="_"; fi
echo "==> Configuring Nginx on port $HTTP_PORT"
cat > /etc/nginx/sites-available/officeguard <<NGX
limit_req_zone \$binary_remote_addr zone=og_auth:10m rate=10r/m;
server {
    $LISTEN
    server_name $NAME;
    server_tokens off;
    location /api/auth/ {
        limit_req zone=og_auth burst=10 nodelay;
        proxy_pass http://127.0.0.1:$APP_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
    client_max_body_size 5m;          # screenshots
    location / {
        proxy_pass http://127.0.0.1:$APP_PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 60s;
    }
}
NGX
ln -sf /etc/nginx/sites-available/officeguard /etc/nginx/sites-enabled/officeguard
# the stock "Welcome to nginx" page would clash with us on port 80
[ "$LISTEN" = "listen 80 default_server;" ] && rm -f /etc/nginx/sites-enabled/default
if ! nginx -t -q; then
  rm -f /etc/nginx/sites-enabled/officeguard   # never leave other websites with a broken Nginx
  echo "Nginx rejected the configuration (see above). Your other websites were not changed."
  echo "Try again with a different port:  sudo OG_HTTP_PORT=8090 bash deploy/install_ubuntu.sh"
  exit 1
fi

# keep a laptop server running with the lid closed
if grep -q "^#\?HandleLidSwitch=" /etc/systemd/logind.conf; then
  sed -i 's/^#\?HandleLidSwitch=.*/HandleLidSwitch=ignore/; s/^#\?HandleLidSwitchExternalPower=.*/HandleLidSwitchExternalPower=ignore/' /etc/systemd/logind.conf
fi
systemctl mask -q sleep.target suspend.target hibernate.target hybrid-sleep.target || true

echo "==> Firewall"
ufw allow OpenSSH >/dev/null; ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null
ufw allow "$HTTP_PORT/tcp" >/dev/null
if ufw status | grep -q "Status: active"; then
  echo "    firewall already on: opened port $HTTP_PORT"
elif [ "$SHARED" = 1 ]; then
  echo "    other websites run on this server, so the firewall was NOT switched on (it could block them)."
  echo "    rules are ready; switch it on yourself after checking their ports:  sudo ufw enable"
else
  ufw default deny incoming >/dev/null; ufw --force enable >/dev/null
  echo "    firewall on: only SSH, HTTP, HTTPS and port $HTTP_PORT allowed"
fi
systemctl enable -q --now fail2ban            # blocks SSH brute force
dpkg-reconfigure -f noninteractive unattended-upgrades   # automatic security updates

echo "30 2 * * * root bash $APP/deploy/backup.sh >/dev/null 2>&1" > /etc/cron.d/officeguard-backup

systemctl daemon-reload
systemctl enable -q --now postgresql nginx officeguard
systemctl restart officeguard
systemctl reload nginx   # reload, not restart: other websites keep running
sleep 3
systemctl is-active --quiet officeguard && echo "==> Service running" || { journalctl -u officeguard -n 30 --no-pager; exit 1; }

IP=$(hostname -I | awk '{print $1}')
if [ -n "$DOMAIN" ]; then URL="http://$DOMAIN"; [ "$HTTP_PORT" = 80 ] || URL="$URL:$HTTP_PORT"
elif [ "$HTTP_PORT" = 80 ]; then URL="http://$IP"; else URL="http://$IP:$HTTP_PORT"; fi
cat <<DONE

 OfficeGuard is installed and starts automatically on boot.

   Dashboard:                 $URL
   Server address for laptops: $URL

 Tip: give this laptop a fixed IP in your router (DHCP reservation) so the address never changes.
 Public access from anywhere:  see deploy/PUBLIC_ACCESS.md
 Logs:     journalctl -u officeguard -f
 Backups:  daily at 02:30 to /var/backups/officeguard (kept 14 days)
DONE
