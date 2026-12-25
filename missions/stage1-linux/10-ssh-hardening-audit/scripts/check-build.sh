#!/usr/bin/env bash
# check-build.sh — Per-criterion end-state & live wire-level SSH grading for 10-ssh-hardening-audit (Build & Break).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh" ]]; then
  GRADING_LIB="${LT_LAB_HOME:-/opt/lt-lab}/cli/lib/grading.sh"
elif [[ -f "${LT_LAB_HOME:-/opt/lt-lab}/lib/grading.sh" ]]; then
  GRADING_LIB="${LT_LAB_HOME:-/opt/lt-lab}/lib/grading.sh"
else
  GRADING_LIB="$(cd "${SCRIPT_DIR}/../../../.." && pwd)/cli/lib/grading.sh"
fi
# shellcheck source=/dev/null
source "${GRADING_LIB}"

MISSION_ID="10-ssh-hardening-audit"
CFG="/etc/ssh/lt-sshd-lab/sshd_config"
HOST_KEY="/etc/ssh/lt-sshd-lab/ssh_host_ed25519_key"
UNIT="lt-sshd-lab.service"
PORT="2222"
ADMIN_KEY="/srv/lt_ssh_lab/keys/lt_ssh_admin_ed25519"
BLOCKED_KEY="/srv/lt_ssh_lab/keys/lt_ssh_blocked_ed25519"

octal_perm() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || echo ""
}

eff_cfg=""
sshd_opt() {
  local key="$1"
  printf '%s\n' "${eff_cfg}" | awk -v k="${key}" '$1 == k { sub(/^[^ ]+ /, ""); print; exit }'
}

# 1. Negative security & safety check: SELinux stays Enforcing and host sshd on port 22 is untouched
selinux_mode="$(getenforce 2>/dev/null || echo unknown)"
host_ssh_active="$(systemctl is-active sshd.service 2>/dev/null || echo inactive)"
if [[ "${selinux_mode}" != "Enforcing" ]]; then
  check_fail "SELinux remains Enforcing and host sshd.service (port 22) stays active" \
    "SECURITY FAIL: SELinux is '${selinux_mode}' (must be Enforcing). Label port ${PORT} with semanage port instead of disabling SELinux."
elif [[ "${host_ssh_active}" != "active" ]] || ! ss -tln 2>/dev/null | grep -Eq '[:.]22[[:space:]]'; then
  check_fail "SELinux remains Enforcing and host sshd.service (port 22) stays active" \
    "Host sshd.service on port 22 must remain active and untouched."
else
  check_pass "SELinux is Enforcing and host sshd.service on port 22 is untouched"
fi

# 2. Isolated config syntax (sshd -t) & isolated PidFile
if [[ -f "${CFG}" ]] && sshd -t -f "${CFG}" >/dev/null 2>&1; then
  eff_cfg="$(sshd -T -f "${CFG}" 2>/dev/null || true)"
  pidf="$(sshd_opt pidfile)"
  if [[ "${pidf}" == "/run/lt-sshd-lab.pid" ]]; then
    check_pass "Config ${CFG} passes sshd -t and uses isolated PidFile (${pidf})"
  else
    check_fail "Config ${CFG} passes sshd -t and uses isolated PidFile (/run/lt-sshd-lab.pid)" \
      "Found PidFile '${pidf:-default}'. Set 'PidFile /run/lt-sshd-lab.pid' so host /run/sshd.pid is never overwritten."
  fi
else
  check_fail "Config ${CFG} passes sshd -t and uses isolated PidFile (/run/lt-sshd-lab.pid)" \
    "Run 'sshd -t -f ${CFG}' to inspect missing file, syntax, or host key permission errors."
fi

