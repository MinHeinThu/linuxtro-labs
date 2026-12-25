#!/usr/bin/env bash
# check-incident.sh — Per-criterion end-state & wire-level SSH grading for 10-ssh-hardening-audit (Stage 4 Incident).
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
CFG="/etc/ssh/lt-sshd-inc/sshd_config"
HOST_KEY="/etc/ssh/lt-sshd-inc/ssh_host_ed25519_key"
UNIT="lt-sshd-inc.service"
PORT="2223"
ADMIN_KEY="/srv/lt_ssh_inc/keys/lt_inc_ssh_ed25519"
DENIED_KEY="/srv/lt_ssh_inc/keys/lt_inc_denied_ed25519"

octal_perm() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || echo ""
}

eff_cfg=""
sshd_opt() {
  local key="$1"
  printf '%s\n' "${eff_cfg}" | awk -v k="${key}" '$1 == k { sub(/^[^ ]+ /, ""); print; exit }'
}

# 1. SELinux Enforcing & host port 22 safety check
selinux_mode="$(getenforce 2>/dev/null || echo unknown)"
host_ssh_active="$(systemctl is-active sshd.service 2>/dev/null || echo inactive)"
if [[ "${selinux_mode}" != "Enforcing" ]]; then
  check_fail "SELinux remains Enforcing and host sshd.service (port 22) stays active" \
    "SECURITY FAIL: SELinux is '${selinux_mode}' (must stay Enforcing). Use semanage port for TCP/${PORT}."
elif [[ "${host_ssh_active}" != "active" ]] || ! ss -tln 2>/dev/null | grep -Eq '[:.]22[[:space:]]'; then
  check_fail "SELinux remains Enforcing and host sshd.service (port 22) stays active" \
    "Host sshd.service on port 22 must stay active and untouched."
else
  check_pass "SELinux is Enforcing and host sshd.service on port 22 is untouched"
fi

# 2. Config syntax (sshd -t) & isolated PidFile
if [[ -f "${CFG}" ]] && sshd -t -f "${CFG}" >/dev/null 2>&1; then
  eff_cfg="$(sshd -T -f "${CFG}" 2>/dev/null || true)"
  pidf="$(sshd_opt pidfile)"
  if [[ "${pidf}" == "/run/lt-sshd-inc.pid" ]]; then
    check_pass "Config ${CFG} passes sshd -t and keeps isolated PidFile (${pidf})"
  else
    check_fail "Config ${CFG} passes sshd -t and keeps isolated PidFile (/run/lt-sshd-inc.pid)" \
      "Found PidFile '${pidf:-default}'; must remain /run/lt-sshd-inc.pid."
  fi
else
  check_fail "Config ${CFG} passes sshd -t and keeps isolated PidFile (/run/lt-sshd-inc.pid)" \
    "Run 'sshd -t -f ${CFG}' to see why validation fails (check syntax and host key permissions)."
fi

# 3. Effective hardening verified via sshd -T (catches first-match-wins drop-in override!)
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
  [[ "$(sshd_opt allowusers)" == "lt_inc_ssh" ]] || { h_ok=0; h_bad="${h_bad} allowusers='$(sshd_opt allowusers)'"; }
  mat="$(sshd_opt maxauthtries)"
  if [[ ! "${mat}" =~ ^[1-9][0-9]*$ ]] || (( mat > 3 )); then
    h_ok=0; h_bad="${h_bad} maxauthtries=${mat}"
  fi

  if [[ "${h_ok}" -eq 1 ]]; then
    check_pass "Effective sshd -T compliance verified (no insecure drop-in overrides; allowusers=lt_inc_ssh)"
  else
    check_fail "Effective sshd -T compliance verified" \
      "Non-compliant effective setting(s):${h_bad}. Inspect 'sshd -T -f ${CFG}' and any Include drop-ins!"
  fi
else
  check_fail "Effective sshd -T compliance verified" \
    "Fix ${CFG} so 'sshd -T -f ${CFG}' runs cleanly first."
fi

# 4. SELinux port 2223 labeled ssh_port_t
if command -v semanage >/dev/null 2>&1 \
   && semanage port -l 2>/dev/null | grep -Eq "^ssh_port_t[[:space:]]+tcp[[:space:]].*(^|[^0-9])${PORT}([^0-9]|$)"; then
  check_pass "SELinux port TCP/${PORT} is labeled ssh_port_t"
else
  check_fail "SELinux port TCP/${PORT} is labeled ssh_port_t" \
    "Inspect 'semanage port -l | grep ssh_port_t' and label TCP/${PORT} appropriately."
fi

# 5. Service lt-sshd-inc.service active, enabled, & listening strictly on 127.0.0.1:2223
listen_addrs="$(ss -tlnp 2>/dev/null | awk '{print $4}' || true)"
if systemctl is-active --quiet "${UNIT}" \
   && systemctl is-enabled --quiet "${UNIT}" \
   && printf '%s\n' "${listen_addrs}" | grep -qx "127\\.0\\.0\\.1:${PORT}" \
   && ! printf '%s\n' "${listen_addrs}" | grep -Eq "^(0\\.0\\.0\\.0|\\*|\\[::\\]):${PORT}$"; then
  check_pass "Service ${UNIT} is active, enabled, and listening strictly on 127.0.0.1:${PORT}"
else
  check_fail "Service ${UNIT} is active, enabled, and listening strictly on 127.0.0.1:${PORT}" \
    "Inspect 'systemctl status ${UNIT}' and 'journalctl -u ${UNIT} -n 30'."
fi

