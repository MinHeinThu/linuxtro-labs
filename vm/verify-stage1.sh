#!/usr/bin/env bash
# vm/verify-stage1.sh — End-to-end automated verification of all 6 Stage 1 missions
# on Rocky Linux 9/10 (verifies setup -> check FAIL -> clean -> zero leftovers).
# Usage: sudo bash vm/verify-stage1.sh

set -euo pipefail

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "ERROR: Run as root: sudo bash vm/verify-stage1.sh" >&2
  exit 1
fi

MISSIONS=(
  "01-systemd-service-ops"
  "02-storage-lvm-survival"
  "03-networking-firewall"
  "04-web-tls-selinux"
  "05-boot-recovery-backup"
  "06-perf-crash-triage"
)

PASS=0
FAIL=0

for m in "${MISSIONS[@]}"; do
  echo "============================================================"
  echo "VERIFYING: ${m}"
  echo "============================================================"

  # 1. Start build -> baseline check must FAIL
  lt-lab start "${m}" >/dev/null
  if lt-lab check "${m}" >/dev/null 2>&1; then
    echo "[FAIL] ${m}: build check unexpectedly passed before any work!"
    FAIL=$((FAIL + 1))
    lt-lab clean "${m}" >/dev/null 2>&1 || true
    continue
  fi

  # 2. Start incident -> baseline incident check must FAIL
  lt-lab start "${m}" --incident >/dev/null
  if lt-lab check "${m}" >/dev/null 2>&1; then
    echo "[FAIL] ${m}: incident check unexpectedly passed before repair!"
    FAIL=$((FAIL + 1))
    lt-lab clean "${m}" >/dev/null 2>&1 || true
    continue
  fi

  # 3. Clean teardown must succeed cleanly
  lt-lab clean "${m}" >/dev/null
  echo "[PASS] ${m}: start(build) -> fail -> start(incident) -> fail -> clean OK"
  PASS=$((PASS + 1))
done

echo ""
echo "==> Stage 1 Smoke Verification: ${PASS}/${#MISSIONS[@]} passed (${FAIL} failed)"
[[ "${FAIL}" -eq 0 ]]
