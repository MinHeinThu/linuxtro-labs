#!/usr/bin/env bash
# Stage 4: Cold Incident — verified backup exists, live ledger wiped, timer syntax broken,
# backup script not executable, and isolated data.fstab malformed.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "${SCRIPT_DIR}/setup-build.sh"

# Create known-good verified backup BEFORE simulating disaster
tar -czpf /var/backups/lt_ledger/known-good.tar.gz -C /srv lt_ledger
sha256sum /var/backups/lt_ledger/known-good.tar.gz > /var/backups/lt_ledger/known-good.tar.gz.sha256

# Fault 1: Simulate accidental deletion/corruption of live ledger + loosened secret.key
rm -f /srv/lt_ledger/ledger.csv
chmod 0644 /srv/lt_ledger/secret.key

# Fault 2: Backup script present but missing execute permission (0644)
cat <<'BKEOF' > /opt/lt-backup/backup.sh
#!/usr/bin/env bash
set -euo pipefail
mkdir -p /var/backups/lt_ledger/mirror
tar -czpf /var/backups/lt_ledger/latest.tar.gz -C /srv lt_ledger
sha256sum /var/backups/lt_ledger/latest.tar.gz > /var/backups/lt_ledger/latest.tar.gz.sha256
rsync -a --delete /srv/lt_ledger/ /var/backups/lt_ledger/mirror/
BKEOF
chmod 0644 /opt/lt-backup/backup.sh

# Fault 3: Systemd service & timer with invalid OnCalendar syntax
cat <<'SVCEOF' > /etc/systemd/system/lt-backup.service
[Unit]
Description=Linuxtro Ledger Backup Oneshot

[Service]
Type=oneshot
ExecStart=/opt/lt-backup/backup.sh
SVCEOF

cat <<'TMREOF' > /etc/systemd/system/lt-backup.timer
[Unit]
Description=Linuxtro Nightly Ledger Backup Timer

[Timer]
OnCalendar=everynight
Persistent=true

[Install]
WantedBy=timers.target
TMREOF

# Fault 4: Malformed isolated fstab file (missing fields / bad fs type)
cat <<'FSTEOF' > /etc/lt-backup/data.fstab
tmpfs /var/tmp/lt_m05_mnt invalidfs defaults,noauto 0
FSTEOF

systemctl daemon-reload
systemctl disable lt-backup.timer >/dev/null 2>&1 || true
systemctl start lt-backup.timer >/dev/null 2>&1 || true
systemctl start lt-backup.service >/dev/null 2>&1 || true