# 3. Effective hardening audit via sshd -T
if [[ -n "${eff_cfg}" ]]; then
  h_ok=1
  h_bad=""
  [[ "$(sshd_opt port)" == "${PORT}" ]] || { h_ok=0; h_bad="${h_bad} port=$(sshd_opt port)"; }
  [[ "$(sshd_opt permitrootlogin)" == "no" ]] || { h_ok=0; h_bad="${h_bad} permitrootlogin=$(sshd_opt permitrootlogin)"; }
  [[ "$(sshd_opt pubkeyauthentication)" == "yes" ]] || { h_ok=0; h_bad="${h_bad} pubkeyauthentication=$(sshd_opt pubkeyauthentication)"; }
  [[ "$(sshd_opt passwordauthentication)" == "no" ]] || { h_ok=0; h_bad="${h_bad} passwordauthentication=$(sshd_opt passwordauthentication)"; }
  [[ "$(sshd_opt kbdinteractiveauthentication)" == "no" ]] || { h_ok=0; h_bad="${h_bad} kbdinteractiveauthentication=$(sshd_opt kbdinteractiveauthentication)"; }
  [[ "$(sshd_opt permitemptypasswords)" == "no" ]] || { h_ok=0; h_bad="${h_bad} permitemptypasswords=$(sshd_opt permitemptypasswords)"; }
  [[ "$(sshd_opt x11forwarding)" == "no" ]] || { h_ok=0; h_bad="${h_bad} x11forwarding=$(sshd_opt x11forwarding)"; }
  [[ "$(sshd_opt strictmodes)" == "yes" ]] || { h_ok=0; h_bad="${h_bad} strictmodes=$(sshd_opt strictmodes)"; }
  [[ "$(sshd_opt allowusers)" == "lt_ssh_admin" ]] || { h_ok=0; h_bad="${h_bad} allowusers='$(sshd_opt allowusers)'"; }
  mat="$(sshd_opt maxauthtries)"
  if [[ ! "${mat}" =~ ^[1-9][0-9]*$ ]] || (( mat > 3 )); then
    h_ok=0; h_bad="${h_bad} maxauthtries=${mat}"
  fi

  if [[ "${h_ok}" -eq 1 ]]; then
    check_pass "Effective sshd -T hardening verified (root/password/kbd/x11 off, maxauthtries=${mat}, allowusers=lt_ssh_admin)"
  else
    check_fail "Effective sshd -T hardening verified" \
      "Non-compliant effective directive(s):${h_bad}. Remember OpenSSH uses first-match-wins; check with 'sshd -T -f ${CFG}'."
  fi
else
  check_fail "Effective sshd -T hardening verified" \
    "Fix ${CFG} so 'sshd -T -f ${CFG}' succeeds first."
fi

# 4. SELinux port 2222 labeled ssh_port_t
if command -v semanage >/dev/null 2>&1 \
   && semanage port -l 2>/dev/null | grep -Eq "^ssh_port_t[[:space:]]+tcp[[:space:]].*(^|[^0-9])${PORT}([^0-9]|$)"; then
  check_pass "SELinux port TCP/${PORT} is labeled ssh_port_t"
else
  check_fail "SELinux port TCP/${PORT} is labeled ssh_port_t" \
    "Label TCP port ${PORT} for sshd with 'semanage port -a -t ssh_port_t -p tcp ${PORT}'."
fi

# 5. Isolated systemd service active, enabled, & bound strictly to 127.0.0.1:2222
listen_addrs="$(ss -tlnp 2>/dev/null | awk '{print $4}' || true)"
if systemctl is-active --quiet "${UNIT}" \
   && systemctl is-enabled --quiet "${UNIT}" \
   && printf '%s\n' "${listen_addrs}" | grep -qx "127\\.0\\.0\\.1:${PORT}" \
   && ! printf '%s\n' "${listen_addrs}" | grep -Eq "^(0\\.0\\.0\\.0|\\*|\\[::\\]):${PORT}$"; then
  check_pass "Service ${UNIT} is active, enabled, and bound strictly to 127.0.0.1:${PORT}"
else
  check_fail "Service ${UNIT} is active, enabled, and bound strictly to 127.0.0.1:${PORT}" \
    "Check 'systemctl status ${UNIT}', 'journalctl -u ${UNIT} -n 20', and 'ss -tlnp | grep ${PORT}' (must bind 127.0.0.1 only)."
fi

# 6. Host key & user ~/.ssh strict permissions
hk_perm="$(octal_perm "${HOST_KEY}")"
hk_owner="$(stat -c '%U:%G' "${HOST_KEY}" 2>/dev/null || true)"
d_perm="$(octal_perm /home/lt_ssh_admin/.ssh)"
d_owner="$(stat -c '%U:%G' /home/lt_ssh_admin/.ssh 2>/dev/null || true)"
ak_perm="$(octal_perm /home/lt_ssh_admin/.ssh/authorized_keys)"
ak_owner="$(stat -c '%U:%G' /home/lt_ssh_admin/.ssh/authorized_keys 2>/dev/null || true)"

if [[ "${hk_owner}" == "root:root" && "${hk_perm}" == "600" \
      && "${d_owner}" == "lt_ssh_admin:lt_ssh_admin" && "${d_perm}" == "700" \
      && "${ak_owner}" == "lt_ssh_admin:lt_ssh_admin" && "${ak_perm}" == "600" \
      && -f "${ADMIN_KEY}" ]]; then
  check_pass "Host key (0600 root:root) and lt_ssh_admin ~/.ssh (0700) / authorized_keys (0600) permissions verified"