# 6. Host key & lt_inc_ssh ~/.ssh strict ownership/permissions + shadow lock check
hk_perm="$(octal_perm "${HOST_KEY}")"
hk_owner="$(stat -c '%U:%G' "${HOST_KEY}" 2>/dev/null || true)"
d_perm="$(octal_perm /home/lt_inc_ssh/.ssh)"
d_owner="$(stat -c '%U:%G' /home/lt_inc_ssh/.ssh 2>/dev/null || true)"
ak_perm="$(octal_perm /home/lt_inc_ssh/.ssh/authorized_keys)"
ak_owner="$(stat -c '%U:%G' /home/lt_inc_ssh/.ssh/authorized_keys 2>/dev/null || true)"
shadow_pw="$(getent shadow lt_inc_ssh 2>/dev/null | cut -d: -f2 || true)"

if [[ "${hk_owner}" != "root:root" || "${hk_perm}" != "600" ]]; then
  check_fail "Host key, ~/.ssh permissions, and lt_inc_ssh account lock state verified" \
    "Host key ${HOST_KEY} is ${hk_owner} ${hk_perm} (must be root:root 0600)."
elif [[ "${d_owner}" != "lt_inc_ssh:lt_inc_ssh" || "${d_perm}" != "700" \
        || "${ak_owner}" != "lt_inc_ssh:lt_inc_ssh" || "${ak_perm}" != "600" ]]; then
  check_fail "Host key, ~/.ssh permissions, and lt_inc_ssh account lock state verified" \
    "StrictModes check failed on /home/lt_inc_ssh/.ssh (${d_owner} ${d_perm}) or authorized_keys (${ak_owner} ${ak_perm})."
elif [[ "${shadow_pw}" == !* || -z "${shadow_pw}" ]]; then
  check_fail "Host key, ~/.ssh permissions, and lt_inc_ssh account lock state verified" \
    "Account lt_inc_ssh is locked in /etc/shadow ('${shadow_pw}'); OpenSSH rejects key auth for locked accounts."
else
  check_pass "Host key (0600), ~/.ssh (0700/0600), and unlocked key-only shadow state verified"
fi

# 7. Real live positive SSH login test (lt_inc_ssh on 127.0.0.1:2223)
who_out="$(ssh -i "${ADMIN_KEY}" -p "${PORT}" \
  -o BatchMode=yes \
  -o IdentitiesOnly=yes \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout=5 \
  lt_inc_ssh@127.0.0.1 id -un 2>/dev/null || true)"
if [[ "${who_out}" == "lt_inc_ssh" ]]; then
  check_pass "Live Ed25519 key login succeeded for lt_inc_ssh@127.0.0.1:${PORT}"
else
  check_fail "Live Ed25519 key login succeeded for lt_inc_ssh@127.0.0.1:${PORT}" \
    "Test with 'ssh -vvv -i ${ADMIN_KEY} -p ${PORT} lt_inc_ssh@127.0.0.1 id' and inspect 'journalctl -u ${UNIT}'."
fi

# 8. Negative security test: lt_inc_denied rejected even with valid key
if systemctl is-active --quiet "${UNIT}"; then
  if ssh -i "${DENIED_KEY}" -p "${PORT}" \
       -o BatchMode=yes \
       -o IdentitiesOnly=yes \
       -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null \
       -o ConnectTimeout=5 \
       lt_inc_denied@127.0.0.1 id -un >/dev/null 2>&1; then
    check_fail "Negative test: AllowUsers rejects lt_inc_denied on 127.0.0.1:${PORT} even with a valid key" \
      "SECURITY FAIL: lt_inc_denied logged in! Verify AllowUsers and reload ${UNIT}."
  else
    check_pass "Negative test: lt_inc_denied rejected on 127.0.0.1:${PORT} even with a valid key"
  fi
else
  check_fail "Negative test: AllowUsers rejects lt_inc_denied on 127.0.0.1:${PORT} even with a valid key" \
    "Start ${UNIT} first."
fi

# 9. Negative wire test: password/kbd-interactive auth not offered & root login denied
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
    lt_inc_ssh@127.0.0.1 id 2>&1)" || pw_rc=$?

  auth_line="$(printf '%s\n' "${pw_trace}" | grep 'Authentications that can continue:' | head -n 1 || true)"

  root_allowed=0
  if ssh -i "${ADMIN_KEY}" -p "${PORT}" \
       -o BatchMode=yes \
       -o IdentitiesOnly=yes \
       -o StrictHostKeyChecking=no \
       -o UserKnownHostsFile=/dev/null \
       -o ConnectTimeout=5 \
       root@127.0.0.1 id >/dev/null 2>&1; then
    root_allowed=1
  fi

  if [[ "${pw_rc}" -eq 0 ]]; then
    check_fail "Negative wire test: running daemon enforces key-only auth and denies root" \
      "SECURITY FAIL: Password auth succeeded!"
  elif [[ -z "${auth_line}" ]] || printf '%s\n' "${auth_line}" | grep -Eq '(password|keyboard-interactive)'; then
    check_fail "Negative wire test: running daemon enforces key-only auth and denies root" \
      "Running daemon still offers weak auth (${auth_line:-no auth response}). Reload/restart ${UNIT} after fixing config!"
  elif [[ "${root_allowed}" -eq 1 ]]; then
    check_fail "Negative wire test: running daemon enforces key-only auth and denies root" \
      "SECURITY FAIL: root login succeeded!"
  else
    check_pass "Negative wire test: running daemon advertises key-only auth (${auth_line#*continue: }) and denies root"
  fi
else
  check_fail "Negative wire test: running daemon enforces key-only auth and denies root" \
    "Start ${UNIT} first."
fi

check_summary "${MISSION_ID}" "incident"
