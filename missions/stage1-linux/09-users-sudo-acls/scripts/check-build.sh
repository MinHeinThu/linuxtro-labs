#!/usr/bin/env bash
# check-build.sh — Per-criterion end-state & kernel-enforced grading for 09-users-sudo-acls (Build & Break).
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

MISSION_ID="09-users-sudo-acls"
RELEASES_DIR="/srv/lt_acl/releases"
DROPBOX_DIR="/srv/lt_acl/dropbox"
RELOAD_SCRIPT="/srv/lt_acl/bin/reload-app.sh"
RELOAD_LOG="/srv/lt_acl/run/last-reload.log"
SUDO_FILE="/etc/sudoers.d/lt-ops-acl"

PROBE_REL="${RELEASES_DIR}/.lt_probe_rel_$$"
PROBE_DB1="${DROPBOX_DIR}/.lt_probe_db1_$$"
PROBE_DB2="${DROPBOX_DIR}/.lt_probe_db2_$$"
RELOAD_LOG_EXISTED=0
RELOAD_LOG_BAK=""
if [[ -f "${RELOAD_LOG}" ]]; then
  RELOAD_LOG_EXISTED=1
  RELOAD_LOG_BAK="$(mktemp /var/tmp/lt_acl_rlog.XXXXXX)"
  cp -p -- "${RELOAD_LOG}" "${RELOAD_LOG_BAK}"
fi

cleanup_probes() {
  if [[ "${RELOAD_LOG_EXISTED}" -eq 1 && -n "${RELOAD_LOG_BAK}" && -f "${RELOAD_LOG_BAK}" ]]; then
    cp -p -- "${RELOAD_LOG_BAK}" "${RELOAD_LOG}" 2>/dev/null || true
    rm -f -- "${RELOAD_LOG_BAK}" 2>/dev/null || true
  elif [[ "${RELOAD_LOG_EXISTED}" -eq 0 && -f "${RELOAD_LOG}" ]]; then
    rm -f -- "${RELOAD_LOG}" 2>/dev/null || true
  fi
  rm -f -- "${PROBE_REL}" "${PROBE_DB1}" "${PROBE_DB2}" 2>/dev/null || true
}
trap cleanup_probes EXIT

user_in_group() {
  local user="$1"
  local grp="$2"
  local groups_str
  groups_str="$(id -nG "${user}" 2>/dev/null || true)"
  [[ " ${groups_str} " == *" ${grp} "* ]]
}

octal_perm() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1" 2>/dev/null || echo ""
}

# 1. Groups & users exist with least-privilege group memberships
users_ok=1
users_reason=""
for g in lt_devs lt_ops; do
  if ! getent group "${g}" >/dev/null 2>&1; then
    users_ok=0; users_reason="missing group ${g}"
  fi
done
for u in lt_dev1 lt_dev2 lt_auditor lt_ops1; do
  if ! id "${u}" >/dev/null 2>&1; then
    users_ok=0; users_reason="missing user ${u}"
  fi
done

if [[ "${users_ok}" -eq 1 ]]; then
  if ! user_in_group lt_dev1 lt_devs || ! user_in_group lt_dev2 lt_devs; then
    users_ok=0; users_reason="lt_dev1 and lt_dev2 must belong to lt_devs"
  elif ! user_in_group lt_ops1 lt_ops; then
    users_ok=0; users_reason="lt_ops1 must belong to lt_ops"
  elif user_in_group lt_auditor lt_devs || user_in_group lt_auditor lt_ops || user_in_group lt_auditor wheel; then
    users_ok=0; users_reason="lt_auditor must NOT belong to lt_devs, lt_ops, or wheel (use POSIX ACLs instead)"
  elif user_in_group lt_ops1 wheel || user_in_group lt_ops1 lt_devs; then
    users_ok=0; users_reason="lt_ops1 must NOT belong to wheel or lt_devs"
  fi
fi

