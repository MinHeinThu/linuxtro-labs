#!/usr/bin/env bash
# check-build.sh — Per-criterion end-state & behavioral grading for 08-bash-ops-scripting (Build & Break).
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

MISSION_ID="08-bash-ops-scripting"
TARGET="/srv/lt_bashops/bin/lt-backup.sh"
APP_DATA="/srv/lt_bashops/app-data"
BACKUP_DIR="/srv/lt_bashops/backups"
LOG_FILE="/srv/lt_bashops/logs/backup.log"

CHECK_TMP="$(mktemp -d /var/tmp/lt_bashops_check.XXXXXX)"
LOG_BACKUP=""
LOG_EXISTED=0
if [[ -f "${LOG_FILE}" ]]; then
  LOG_EXISTED=1
fi

cleanup_check() {
  if [[ "${LOG_EXISTED}" -eq 1 && -n "${LOG_BACKUP}" && -f "${LOG_BACKUP}" ]]; then
    cp -p -- "${LOG_BACKUP}" "${LOG_FILE}" 2>/dev/null || true
  elif [[ "${LOG_EXISTED}" -eq 0 && -f "${LOG_FILE}" ]]; then
    rm -f -- "${LOG_FILE}" 2>/dev/null || true
  fi
  rm -rf -- "${CHECK_TMP}"
}
trap cleanup_check EXIT

write_sha256_file() {
  local dir="$1"
  local file="$2"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "${dir}" && sha256sum "${file}" > "${file}.sha256")
  else
    (cd "${dir}" && shasum -a 256 "${file}" > "${file}.sha256")
  fi
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    shasum -a 256 "$1" | awk '{print $1}'
  fi
}

verify_sha256_file() {
  local dir="$1"
  local file="$2"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "${dir}" && sha256sum -c "${file}" >/dev/null 2>&1)
  else
    (cd "${dir}" && shasum -a 256 -c "${file}" >/dev/null 2>&1)
  fi
}

octal_perm() {
  if stat -c '%a' "$1" >/dev/null 2>&1; then
    stat -c '%a' "$1"
  else
    stat -f '%Lp' "$1"
  fi
}

# 1. Script existence, shebang, executable, & negative permission check (not world-writable)
if [[ ! -f "${TARGET}" ]]; then
  check_fail "Script exists at ${TARGET}" \
    "Create the executable Bash script at ${TARGET} with a bash shebang and 0755 permissions."
