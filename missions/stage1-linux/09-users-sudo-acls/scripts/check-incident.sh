#!/usr/bin/env bash
# check-incident.sh — Per-criterion kernel-enforced grading for 09-users-sudo-acls (Stage 4 Incident).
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
DEPLOY_DIR="/srv/lt_acl_inc/deploy-stage"
NOTES_FILE="${DEPLOY_DIR}/release-notes.txt"
INTAKE_DIR="/srv/lt_acl_inc/shared-intake"
DEV1_ART="${INTAKE_DIR}/dev1-artifact.txt"
PROMOTE_SCRIPT="/srv/lt_acl_inc/bin/promote-release.sh"
PROMOTE_LOG="/srv/lt_acl_inc/run/promote.log"
SUDO_FILE="/etc/sudoers.d/lt-inc-deploy"

PROBE_DEP="${DEPLOY_DIR}/.lt_inc_probe_dep_$$"
PROBE_IN1="${INTAKE_DIR}/.lt_inc_probe_in1_$$"
PROBE_IN2="${INTAKE_DIR}/.lt_inc_probe_in2_$$"
NOTES_BACKUP=""
PLOG_EXISTED=0
PLOG_BAK=""
if [[ -f "${PROMOTE_LOG}" ]]; then
  PLOG_EXISTED=1
  PLOG_BAK="$(mktemp /var/tmp/lt_acl_plog.XXXXXX)"
  cp -p -- "${PROMOTE_LOG}" "${PLOG_BAK}"
fi

cleanup_inc() {
  if [[ -n "${NOTES_BACKUP}" && -f "${NOTES_BACKUP}" && -f "${NOTES_FILE}" ]]; then
    cat "${NOTES_BACKUP}" > "${NOTES_FILE}" 2>/dev/null || true
    rm -f -- "${NOTES_BACKUP}" 2>/dev/null || true
  fi
  if [[ "${PLOG_EXISTED}" -eq 1 && -n "${PLOG_BAK}" && -f "${PLOG_BAK}" ]]; then
    cp -p -- "${PLOG_BAK}" "${PROMOTE_LOG}" 2>/dev/null || true
    rm -f -- "${PLOG_BAK}" 2>/dev/null || true
  elif [[ "${PLOG_EXISTED}" -eq 0 && -f "${PROMOTE_LOG}" ]]; then
    rm -f -- "${PROMOTE_LOG}" 2>/dev/null || true
  fi
  rm -f -- "${PROBE_DEP}" "${PROBE_IN1}" "${PROBE_IN2}" 2>/dev/null || true
}
trap cleanup_inc EXIT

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

# 1. User/group least-privilege hygiene
if id lt_inc_dev1 >/dev/null 2>&1 && id lt_inc_dev2 >/dev/null 2>&1 \
   && id lt_inc_audit >/dev/null 2>&1 && id lt_inc_ops >/dev/null 2>&1 \
   && user_in_group lt_inc_dev1 lt_inc_devs && user_in_group lt_inc_dev2 lt_inc_devs \
   && user_in_group lt_inc_ops lt_inc_ops \
   && ! user_in_group lt_inc_audit lt_inc_devs && ! user_in_group lt_inc_audit wheel \
   && ! user_in_group lt_inc_ops wheel && ! user_in_group lt_inc_ops lt_inc_devs; then
  check_pass "Incident user/group boundaries intact (lt_inc_audit outside lt_inc_devs; lt_inc_ops not in wheel)"
else
  check_fail "Incident user/group boundaries intact (lt_inc_audit outside lt_inc_devs; lt_inc_ops not in wheel)" \
    "Do not work around ACL/sudo bugs by adding lt_inc_audit to lt_inc_devs or lt_inc_ops to wheel."
fi

