#!/usr/bin/env bash
# vm/bootstrap.sh — Idempotent Rocky Linux 9/10 lab VM bootstrap for linuxtro-labs.
# Safe: installs base sysadmin packages and syncs cli/ + missions/ into root-only /opt/lt-lab.
# Usage:
#   sudo bash vm/bootstrap.sh             # Full install (packages + sync)
#   sudo bash vm/bootstrap.sh --sync-only # Refresh /opt/lt-lab after git pull

set -euo pipefail

INSTALL_DIR="/opt/lt-lab"
STATE_DIR="/var/lib/lt-lab"
# Rocky/RHEL sudo secure_path excludes /usr/local/bin by default; /usr/bin is always in secure_path.
BIN_LINK="/usr/bin/lt-lab"
SYNC_ONLY="false"

usage() {
  cat <<'EOF'
Usage: sudo bash vm/bootstrap.sh [--sync-only] [--help]

Options:
  --sync-only   Skip dnf package installation; only refresh /opt/lt-lab from this repo.
  -h, --help    Show this help message.
EOF
}

for arg in "$@"; do
  case "$arg" in
    --sync-only) SYNC_ONLY="true" ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "ERROR: Unknown option: $arg" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
  echo "ERROR: Please run as root (e.g. sudo bash vm/bootstrap.sh)." >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "==> linuxtro-labs VM bootstrap"
echo "    Repo root : ${REPO_ROOT}"
echo "    Install   : ${INSTALL_DIR} (root-only, anti-spoiler)"

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  source /etc/os-release
  echo "    Detected  : ${PRETTY_NAME:-unknown}"
  case "${ID:-}" in
    rocky|rhel|almalinux|centos|fedora) ;;
    *)
      echo "WARN: Designed for Rocky Linux 9/10 (RHEL family). Proceeding with caution..." >&2
      ;;
  esac
fi

install_packages() {
  if ! command -v dnf >/dev/null 2>&1; then
    echo "ERROR: dnf not found. Are you running this inside your Rocky Linux VM?" >&2
    exit 1
  fi

  local packages=(
    git
    curl
    jq
    rsync
    tar
    gzip
    openssl
    python3
    lvm2
    xfsprogs
    e2fsprogs
    util-linux
    procps-ng
    iproute
    bind-utils
    firewalld
    nginx
    policycoreutils-python-utils
    strace
    sysstat
  )

  echo "==> Installing Stage 1 sysadmin & troubleshooting packages..."
  dnf install -y -q "${packages[@]}"

  if systemctl list-unit-files firewalld.service >/dev/null 2>&1; then
    systemctl enable --now firewalld >/dev/null 2>&1 || true
    # Never risk locking out SSH during lab bootstrap.
    firewall-cmd --permanent --add-service=ssh >/dev/null 2>&1 || true
    firewall-cmd --reload >/dev/null 2>&1 || true
  fi
}

sync_lab_runtime() {
  echo "==> Preparing isolated lab directories..."
  install -d -m 0700 -o root -g root "${INSTALL_DIR}" "${STATE_DIR}"

  if [[ -d "${REPO_ROOT}/cli" ]]; then
    install -d -m 0700 -o root -g root "${INSTALL_DIR}/cli"
    rsync -a --delete "${REPO_ROOT}/cli/" "${INSTALL_DIR}/cli/"
    chown -R root:root "${INSTALL_DIR}/cli"
    chmod -R go-rwx "${INSTALL_DIR}/cli"
    if [[ -f "${INSTALL_DIR}/cli/lt-lab" ]]; then
      chmod 0700 "${INSTALL_DIR}/cli/lt-lab"
      ln -sfn "${INSTALL_DIR}/cli/lt-lab" "${BIN_LINK}"
      echo "    Linked CLI: ${BIN_LINK} -> ${INSTALL_DIR}/cli/lt-lab"
    fi
  else
    echo "    Note: cli/ not added yet (coming in Fraction 3)."
  fi

  if [[ -d "${REPO_ROOT}/missions" ]]; then
    install -d -m 0700 -o root -g root "${INSTALL_DIR}/missions"
    rsync -a --delete "${REPO_ROOT}/missions/" "${INSTALL_DIR}/missions/"
    chown -R root:root "${INSTALL_DIR}/missions"
    chmod -R go-rwx "${INSTALL_DIR}/missions"
    find "${INSTALL_DIR}/missions" -type f -name '*.sh' -exec chmod 0700 {} +
    echo "    Synced missions into ${INSTALL_DIR}/missions (chmod 700)"
  else
    echo "    Note: missions/ not added yet (coming in Fraction 3+)."
  fi
}

if [[ "${SYNC_ONLY}" == "false" ]]; then
  install_packages
fi

sync_lab_runtime

echo ""
echo "==> Bootstrap complete."
if command -v sestatus >/dev/null 2>&1; then
  echo "    SELinux   : $(getenforce 2>/dev/null || echo unknown)"
fi
echo "    Disks     :"
lsblk -d -o NAME,SIZE,TYPE,MODEL 2>/dev/null | sed 's/^/      /' || true
echo ""
echo "Next: Pull Fraction 3 (lt-lab CLI) and re-run 'sudo bash vm/bootstrap.sh --sync-only'."
