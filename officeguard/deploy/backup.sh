#!/usr/bin/env bash
# Daily backup of database + recordings (installed as a cron job by install_ubuntu.sh).
set -euo pipefail
OUT=/var/backups/officeguard; mkdir -p "$OUT"; D=$(date +%F)
mysqldump --single-transaction officeguard | gzip > "$OUT/db-$D.sql.gz"
tar -czf "$OUT/data-$D.tar.gz" -C /opt/officeguard data
find "$OUT" -type f -mtime +14 -delete   # keep 14 days
echo "Backup saved to $OUT"