if [[ "${users_ok}" -eq 1 ]]; then
  check_pass "Groups (lt_devs, lt_ops) and users (lt_dev1, lt_dev2, lt_auditor, lt_ops1) follow least privilege"
else
  check_fail "Groups (lt_devs, lt_ops) and users (lt_dev1, lt_dev2, lt_auditor, lt_ops1) follow least privilege" \
    "Issue detected: ${users_reason}. Check with 'id <user>' and 'getent group'."
fi

# 2. /srv/lt_acl/releases ownership, setgid (2770), zero other perms, & ACLs
if [[ -d "${RELEASES_DIR}" ]]; then
  rel_owner="$(stat -c '%U:%G' "${RELEASES_DIR}" 2>/dev/null || true)"
  rel_perm="$(octal_perm "${RELEASES_DIR}")"
  rel_acl="$(getfacl -p "${RELEASES_DIR}" 2>/dev/null || true)"
  if [[ "${rel_owner}" != "root:lt_devs" ]]; then
    check_fail "Collaboration dir ${RELEASES_DIR} has root:lt_devs, setgid, zero other, and default ACLs" \
      "Expected owner:group root:lt_devs (found ${rel_owner})."
  elif [[ -z "${rel_perm}" ]] || (( (8#${rel_perm} & 8#2000) == 0 )); then
    check_fail "Collaboration dir ${RELEASES_DIR} has root:lt_devs, setgid, zero other, and default ACLs" \
      "setgid bit is missing on ${RELEASES_DIR} (mode ${rel_perm}; expected 2770)."
  elif (( (8#${rel_perm} & 8#0007) != 0 )); then
    check_fail "Collaboration dir ${RELEASES_DIR} has root:lt_devs, setgid, zero other, and default ACLs" \
      "Other permissions must be 0 on ${RELEASES_DIR} (found mode ${rel_perm}). Never use 777."
  elif ! printf '%s\n' "${rel_acl}" | grep -Eq '^default:user:lt_auditor:r-x' \
       || ! printf '%s\n' "${rel_acl}" | grep -Eq '^default:group:(lt_devs)?:rwx'; then
    check_fail "Collaboration dir ${RELEASES_DIR} has root:lt_devs, setgid, zero other, and default ACLs" \
      "Check default ACL entries with 'getfacl -p ${RELEASES_DIR}' (need default ACLs for lt_devs:rwx and lt_auditor:r-x)."
  elif printf '%s\n' "${rel_acl}" | grep -q '#effective:---'; then
    check_fail "Collaboration dir ${RELEASES_DIR} has root:lt_devs, setgid, zero other, and default ACLs" \
      "ACL mask is blocking effective permissions! Inspect '#effective:' in 'getfacl -p ${RELEASES_DIR}'."
  else
    check_pass "Collaboration dir ${RELEASES_DIR} configured (root:lt_devs, mode ${rel_perm}, access + default ACLs)"
  fi
else
  check_fail "Collaboration dir ${RELEASES_DIR} has root:lt_devs, setgid, zero other, and default ACLs" \
    "Create ${RELEASES_DIR} owned root:lt_devs with mode 2770 and POSIX ACLs."
fi

# 3. Kernel-enforced collaboration & read-only auditor test on newly created file + init-manifest.txt
if [[ "${users_ok}" -eq 1 && -d "${RELEASES_DIR}" ]]; then
  collab_ok=1
  collab_reason=""

  if [[ ! -s "${RELEASES_DIR}/init-manifest.txt" ]]; then
    collab_ok=0; collab_reason="missing non-empty ${RELEASES_DIR}/init-manifest.txt"
  elif [[ "$(stat -c '%U:%G' "${RELEASES_DIR}/init-manifest.txt" 2>/dev/null || true)" != "lt_dev1:lt_devs" ]]; then
    collab_ok=0; collab_reason="init-manifest.txt should be owned lt_dev1:lt_devs"
  elif ! runuser -u lt_dev1 -- bash -c 'printf "v1\n" > "$1"' -- "${PROBE_REL}" 2>/dev/null; then
    collab_ok=0; collab_reason="lt_dev1 could not create a new file in ${RELEASES_DIR}"
  elif [[ "$(stat -c '%G' "${PROBE_REL}" 2>/dev/null || true)" != "lt_devs" ]]; then
    collab_ok=0; collab_reason="new file did not inherit group lt_devs (check setgid bit)"
  elif ! runuser -u lt_dev2 -- bash -c 'printf "v2\n" >> "$1"' -- "${PROBE_REL}" 2>/dev/null; then
    collab_ok=0; collab_reason="lt_dev2 could not modify new file created by lt_dev1 (check default group ACL & mask)"
  elif ! runuser -u lt_auditor -- cat "${PROBE_REL}" >/dev/null 2>&1; then
    collab_ok=0; collab_reason="lt_auditor could not read newly created file (check default auditor ACL & mask)"
  elif runuser -u lt_auditor -- bash -c 'printf "tamper\n" >> "$1"' -- "${PROBE_REL}" 2>/dev/null; then
    collab_ok=0; collab_reason="SECURITY FAIL: lt_auditor was able to write to ${RELEASES_DIR}!"
  elif runuser -u lt_ops1 -- ls "${RELEASES_DIR}" >/dev/null 2>&1; then
    collab_ok=0; collab_reason="SECURITY FAIL: unauthorized user lt_ops1 could list ${RELEASES_DIR}!"
  fi

  if [[ "${collab_ok}" -eq 1 ]]; then
    check_pass "Kernel enforcement on ${RELEASES_DIR}: group inheritance, teammate write, auditor read-only, others denied"
  else
    check_fail "Kernel enforcement on ${RELEASES_DIR}: group inheritance, teammate write, auditor read-only, others denied" \
      "Failed check: ${collab_reason}."
  fi
else
  check_fail "Kernel enforcement on ${RELEASES_DIR}: group inheritance, teammate write, auditor read-only, others denied" \
    "Provision users/groups and ${RELEASES_DIR} first."
fi

# 4. /srv/lt_acl/dropbox ownership, setgid + sticky bit (3770), zero other perms
if [[ -d "${DROPBOX_DIR}" ]]; then
  db_owner="$(stat -c '%U:%G' "${DROPBOX_DIR}" 2>/dev/null || true)"
  db_perm="$(octal_perm "${DROPBOX_DIR}")"
  if [[ "${db_owner}" != "root:lt_devs" ]]; then
    check_fail "Dropbox ${DROPBOX_DIR} has root:lt_devs, setgid + sticky bit (3770), and zero other perms" \
      "Expected owner:group root:lt_devs (found ${db_owner})."
  elif [[ -z "${db_perm}" ]] || (( (8#${db_perm} & 8#3000) != 8#3000 )); then
    check_fail "Dropbox ${DROPBOX_DIR} has root:lt_devs, setgid + sticky bit (3770), and zero other perms" \
      "Expected both setgid and sticky bit on ${DROPBOX_DIR} (found mode ${db_perm}; expected 3770)."
  elif (( (8#${db_perm} & 8#0007) != 0 )); then
    check_fail "Dropbox ${DROPBOX_DIR} has root:lt_devs, setgid + sticky bit (3770), and zero other perms" \
      "Other permissions must be 0 on ${DROPBOX_DIR} (found mode ${db_perm})."
  else
    check_pass "Dropbox ${DROPBOX_DIR} configured (root:lt_devs, mode ${db_perm} with setgid + sticky bit)"
  fi
else
  check_fail "Dropbox ${DROPBOX_DIR} has root:lt_devs, setgid + sticky bit (3770), and zero other perms" \
    "Create ${DROPBOX_DIR} owned root:lt_devs with mode 3770."
fi

# 5. Kernel-enforced sticky bit behavior on /srv/lt_acl/dropbox
if [[ "${users_ok}" -eq 1 && -d "${DROPBOX_DIR}" ]]; then
  sticky_ok=1
  sticky_reason=""

  if ! runuser -u lt_dev1 -- bash -c 'printf "d1\n" > "$1"' -- "${PROBE_DB1}" 2>/dev/null; then
    sticky_ok=0; sticky_reason="lt_dev1 could not create file in ${DROPBOX_DIR}"
  elif ! runuser -u lt_dev2 -- bash -c 'printf "d2\n" > "$1"' -- "${PROBE_DB2}" 2>/dev/null; then
    sticky_ok=0; sticky_reason="lt_dev2 could not create file in ${DROPBOX_DIR}"
  elif runuser -u lt_dev2 -- rm -f "${PROBE_DB1}" 2>/dev/null || [[ ! -f "${PROBE_DB1}" ]]; then
    sticky_ok=0; sticky_reason="lt_dev2 was able to delete lt_dev1's file (sticky bit missing or broken)"
  elif ! runuser -u lt_dev2 -- rm -f "${PROBE_DB2}" 2>/dev/null; then
    sticky_ok=0; sticky_reason="lt_dev2 could not delete their own file in ${DROPBOX_DIR}"
  elif runuser -u lt_auditor -- ls "${DROPBOX_DIR}" >/dev/null 2>&1; then
    sticky_ok=0; sticky_reason="SECURITY FAIL: lt_auditor could list ${DROPBOX_DIR}"
  fi

  if [[ "${sticky_ok}" -eq 1 ]]; then
    check_pass "Kernel sticky-bit test on ${DROPBOX_DIR}: teammates create own files, cannot delete each other's, auditor denied"
  else
    check_fail "Kernel sticky-bit test on ${DROPBOX_DIR}: teammates create own files, cannot delete each other's, auditor denied" \
      "Failed check: ${sticky_reason}."
  fi
else
  check_fail "Kernel sticky-bit test on ${DROPBOX_DIR}: teammates create own files, cannot delete each other's, auditor denied" \
    "Provision users/groups and ${DROPBOX_DIR} first."
fi

# 6. Sudo target script hardening (/srv/lt_acl/bin/reload-app.sh)
if [[ -f "${RELOAD_SCRIPT}" ]]; then
  sc_owner="$(stat -c '%U:%G' "${RELOAD_SCRIPT}" 2>/dev/null || true)"
  sc_perm="$(octal_perm "${RELOAD_SCRIPT}")"
  if [[ "${sc_owner}" != "root:root" ]]; then
    check_fail "Sudo target ${RELOAD_SCRIPT} is root-owned and not group/world-writable" \
      "Security risk: ${RELOAD_SCRIPT} is owned by ${sc_owner}, must be root:root."
  elif [[ ! -x "${RELOAD_SCRIPT}" ]] || (( (8#${sc_perm} & 8#0022) != 0 )); then
    check_fail "Sudo target ${RELOAD_SCRIPT} is root-owned and not group/world-writable" \
      "Security risk: ${RELOAD_SCRIPT} has mode ${sc_perm}. Set to 0755 or 0750."
  else
    check_pass "Sudo target ${RELOAD_SCRIPT} hardened (root:root, mode ${sc_perm})"
  fi
else
  check_fail "Sudo target ${RELOAD_SCRIPT} is root-owned and not group/world-writable" \
    "Expected ${RELOAD_SCRIPT} to exist."
fi

# 7. Sudoers drop-in (/etc/sudoers.d/lt-ops-acl) ownership, mode 0440, & visudo -c
if [[ -f "${SUDO_FILE}" ]]; then
  sf_owner="$(stat -c '%U:%G' "${SUDO_FILE}" 2>/dev/null || true)"
  sf_perm="$(octal_perm "${SUDO_FILE}")"
  if [[ "${sf_owner}" != "root:root" ]]; then
    check_fail "Sudoers drop-in ${SUDO_FILE} is root:root, mode 0440, and passes visudo -c" \
      "Expected root:root ownership on ${SUDO_FILE} (found ${sf_owner})."
  elif [[ -z "${sf_perm}" ]] || (( (8#${sf_perm} & 8#0337) != 0 )); then
    check_fail "Sudoers drop-in ${SUDO_FILE} is root:root, mode 0440, and passes visudo -c" \
      "Expected mode 0440 (or 0400) on ${SUDO_FILE} (found ${sf_perm})."
  elif ! visudo -cf "${SUDO_FILE}" >/dev/null 2>&1 || ! visudo -c >/dev/null 2>&1; then
    check_fail "Sudoers drop-in ${SUDO_FILE} is root:root, mode 0440, and passes visudo -c" \
      "Run 'visudo -cf ${SUDO_FILE}' to inspect syntax errors."
  else
    check_pass "Sudoers drop-in ${SUDO_FILE} verified (root:root, mode ${sf_perm}, visudo -c OK)"
  fi
else
  check_fail "Sudoers drop-in ${SUDO_FILE} is root:root, mode 0440, and passes visudo -c" \
    "Create least-privilege drop-in at ${SUDO_FILE} (mode 0440) and verify with visudo -cf."
fi

# 8. Live reload log check (proves learner ran sudo test) + real sudo positive & negative enforcement
if [[ -s "${RELOAD_LOG}" ]] && grep -Fq "RELOAD" "${RELOAD_LOG}" && grep -Fq "uid=0" "${RELOAD_LOG}"; then
  check_pass "Live reload log ${RELOAD_LOG} records a verified root execution"
else
  check_fail "Live reload log ${RELOAD_LOG} records a verified root execution" \
    "Test your sudo rule as lt_ops1 so ${RELOAD_LOG} records a root reload entry."
fi

if [[ "${users_ok}" -eq 1 && -f "${SUDO_FILE}" ]]; then
  sudo_ok=1
  sudo_reason=""

  if ! runuser -u lt_ops1 -- sudo -n "${RELOAD_SCRIPT}" >/dev/null 2>&1; then
    sudo_ok=0; sudo_reason="lt_ops1 could not run 'sudo -n ${RELOAD_SCRIPT}'"
  elif runuser -u lt_ops1 -- sudo -n /usr/bin/id >/dev/null 2>&1; then
    sudo_ok=0; sudo_reason="SECURITY FAIL: lt_ops1 can run '/usr/bin/id' via sudo (rule is too broad!)"
  elif runuser -u lt_ops1 -- sudo -n /usr/bin/bash -c true >/dev/null 2>&1; then
    sudo_ok=0; sudo_reason="SECURITY FAIL: lt_ops1 can run '/usr/bin/bash' via sudo!"
  elif runuser -u lt_dev1 -- sudo -n "${RELOAD_SCRIPT}" >/dev/null 2>&1; then
    sudo_ok=0; sudo_reason="SECURITY FAIL: lt_dev1 should NOT have sudo access to ${RELOAD_SCRIPT}"
  fi

  if [[ "${sudo_ok}" -eq 1 ]]; then
    check_pass "Least-privilege sudo enforcement: lt_ops1 allowed reload-app.sh only; /usr/bin/id, bash, and lt_dev1 denied"
  else
    check_fail "Least-privilege sudo enforcement: lt_ops1 allowed reload-app.sh only; /usr/bin/id, bash, and lt_dev1 denied" \
      "Failed check: ${sudo_reason}."
  fi
else
  check_fail "Least-privilege sudo enforcement: lt_ops1 allowed reload-app.sh only; /usr/bin/id, bash, and lt_dev1 denied" \
    "Provision users and ${SUDO_FILE} first."
fi

check_summary "${MISSION_ID}" "build"