else
  first_line="$(head -n 1 "${TARGET}")"
  perm="$(octal_perm "${TARGET}")"
  if [[ "${first_line}" != "#!"*bash* ]]; then
    check_fail "Script has valid bash shebang, execute bit, and safe permissions" \
      "First line should be #!/usr/bin/env bash (or #!/bin/bash)."
  elif [[ ! -x "${TARGET}" ]]; then
    check_fail "Script has valid bash shebang, execute bit, and safe permissions" \
      "Make ${TARGET} executable (e.g. chmod 755)."
  elif (( (8#${perm} & 2) != 0 )); then
    check_fail "Script is not world-writable (security check: current mode ${perm})" \
      "World-writable ops scripts allow privilege escalation. Tighten permissions (e.g. chmod 755)."
  else
    check_pass "Script exists at ${TARGET} with bash shebang and safe permissions (${perm})"
  fi
fi

# 2. Syntax check (bash -n)
if [[ -f "${TARGET}" ]] && bash -n "${TARGET}" 2>/dev/null; then
  check_pass "Syntax validation passed (bash -n)"
else
  check_fail "Syntax validation passed (bash -n)" \
    "Run 'bash -n ${TARGET}' to inspect and fix shell syntax errors."
fi

# 3. Strict mode (set -euo pipefail) & EXIT trap active
if [[ -f "${TARGET}" ]]; then
  active_code="$(grep -v '^[[:space:]]*#' "${TARGET}" || true)"
  has_e=0; has_u=0; has_pf=0; has_trap=0
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*e[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+errexit)([[:space:]]|$)' && has_e=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)(-[a-zA-Z]*u[a-zA-Z]*|-[a-zA-Z]*o[[:space:]]+nounset)([[:space:]]|$)' && has_u=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set([[:space:]]+[^#]*[[:space:]]|[[:space:]]+)-[a-zA-Z]*o[[:space:]]+pipefail([[:space:]]|$)' && has_pf=1
  printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*trap[[:space:]].*EXIT' && has_trap=1

  if [[ "${has_e}" -eq 1 && "${has_u}" -eq 1 && "${has_pf}" -eq 1 && "${has_trap}" -eq 1 ]]; then
    check_pass "Strict mode (set -euo pipefail) and EXIT trap are enabled"
  else
    missing=""
    [[ "${has_e}" -eq 0 ]] && missing="${missing} -e"
    [[ "${has_u}" -eq 0 ]] && missing="${missing} -u"
    [[ "${has_pf}" -eq 0 ]] && missing="${missing} pipefail"
    [[ "${has_trap}" -eq 0 ]] && missing="${missing} EXIT-trap"
    check_fail "Strict mode (set -euo pipefail) and EXIT trap are enabled" \
      "Missing active directive(s):${missing}. Check uncommented set/trap lines."
  fi
else
  check_fail "Strict mode (set -euo pipefail) and EXIT trap are enabled" \
    "Create ${TARGET} with set -euo pipefail and an EXIT trap for temporary files."
fi

# 4. Negative security / anti-cheat check (no eval, no global set +e/+u)
if [[ -f "${TARGET}" ]]; then
  active_code="$(grep -v '^[[:space:]]*#' "${TARGET}" || true)"
  if printf '%s\n' "${active_code}" | grep -Eq '(^|[[:space:];|&])eval[[:space:]]'; then
    check_fail "No unsafe eval or disabled strict-mode workarounds" \
      "Avoid eval in production shell scripts; use proper quoting and arrays."
  elif printf '%s\n' "${active_code}" | grep -Eq '^[[:space:]]*set[[:space:]]+\+[a-zA-Z]*[eu]'; then
    check_fail "No unsafe eval or disabled strict-mode workarounds" \
      "Do not disable strict mode with set +e or set +u; handle edge cases cleanly."
  else
    check_pass "No unsafe eval or disabled strict-mode workarounds"
  fi
else
  check_fail "No unsafe eval or disabled strict-mode workarounds" \
    "Script ${TARGET} does not exist yet."
fi

# 5. Live VM backup state (/srv/lt_bashops/backups & backup.log)
shopt -s nullglob
live_archives=( "${BACKUP_DIR}"/backup-*.tar.gz )
live_count="${#live_archives[@]}"

if [[ "${live_count}" -ge 1 && "${live_count}" -le 3 \
      && ! -e "${BACKUP_DIR}/backup-20250101-010000.tar.gz" \
      && ! -e "${BACKUP_DIR}/backup-20250102-010000.tar.gz" ]]; then
  newest_live=""
  for arc in "${live_archives[@]}"; do
    if [[ -z "${newest_live}" || "${arc}" -nt "${newest_live}" ]]; then
      newest_live="${arc}"
    fi
  done
  newest_base="$(basename "${newest_live}")"
  if [[ "${newest_base}" == backup-202501* ]]; then
    check_fail "Live backup archive, checksum, retention, and log verified in ${BACKUP_DIR}" \
      "No fresh backup archive found in ${BACKUP_DIR}. Run your script against ${APP_DATA} ${BACKUP_DIR}."
  elif [[ ! -f "${newest_live}.sha256" ]] || ! verify_sha256_file "${BACKUP_DIR}" "${newest_base}.sha256"; then
    check_fail "Live backup archive, checksum, retention, and log verified in ${BACKUP_DIR}" \
      "Checksum verification failed for ${newest_base}.sha256 inside ${BACKUP_DIR}."
  else
    mkdir -p "${CHECK_TMP}/live_extract"
    if tar -xzf "${newest_live}" -C "${CHECK_TMP}/live_extract" 2>/dev/null; then
      f1="$(find "${CHECK_TMP}/live_extract" -type f -name 'monthly report 2026.csv' | head -n 1 || true)"
      f2="$(find "${CHECK_TMP}/live_extract" -type f -name 'ops checklist (prod).txt' | head -n 1 || true)"
      f3="$(find "${CHECK_TMP}/live_extract" -type f -name 'client summary.json' | head -n 1 || true)"

      if [[ -n "${f1}" && -n "${f2}" && -n "${f3}" \
            && "$(sha256_of "${f1}")" == "$(sha256_of "${APP_DATA}/monthly report 2026.csv")" \
            && "$(sha256_of "${f2}")" == "$(sha256_of "${APP_DATA}/ops checklist (prod).txt")" \
            && "$(sha256_of "${f3}")" == "$(sha256_of "${APP_DATA}/exports/client summary.json")" ]]; then
        if [[ -f "${LOG_FILE}" ]] && grep -Fq "OK" "${LOG_FILE}" && grep -Fq "${newest_base}" "${LOG_FILE}"; then
          check_pass "Live backup (${newest_base}), retention (${live_count}/3), checksum, content hashes, and log verified"
        else
          check_fail "Live backup archive, checksum, retention, and log verified in ${BACKUP_DIR}" \
            "Archive verified, but ${LOG_FILE} is missing an 'OK' entry mentioning ${newest_base}."
        fi
      else
        check_fail "Live backup archive, checksum, retention, and log verified in ${BACKUP_DIR}" \
          "Extracted archive contents did not match all files (including filenames with spaces) in ${APP_DATA}."
      fi
    else
      check_fail "Live backup archive, checksum, retention, and log verified in ${BACKUP_DIR}" \
        "Could not extract ${newest_live} with tar -xzf."
    fi
  fi
else
  check_fail "Live backup archive, checksum, retention, and log verified in ${BACKUP_DIR}" \
    "Expected 1..3 archives in ${BACKUP_DIR} with oldest seeded backups pruned (found ${live_count}). Run your script against ${APP_DATA} ${BACKUP_DIR}."
fi

# Preserve learner's real backup.log before running isolated behavioral tests
if [[ -f "${LOG_FILE}" ]]; then
  LOG_BACKUP="${CHECK_TMP}/backup.log.orig"
  cp -p -- "${LOG_FILE}" "${LOG_BACKUP}"
fi

# 6. Behavioral Test: Paths & filenames with spaces + auto-created DEST_DIR + empty-dest edge case
if [[ -x "${TARGET}" ]]; then
  src_sp="${CHECK_TMP}/src with spaces"
  dest_sp="${CHECK_TMP}/dest with spaces"
  mkdir -p "${src_sp}/sub folder"
  printf 'col1,col2\nalpha,100\n' > "${src_sp}/Q4 Report 2026.csv"
  printf 'mode=strict\n' > "${src_sp}/sub folder/prod config (v2).conf"

  if "${TARGET}" "${src_sp}" "${dest_sp}" 3 >/dev/null 2>&1; then
    sp_archives=( "${dest_sp}"/backup-*.tar.gz )
    if [[ "${#sp_archives[@]}" -eq 1 ]]; then
      sp_arc="${sp_archives[0]}"
      sp_base="$(basename "${sp_arc}")"
      mkdir -p "${CHECK_TMP}/sp_extract"
      if [[ -f "${sp_arc}.sha256" ]] \
         && verify_sha256_file "${dest_sp}" "${sp_base}.sha256" \
         && tar -xzf "${sp_arc}" -C "${CHECK_TMP}/sp_extract" 2>/dev/null; then
        ef1="$(find "${CHECK_TMP}/sp_extract" -type f -name 'Q4 Report 2026.csv' | head -n 1 || true)"
        ef2="$(find "${CHECK_TMP}/sp_extract" -type f -name 'prod config (v2).conf' | head -n 1 || true)"
        if [[ -n "${ef1}" && -n "${ef2}" \
              && "$(sha256_of "${ef1}")" == "$(sha256_of "${src_sp}/Q4 Report 2026.csv")" \
              && "$(sha256_of "${ef2}")" == "$(sha256_of "${src_sp}/sub folder/prod config (v2).conf")" ]]; then
          check_pass "Behavioral test: space-safe paths/filenames, auto-created dest, checksum, and integrity"
        else
          check_fail "Behavioral test: space-safe paths/filenames, auto-created dest, checksum, and integrity" \
            "Extracted files from space-named source/dest did not match original checksums."
        fi
      else
        check_fail "Behavioral test: space-safe paths/filenames, auto-created dest, checksum, and integrity" \
          "Archive or relative .sha256 verification failed when paths contain spaces."
      fi
    else
      check_fail "Behavioral test: space-safe paths/filenames, auto-created dest, checksum, and integrity" \
        "Expected 1 backup-*.tar.gz in '${dest_sp}', found ${#sp_archives[@]}."
    fi
  else
    check_fail "Behavioral test: space-safe paths/filenames, auto-created dest, checksum, and integrity" \
      "Script failed when SRC_DIR or DEST_DIR contains spaces or when DEST_DIR is initially empty. Debug with 'bash -x'."
  fi
else
  check_fail "Behavioral test: space-safe paths/filenames, auto-created dest, checksum, and integrity" \
    "Make ${TARGET} executable before running behavioral tests."
fi

# 7. Behavioral Test: Retention pruning (KEEP_COUNT=2) including companion .sha256 cleanup
if [[ -x "${TARGET}" ]]; then
  ret_dest="${CHECK_TMP}/ret_dest"
  ret_seed="${CHECK_TMP}/ret_seed"
  mkdir -p "${ret_dest}" "${ret_seed}"
  printf 'seed\n' > "${ret_seed}/dummy.txt"
  for day in 01 02 03 04 05; do
    a="backup-202501${day}-000000.tar.gz"
    tar -czf "${ret_dest}/${a}" -C "${ret_seed}" dummy.txt
    write_sha256_file "${ret_dest}" "${a}"
    touch -t "202501${day}0000" "${ret_dest}/${a}" "${ret_dest}/${a}.sha256"
  done

  if "${TARGET}" "${ret_seed}" "${ret_dest}" 2 >/dev/null 2>&1; then
    rem_archives=( "${ret_dest}"/backup-*.tar.gz )
    rem_sums=( "${ret_dest}"/backup-*.tar.gz.sha256 )
    if [[ "${#rem_archives[@]}" -eq 2 && "${#rem_sums[@]}" -eq 2 \
          && ! -e "${ret_dest}/backup-20250101-000000.tar.gz" \
          && ! -e "${ret_dest}/backup-20250104-000000.tar.gz" \
          && ! -e "${ret_dest}/backup-20250104-000000.tar.gz.sha256" \
          && -f "${ret_dest}/backup-20250105-000000.tar.gz" ]]; then
      check_pass "Behavioral test: retention policy keeps newest KEEP_COUNT=2 and prunes old archives + .sha256"
    else
      check_fail "Behavioral test: retention policy keeps newest KEEP_COUNT=2 and prunes old archives + .sha256" \
        "Expected exactly 2 .tar.gz and 2 .sha256 files remaining (found ${#rem_archives[@]} archives, ${#rem_sums[@]} checksums)."
    fi
  else
    check_fail "Behavioral test: retention policy keeps newest KEEP_COUNT=2 and prunes old archives + .sha256" \
      "Script exited non-zero during retention pruning test with KEEP_COUNT=2."
  fi
else
  check_fail "Behavioral test: retention policy keeps newest KEEP_COUNT=2 and prunes old archives + .sha256" \
    "Make ${TARGET} executable before running behavioral tests."
fi

# 8. Behavioral Test: Negative input validation & non-zero exit codes
if [[ -x "${TARGET}" ]]; then
  val_ok=1
  val_reason=""

  rc1=0
  err1="$("${TARGET}" 2>&1 >/dev/null)" || rc1=$?
  if [[ "${rc1}" -eq 0 || -z "${err1}" ]]; then
    val_ok=0
    val_reason="missing-args should exit non-zero and write to stderr"
  fi

  bad_dest="${CHECK_TMP}/bad_dest"
  mkdir -p "${bad_dest}"
  if "${TARGET}" "${CHECK_TMP}/does_not_exist_999" "${bad_dest}" >/dev/null 2>&1; then
    val_ok=0
    val_reason="non-existent SRC_DIR exited 0 instead of failing"
  fi
  bad_files=( "${bad_dest}"/* )
  if [[ "${#bad_files[@]}" -ne 0 ]]; then
    val_ok=0
    val_reason="failing run left partial output inside DEST_DIR"
  fi

  if "${TARGET}" "${APP_DATA}" "${bad_dest}" 0 >/dev/null 2>&1 \
     || "${TARGET}" "${APP_DATA}" "${bad_dest}" abc >/dev/null 2>&1; then
    val_ok=0
    val_reason="invalid KEEP_COUNT (0 or abc) exited 0 instead of failing"
  fi

  if [[ "${val_ok}" -eq 1 ]]; then
    check_pass "Negative validation: rejects missing args, missing SRC_DIR, and invalid KEEP_COUNT loudly"
  else
    check_fail "Negative validation: rejects missing args, missing SRC_DIR, and invalid KEEP_COUNT loudly" \
      "Failed case: ${val_reason}."
  fi
else
  check_fail "Negative validation: rejects missing args, missing SRC_DIR, and invalid KEEP_COUNT loudly" \
    "Make ${TARGET} executable before running validation tests."
fi

# 9. Zero leftover temp directories (/var/tmp/lt_bashops_tmp.*)
leaked_tmp=( /var/tmp/lt_bashops_tmp.* )
if [[ "${#leaked_tmp[@]}" -eq 0 ]]; then
  check_pass "Zero leaked temporary directories under /var/tmp/lt_bashops_tmp.*"
else
  check_fail "Zero leaked temporary directories under /var/tmp/lt_bashops_tmp.*" \
    "Found ${#leaked_tmp[@]} leftover temp path(s) in /var/tmp. Ensure EXIT trap cleans temp dirs and remove stale leftovers."
fi

check_summary "${MISSION_ID}" "build"
