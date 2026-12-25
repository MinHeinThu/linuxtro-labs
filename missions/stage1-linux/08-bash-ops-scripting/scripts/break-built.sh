#!/usr/bin/env bash
# break-built.sh — Stage 3: inject realistic ops regressions into the learner's Stage 2 script & backups.
set -euo pipefail

TARGET="/srv/lt_bashops/bin/lt-backup.sh"
BACKUP_DIR="/srv/lt_bashops/backups"

if [[ ! -f "${TARGET}" ]]; then
  printf 'ERROR: %s not found. Complete Stage 2 Build before running break.\n' "${TARGET}" >&2
  exit 1
fi

# 1. Simulate a careless debug edit that commented out strict mode and EXIT trap.
TMP_EDIT="$(mktemp /var/tmp/lt_bashops_break.XXXXXX)"
trap 'rm -f -- "${TMP_EDIT}"' EXIT

sed -E \
  -e 's/^([[:space:]]*set[[:space:]]+-.*)/# temp debug: \1/' \
  -e 's/^([[:space:]]*trap[[:space:]].*EXIT.*)/# temp debug: \1/' \
  "${TARGET}" > "${TMP_EDIT}"
mv -- "${TMP_EDIT}" "${TARGET}"

# 2. Break permissions (removed execute bit + world-writable security regression).
chmod 0666 "${TARGET}"

# 3. Leave a leaked staging directory in /var/tmp.
mkdir -p /var/tmp/lt_bashops_tmp.leaked_9042
printf 'partial archive state\n' > /var/tmp/lt_bashops_tmp.leaked_9042/partial.tmp

# 4. Seed stale archives violating retention and corrupt the newest checksum file.
mkdir -p "${BACKUP_DIR}"
SEED_TMP="$(mktemp -d /var/tmp/lt_bashops_bseed.XXXXXX)"
trap 'rm -rf -- "${TMP_EDIT}" "${SEED_TMP}"' EXIT
printf 'stale backup\n' > "${SEED_TMP}/stale.txt"

write_sha256_file() {
  local dir="$1"
  local file="$2"
  if command -v sha256sum >/dev/null 2>&1; then
    (cd "${dir}" && sha256sum "${file}" > "${file}.sha256")
  else
    (cd "${dir}" && shasum -a 256 "${file}" > "${file}.sha256")
  fi
}

for day in 01 02 03; do
  old_arc="backup-202401${day}-000000.tar.gz"
  tar -czf "${BACKUP_DIR}/${old_arc}" -C "${SEED_TMP}" stale.txt
  write_sha256_file "${BACKUP_DIR}" "${old_arc}"
  touch -t "202401${day}0000" "${BACKUP_DIR}/${old_arc}" "${BACKUP_DIR}/${old_arc}.sha256"
done

shopt -s nullglob
newest_sum=""
for sumf in "${BACKUP_DIR}"/backup-*.tar.gz.sha256; do
  if [[ -z "${newest_sum}" || "${sumf}" -nt "${newest_sum}" ]]; then
    newest_sum="${sumf}"
  fi
done
if [[ -n "${newest_sum}" && -f "${newest_sum}" ]]; then
  arc_name="$(basename "${newest_sum}" .sha256)"
  printf '0000000000000000000000000000000000000000000000000000000000000000  %s\n' "${arc_name}" > "${newest_sum}"
fi
