#!/usr/bin/env bash
# OfficeGuard server installer for Ubuntu 22.04 / 24.04 (server or laptop).
# Usage:  sudo bash deploy/install_ubuntu.sh
# Re-running is safe: it updates the code and keeps your database and settings.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Run with sudo"; exit 1; }
SRC="$(cd "$(dirname "$0")/.." && pwd)"
APP=/opt/officeguard
ENVF=/etc/officeguard.env
PORT=8000

echo "==> Installing packages (Python, MySQL, Nginx)"
apt-get update -q
apt-get install -y -q python3 python3-venv python3-pip mysql-server nginx

echo "==> Copying app to $APP"
id officeguard >/dev/null 2>&1 || useradd --system --home "$APP" --shell /usr/sbin/nologin officeguard
mkdir -p "$APP" "$APP/data"
cp -r "$SRC/server" "$SRC/dashboard" "$SRC/agent" "$SRC/deploy" "$APP/"
python3 -m venv "$APP/venv"
"$APP/venv/bin/pip" install -q --upgrade pip
"$APP/venv/bin/pip" install -q -r "$APP/server/requirements.txt"

if [ ! -f "$ENVF" ]; then
  echo "==> Creating MySQL database and secrets"
  DBPASS="$(openssl rand -hex 16)"
  mysql -e "CREATE DATABASE IF NOT EXISTS officeguard CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
  mysql -e "CREATE USER IF NOT EXISTS 'officeguard'@'localhost' IDENTIFIED BY '$DBPASS';"
  mysql -e "ALTER USER 'officeguard'@'localhost' IDENTIFIED BY '$DBPASS'; GRANT ALL ON officeguard.* TO 'officeguard'@'localhost'; FLUSH PRIVILEGES;"
  cat > "$ENVF" <<CONF
DATABASE_URL=mysql+pymysql://officeguard:$DBPASS@localhost/officeguard?charset=utf8mb4
JWT_SECRET=$(openssl rand -hex 32)
DATA_DIR=$APP/data
CONF
  chmod 600 "$ENVF"
fi
chown -R officeguard:officeguard "$APP"

echo "==> Creating service (auto-starts on boot)"
cat > /etc/systemd/system/officeguard.service <<UNIT
[Unit]
Description=OfficeGuard server
After=network-online.target mysql.service
Wants=network-online.target

[Service]
User=officeguard
EnvironmentFile=$ENVF
WorkingDirectory=$APP/server
# one worker: live screen frames are kept in memory
ExecStart=$APP/venv/bin/uvicorn app.main:app --host 127.0.0.1 --port $PORT --workers 1 --proxy-headers
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
UNIT

echo "==> Configuring Nginx on port 80"
cat > /etc/nginx/sites-available/officeguard <<NGX
server {
    listen 80 default_server;
    server_name _;
    client_max_body_size 5m;          # screenshots
    location / {
        proxy_pass http://127.0.0.1:$PORT;
        proxy_set_header Host \$host;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 60s;
    }
}
NGX
ln -sf /etc/nginx/sites-available/officeguard /etc/nginx/sites-enabled/officeguard
rm -f /etc/nginx/sites-enabled/default
nginx -t -q

# keep a laptop server running with the lid closed
if grep -q "^#\?HandleLidSwitch=" /etc/systemd/logind.conf; then
  sed -i 's/^#\?HandleLidSwitch=.*/HandleLidSwitch=ignore/; s/^#\?HandleLidSwitchExternalPower=.*/HandleLidSwitchExternalPower=ignore/' /etc/systemd/logind.conf
fi
systemctl mask -q sleep.target suspend.target hibernate.target hybrid-sleep.target || true

# firewall (only if ufw is active)
if command -v ufw >/dev/null && ufw status | grep -q active; then ufw allow 80/tcp; ufw allow 443/tcp; fi

echo "30 2 * * * root bash $APP/deploy/backup.sh >/dev/null 2>&1" > /etc/cron.d/officeguard-backup

systemctl daemon-reload
systemctl enable -q --now mysql nginx officeguard
systemctl restart officeguard nginx
sleep 3
systemctl is-active --quiet officeguard && echo "==> Service running" || { journalctl -u officeguard -n 30 --no-pager; exit 1; }

IP=$(hostname -I | awk '{print $1}')
cat <<DONE

 OfficeGuard is installed and starts automatically on boot.

   Dashboard (office network):  http://$IP
   Laptop agent config.json:    "server": "http://$IP"

 Tip: give this laptop a fixed IP in your router (DHCP reservation) so the address never changes.
 Public access from anywhere:  see deploy/PUBLIC_ACCESS.md
 Logs:     journalctl -u officeguard -f
 Backups:  daily at 02:30 to /var/backups/officeguard (kept 14 days)
DONE