else
  check_fail "Host key (0600 root:root) and lt_ssh_admin ~/.ssh (0700) / authorized_keys (0600) permissions verified" \
    "Inspect permissions/ownership on ${HOST_KEY}, ${ADMIN_KEY}, /home/lt_ssh_admin/.ssh, and authorized_keys."
fi

# 7. Real live positive SSH login test (lt_ssh_admin with Ed25519 key on 127.0.0.1:2222)
if [[ -f "${ADMIN_KEY}" ]]; then
  who_out="$(ssh -i "${ADMIN_KEY}" -p "${PORT}" \
    -o BatchMode=yes \
    -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=5 \
    lt_ssh_admin@127.0.0.1 id -un 2>/dev/null || true)"
  if [[ "${who_out}" == "lt_ssh_admin" ]]; then
    check_pass "Live Ed25519 key login succeeded for lt_ssh_admin@127.0.0.1:${PORT}"
  else
    check_fail "Live Ed25519 key login succeeded for lt_ssh_admin@127.0.0.1:${PORT}" \
      "Run 'ssh -vvv -i ${ADMIN_KEY} -p ${PORT} lt_ssh_admin@127.0.0.1 id' and check 'journalctl -u ${UNIT}'."
  fi
else
  check_fail "Live Ed25519 key login succeeded for lt_ssh_admin@127.0.0.1:${PORT}" \
    "Generate Ed25519 keypair at ${ADMIN_KEY} and install the public key for lt_ssh_admin."
fi

# 8. Negative security test: AllowUsers rejects lt_ssh_blocked even with a valid key
if systemctl is-active --quiet "${UNIT}" && [[ -f "${BLOCKED_KEY}" ]]; then
  if ssh -i "${BLOCKED_KEY}" -p "${PORT}" \
       -o BatchMode=yes \
       -o IdentitiesOnly=yes \
       -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null \
       -o ConnectTimeout=5 \
       lt_ssh_blocked@127.0.0.1 id -un >/dev/null 2>&1; then
    check_fail "Negative test: AllowUsers blocks lt_ssh_blocked on 127.0.0.1:${PORT} even with a valid key" \
      "SECURITY FAIL: lt_ssh_blocked logged in! Enforce 'AllowUsers lt_ssh_admin' and reload ${UNIT}."
  else
    check_pass "Negative test: lt_ssh_blocked rejected on 127.0.0.1:${PORT} even with a valid key"
  fi
else
  check_fail "Negative test: AllowUsers blocks lt_ssh_blocked on 127.0.0.1:${PORT} even with a valid key" \
    "Start ${UNIT} so wire-level access control can be verified."
fi

# 9. Negative security test: wire-level verification that password/kbd-interactive auth & root login are rejected
if systemctl is-active --quiet "${UNIT}"; then
  pw_rc=0
  pw_trace="$(ssh -v -p "${PORT}" \
    -o BatchMode=yes \
    -o IdentitiesOnly=yes \
    -o PreferredAuthentications=password,keyboard-interactive \
    -o PubkeyAuthentication=no \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=5 \
    lt_ssh_admin@127.0.0.1 id 2>&1)" || pw_rc=$?

  auth_line="$(printf '%s\n' "${pw_trace}" | grep 'Authentications that can continue:' | head -n 1 || true)"

  root_allowed=0
  if [[ -f "${ADMIN_KEY}" ]] && ssh -i "${ADMIN_KEY}" -p "${PORT}" \
       -o BatchMode=yes \
       -o IdentitiesOnly=yes \
       -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null \
       -o ConnectTimeout=5 \
       root@127.0.0.1 id >/dev/null 2>&1; then
    root_allowed=1
  fi

  if [[ "${pw_rc}" -eq 0 ]]; then
    check_fail "Negative wire test: password/kbd-interactive auth not offered and root login denied" \
      "SECURITY FAIL: Password login succeeded!"
  elif [[ -z "${auth_line}" ]] || printf '%s\n' "${auth_line}" | grep -Eq '(password|keyboard-interactive)'; then
    check_fail "Negative wire test: password/kbd-interactive auth not offered and root login denied" \
      "Running daemon still advertises weak auth (${auth_line:-no auth response}). Verify config and restart ${UNIT}."
  elif [[ "${root_allowed}" -eq 1 ]]; then
    check_fail "Negative wire test: password/kbd-interactive auth not offered and root login denied" \
      "SECURITY FAIL: root login succeeded on port ${PORT}!"
  else
    check_pass "Negative wire test: running daemon advertises key-only auth (${auth_line#*continue: }) and denies root"
  fi
else
  check_fail "Negative wire test: password/kbd-interactive auth not offered and root login denied" \
    "Start ${UNIT} so wire-level auth methods can be verified."
fi

check_summary "${MISSION_ID}" "build"