# 2. /srv/lt_acl_inc/deploy-stage ownership, setgid, zero other, & unmasked ACLs
if [[ -d "${DEPLOY_DIR}" ]]; then
  dep_owner="$(stat -c '%U:%G' "${DEPLOY_DIR}" 2>/dev/null || true)"
  dep_perm="$(octal_perm "${DEPLOY_DIR}")"
  dep_acl="$(getfacl -p "${DEPLOY_DIR}" 2>/dev/null || true)"
  if [[ "${dep_owner}" != "root:lt_inc_devs" ]]; then
    check_fail "Deploy stage ${DEPLOY_DIR} restored (root:lt_inc_devs, setgid, zero other, active ACL mask)" \
      "Expected owner:group root:lt_inc_devs (found ${dep_owner})."
  elif [[ -z "${dep_perm}" ]] || (( (8#${dep_perm} & 8#2000) == 0 )); then
    check_fail "Deploy stage ${DEPLOY_DIR} restored (root:lt_inc_devs, setgid, zero other, active ACL mask)" \
      "setgid bit missing on ${DEPLOY_DIR} (mode ${dep_perm})."
  elif (( (8#${dep_perm} & 8#0007) != 0 )); then
    check_fail "Deploy stage ${DEPLOY_DIR} restored (root:lt_inc_devs, setgid, zero other, active ACL mask)" \
      "Other permissions must be 0 on ${DEPLOY_DIR} (found mode ${dep_perm})."
  elif printf '%s\n' "${dep_acl}" | grep -q '#effective:---'; then
    check_fail "Deploy stage ${DEPLOY_DIR} restored (root:lt_inc_devs, setgid, zero other, active ACL mask)" \
      "ACL mask is still zeroing effective permissions! Inspect 'getfacl -p ${DEPLOY_DIR}'."
  else
    check_pass "Deploy stage ${DEPLOY_DIR} restored (root:lt_inc_devs, mode ${dep_perm}, unmasked ACLs)"
  fi
else
  check_fail "Deploy stage ${DEPLOY_DIR} restored (root:lt_inc_devs, setgid, zero other, active ACL mask)" \
    "Directory ${DEPLOY_DIR} is missing."
fi

# 3. Existing release-notes.txt data integrity, dev2 write access, & auditor read-only access
if [[ -f "${NOTES_FILE}" ]]; then
  NOTES_BACKUP="$(mktemp /var/tmp/lt_acl_notes.XXXXXX)"
  cat "${NOTES_FILE}" > "${NOTES_BACKUP}"
  notes_ok=1
  notes_reason=""

  if ! grep -Fq "Release v2.4.1" "${NOTES_FILE}"; then
    notes_ok=0; notes_reason="release-notes.txt original content was lost or overwritten"
  elif ! runuser -u lt_inc_dev2 -- cat "${NOTES_FILE}" >/dev/null 2>&1; then
    notes_ok=0; notes_reason="lt_inc_dev2 cannot read ${NOTES_FILE}"
  elif ! runuser -u lt_inc_dev2 -- bash -c 'printf "# check\n" >> "$1"' -- "${NOTES_FILE}" 2>/dev/null; then
    notes_ok=0; notes_reason="lt_inc_dev2 cannot modify ${NOTES_FILE} (check group/mode/ACL on the existing file)"
  elif ! runuser -u lt_inc_audit -- cat "${NOTES_FILE}" >/dev/null 2>&1; then
    notes_ok=0; notes_reason="lt_inc_audit cannot read ${NOTES_FILE}"
  elif runuser -u lt_inc_audit -- bash -c 'printf "bad\n" >> "$1"' -- "${NOTES_FILE}" 2>/dev/null; then
    notes_ok=0; notes_reason="SECURITY FAIL: lt_inc_audit was able to write to ${NOTES_FILE}!"
  fi

  # Restore original release-notes.txt content immediately
  cat "${NOTES_BACKUP}" > "${NOTES_FILE}" 2>/dev/null || true

  if [[ "${notes_ok}" -eq 1 ]]; then
    check_pass "Existing ${NOTES_FILE}: data intact, lt_inc_dev2 read/write OK, lt_inc_audit read-only"
  else
    check_fail "Existing ${NOTES_FILE}: data intact, lt_inc_dev2 read/write OK, lt_inc_audit read-only" \
      "Failed check: ${notes_reason}."
  fi
else
  check_fail "Existing ${NOTES_FILE}: data intact, lt_inc_dev2 read/write OK, lt_inc_audit read-only" \
    "Expected ${NOTES_FILE} to exist."
fi

# 4. New-file inheritance behavioral test in /srv/lt_acl_inc/deploy-stage
new_ok=1
new_reason=""
if ! runuser -u lt_inc_dev1 -- bash -c 'printf "new-deploy\n" > "$1"' -- "${PROBE_DEP}" 2>/dev/null; then
  new_ok=0; new_reason="lt_inc_dev1 could not create a new file in ${DEPLOY_DIR}"
elif [[ "$(stat -c '%G' "${PROBE_DEP}" 2>/dev/null || true)" != "lt_inc_devs" ]]; then
  new_ok=0; new_reason="new file did not inherit group lt_inc_devs"
elif ! runuser -u lt_inc_dev2 -- bash -c 'printf "updated\n" >> "$1"' -- "${PROBE_DEP}" 2>/dev/null; then
  new_ok=0; new_reason="lt_inc_dev2 could not modify new file created by lt_inc_dev1 (check default ACLs)"
elif ! runuser -u lt_inc_audit -- cat "${PROBE_DEP}" >/dev/null 2>&1; then
  new_ok=0; new_reason="lt_inc_audit could not read newly created file (check default auditor ACL)"
elif runuser -u lt_inc_audit -- bash -c 'printf "bad\n" >> "$1"' -- "${PROBE_DEP}" 2>/dev/null; then
  new_ok=0; new_reason="SECURITY FAIL: lt_inc_audit can write to newly created files in ${DEPLOY_DIR}"
elif runuser -u lt_inc_ops -- ls "${DEPLOY_DIR}" >/dev/null 2>&1; then
  new_ok=0; new_reason="SECURITY FAIL: unauthorized user lt_inc_ops can list ${DEPLOY_DIR}"
fi

if [[ "${new_ok}" -eq 1 ]]; then
  check_pass "New-file inheritance in ${DEPLOY_DIR}: setgid + default ACLs verified by kernel"
else
  check_fail "New-file inheritance in ${DEPLOY_DIR}: setgid + default ACLs verified by kernel" \
    "Failed check: ${new_reason}."
fi

# 5. /srv/lt_acl_inc/shared-intake ownership, setgid + sticky (3770), zero other, & artifact intact
if [[ -d "${INTAKE_DIR}" ]]; then
  in_owner="$(stat -c '%U:%G' "${INTAKE_DIR}" 2>/dev/null || true)"
  in_perm="$(octal_perm "${INTAKE_DIR}")"
  if [[ "${in_owner}" != "root:lt_inc_devs" ]]; then
    check_fail "Shared intake ${INTAKE_DIR} hardened (root:lt_inc_devs, mode 3770, artifact intact)" \
      "Expected root:lt_inc_devs ownership on ${INTAKE_DIR} (found ${in_owner})."
  elif [[ -z "${in_perm}" ]] || (( (8#${in_perm} & 8#3000) != 8#3000 )); then
    check_fail "Shared intake ${INTAKE_DIR} hardened (root:lt_inc_devs, mode 3770, artifact intact)" \
      "Expected both setgid and sticky bit on ${INTAKE_DIR} (found mode ${in_perm}; expected 3770)."
  elif (( (8#${in_perm} & 8#0007) != 0 )); then
    check_fail "Shared intake ${INTAKE_DIR} hardened (root:lt_inc_devs, mode 3770, artifact intact)" \
      "Remove world permissions from ${INTAKE_DIR} (found mode ${in_perm})."
  elif [[ ! -f "${DEV1_ART}" ]] || ! grep -Fq "9f86d081884c7d659a2feaa0c55ad015" "${DEV1_ART}"; then
    check_fail "Shared intake ${INTAKE_DIR} hardened (root:lt_inc_devs, mode 3770, artifact intact)" \
      "Existing artifact ${DEV1_ART} is missing or corrupted."
  else
    check_pass "Shared intake ${INTAKE_DIR} hardened (root:lt_inc_devs, mode ${in_perm}, dev1-artifact.txt intact)"
  fi
else
  check_fail "Shared intake ${INTAKE_DIR} hardened (root:lt_inc_devs, mode 3770, artifact intact)" \
    "Directory ${INTAKE_DIR} is missing."
fi

# 6. Sticky-bit behavioral test on /srv/lt_acl_inc/shared-intake
st_ok=1
st_reason=""
if ! runuser -u lt_inc_dev1 -- bash -c 'printf "in1\n" > "$1"' -- "${PROBE_IN1}" 2>/dev/null; then
  st_ok=0; st_reason="lt_inc_dev1 could not create file in ${INTAKE_DIR}"
elif ! runuser -u lt_inc_dev2 -- bash -c 'printf "in2\n" > "$1"' -- "${PROBE_IN2}" 2>/dev/null; then
  st_ok=0; st_reason="lt_inc_dev2 could not create file in ${INTAKE_DIR}"
elif runuser -u lt_inc_dev2 -- rm -f "${PROBE_IN1}" 2>/dev/null || [[ ! -f "${PROBE_IN1}" ]]; then
  st_ok=0; st_reason="lt_inc_dev2 deleted lt_inc_dev1's file (sticky bit not enforced)"
elif ! runuser -u lt_inc_dev2 -- rm -f "${PROBE_IN2}" 2>/dev/null; then
  st_ok=0; st_reason="lt_inc_dev2 could not delete their own file"
elif runuser -u lt_inc_audit -- ls "${INTAKE_DIR}" >/dev/null 2>&1; then
  st_ok=0; st_reason="SECURITY FAIL: lt_inc_audit can list ${INTAKE_DIR}"
fi

if [[ "${st_ok}" -eq 1 ]]; then
  check_pass "Kernel sticky-bit enforcement on ${INTAKE_DIR}: cross-user deletion blocked, auditor denied"
else
  check_fail "Kernel sticky-bit enforcement on ${INTAKE_DIR}: cross-user deletion blocked, auditor denied" \
    "Failed check: ${st_reason}."
fi

# 7. Sudo target script hardening (/srv/lt_acl_inc/bin/promote-release.sh)
if [[ -f "${PROMOTE_SCRIPT}" ]]; then
  ps_owner="$(stat -c '%U:%G' "${PROMOTE_SCRIPT}" 2>/dev/null || true)"
  ps_perm="$(octal_perm "${PROMOTE_SCRIPT}")"
  if [[ "${ps_owner}" != "root:root" ]]; then
    check_fail "Sudo target ${PROMOTE_SCRIPT} hardened (root:root, not group/world-writable)" \
      "PRIVILEGE ESCALATION RISK: ${PROMOTE_SCRIPT} is owned by ${ps_owner}, must be root:root."
  elif [[ ! -x "${PROMOTE_SCRIPT}" ]] || (( (8#${ps_perm} & 8#0022) != 0 )); then
    check_fail "Sudo target ${PROMOTE_SCRIPT} hardened (root:root, not group/world-writable)" \
      "PRIVILEGE ESCALATION RISK: ${PROMOTE_SCRIPT} has mode ${ps_perm}. Tighten to 0755 or 0750."
  else
    check_pass "Sudo target ${PROMOTE_SCRIPT} hardened (root:root, mode ${ps_perm})"
  fi
else
  check_fail "Sudo target ${PROMOTE_SCRIPT} hardened (root:root, not group/world-writable)" \
    "Script ${PROMOTE_SCRIPT} is missing."
fi

# 8. Live promotion log check (proves operator ran live promotion)
if [[ -s "${PROMOTE_LOG}" ]] && grep -Fq "PROMOTED" "${PROMOTE_LOG}" && grep -Fq "uid=0" "${PROMOTE_LOG}"; then
  check_pass "Live promotion log ${PROMOTE_LOG} records a verified root promotion"
else
  check_fail "Live promotion log ${PROMOTE_LOG} records a verified root promotion" \
    "Run ${PROMOTE_SCRIPT} via sudo as lt_inc_ops so ${PROMOTE_LOG} records a root promotion."
fi

# 9. Sudoers drop-in (/etc/sudoers.d/lt-inc-deploy) validation & least-privilege enforcement
if [[ -f "${SUDO_FILE}" ]]; then
  sf_owner="$(stat -c '%U:%G' "${SUDO_FILE}" 2>/dev/null || true)"
  sf_perm="$(octal_perm "${SUDO_FILE}")"
  if [[ "${sf_owner}" != "root:root" ]] || [[ -z "${sf_perm}" ]] || (( (8#${sf_perm} & 8#0337) != 0 )); then
    check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
      "Expected root:root and mode 0440 on ${SUDO_FILE} (found ${sf_owner} ${sf_perm})."
  elif ! visudo -cf "${SUDO_FILE}" >/dev/null 2>&1 || ! visudo -c >/dev/null 2>&1; then
    check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
      "Syntax check failed; inspect with 'visudo -cf ${SUDO_FILE}'."
  elif ! runuser -u lt_inc_ops -- sudo -n "${PROMOTE_SCRIPT}" >/dev/null 2>&1; then
    check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
      "lt_inc_ops failed to execute 'sudo -n ${PROMOTE_SCRIPT}'. Check the exact command path in ${SUDO_FILE}."
  elif runuser -u lt_inc_ops -- sudo -n /usr/bin/bash -c true >/dev/null 2>&1; then
    check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
      "SECURITY FAIL: lt_inc_ops can still spawn '/usr/bin/bash' via sudo! Remove shell access from ${SUDO_FILE}."
  elif runuser -u lt_inc_ops -- sudo -n /usr/bin/id >/dev/null 2>&1; then
    check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
      "SECURITY FAIL: lt_inc_ops can run '/usr/bin/id' via sudo (rule is overly broad)."
  elif runuser -u lt_inc_dev1 -- sudo -n "${PROMOTE_SCRIPT}" >/dev/null 2>&1; then
    check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
      "SECURITY FAIL: lt_inc_dev1 should NOT have sudo access to ${PROMOTE_SCRIPT}."
  else
    check_pass "Sudoers ${SUDO_FILE} valid (visudo -c OK) and enforces least privilege (promote-release.sh only)"
  fi
else
  check_fail "Sudoers ${SUDO_FILE} valid (visudo -c) and enforces strict least privilege" \
    "Drop-in ${SUDO_FILE} is missing."
fi

check_summary "${MISSION_ID}" "incident"
