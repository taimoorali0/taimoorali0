#!/usr/bin/env bash
# Daily backup of database + recordings (installed as a cron job by install_ubuntu.sh).
set -euo pipefail
umask 077
OUT=/var/backups/officeguard; mkdir -p "$OUT"; chmod 700 "$OUT"; D=$(date +%F)
sudo -u postgres pg_dump -Fc officeguard > "$OUT/db-$D.dump"   # restore: pg_restore -d officeguard db-DATE.dump
tar -czf "$OUT/data-$D.tar.gz" -C /opt/officeguard data
find "$OUT" -type f -mtime +14 -delete   # keep 14 days
echo "Backup saved to $OUT"
