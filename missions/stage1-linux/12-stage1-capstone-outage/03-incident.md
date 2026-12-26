# Stage 4 · On-Call Incident Ticket (Stage 1 Boss Fight)

> **Severity:** SEV-1 (Complete Multi-Layer Portal Outage + Security & Monitoring Failures)  
> **Service:** Production Release Portal (`lt-cap-inc` on Nginx port `8089`)  
> **Safety:** NEVER touch host `/dev/vda`, `/etc/fstab`, host SSH port `22`, or disable SELinux / `firewalld`.

## Observable Symptoms

After an unplanned power event and a rushed midnight recovery attempt, the entire `lt-cap-inc` portal stack is broken across multiple layers:

1. **Portal unreachable on port `8089`:** Requests to `http://127.0.0.1:8089/` and `http://127.0.0.1:8089/api/catalog` fail, and `nginx.service` will not come up cleanly with the portal config active.
2. **Backend API down:** `lt-cap-inc-api.service` (expected on `127.0.0.1:18081`) is failing to start.
3. **Application data missing:** `/srv/lt_cap_inc/data` is empty (the catalog file `release-catalog.json` is not visible on disk, though its LVM volume group `vg_ltcap_inc` still exists on the host).
4. **Firewall audit alert:** External access to `8089/tcp` is blocked, while a security scan flagged an internal backend port exposed in `firewalld`.
5. **Broken monitoring script:** `/srv/lt_cap_inc/bin/inc-healthcheck.sh` keeps reporting **OK (exit 0)** even while the portal is completely down, failed a host file-permission scan, and is leaving temporary directories under `/var/tmp/lt_cap_inc_tmp.*`.

## Environment Scope

- Storage / LVM: VG `vg_ltcap_inc`, LV `lv_ltcap_inc` (backed by `/var/tmp/lt_cap_inc_pv.img`), mountpoint `/srv/lt_cap_inc/data`
- Backend unit & user: `lt-cap-inc-api.service` running as `lt_cap_inc_svc` on `127.0.0.1:18081` (script under `/srv/lt_cap_inc/bin/`)
- Nginx config & static root: `/etc/nginx/conf.d/lt-cap-inc.conf` (port `8089`), static root `/srv/lt_cap_inc/www/`
- Firewalld: allow `8089/tcp` permanently + runtime; close any exposed internal backend port (`18081/tcp`)
- Ops healthcheck script & report: `/srv/lt_cap_inc/bin/inc-healthcheck.sh` -> `/srv/lt_cap_inc/reports/health-status.txt`

## Acceptance Criteria

Restore every layer cleanly from bottom to top so that:

1. **Host & Security Posture:** SELinux remains **`Enforcing`**, `firewalld` remains **`active`**, and `/etc/fstab` has no `lt_cap` entries.
2. **Storage Restored:** `vg_ltcap_inc/lv_ltcap_inc` is active and mounted at `/srv/lt_cap_inc/data` with original `release-catalog.json` intact (`lt-cap-inc-v2-verified`).
3. **Backend Restored:** `lt-cap-inc-api.service` is `active` and `enabled`, running as `lt_cap_inc_svc`, returning HTTP `200` with `lt-cap-inc-v2-verified` at `http://127.0.0.1:18081/api/catalog`.
4. **Nginx + SELinux Restored:** `nginx.service` is `active`, `http://127.0.0.1:8089/` returns HTTP `200` (static banner), and `http://127.0.0.1:8089/api/catalog` returns HTTP `200` with `lt-cap-inc-v2-verified`.
5. **Firewalld Hardened:** `8089/tcp` is allowed permanently and at runtime; `18081/tcp` is **not** exposed.
6. **Healthcheck Script Repaired & Verified:** `/srv/lt_cap_inc/bin/inc-healthcheck.sh` passes `bash -n`, is `0755` (not world-writable), uses `set -euo pipefail` + `EXIT` trap, cleans all `/var/tmp/lt_cap_inc_tmp.*` leaks, fails **non-zero** when passed an unreachable URL (`$1`), and writes a valid live `OK` entry with the exact `catalog_sha256` to `/srv/lt_cap_inc/reports/health-status.txt`.
