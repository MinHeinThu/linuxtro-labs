#!/usr/bin/env bash
# cli/lib/grading.sh — Shared per-criterion end-state grading helpers for linuxtro-labs.
# Never use silent `&&` chains or magic echo strings; every requirement gets its own
# [PASS] / [FAIL] line with a non-spoiler diagnostic clue.

LT_PASS_COUNT=0
LT_FAIL_COUNT=0

if [[ -t 1 ]]; then
  _LT_C_GREEN=$'\033[0;32m'
  _LT_C_RED=$'\033[0;31m'
  _LT_C_YELLOW=$'\033[0;33m'
  _LT_C_DIM=$'\033[0;90m'
  _LT_C_RESET=$'\033[0m'
else
  _LT_C_GREEN=""
  _LT_C_RED=""
  _LT_C_YELLOW=""
  _LT_C_DIM=""
  _LT_C_RESET=""
fi

check_pass() {
  local msg="$1"
  LT_PASS_COUNT=$((LT_PASS_COUNT + 1))
  printf '%s[PASS]%s %s\n' "${_LT_C_GREEN}" "${_LT_C_RESET}" "${msg}"
}

check_fail() {
  local msg="$1"
  local clue="${2:-}"
  LT_FAIL_COUNT=$((LT_FAIL_COUNT + 1))
  printf '%s[FAIL]%s %s\n' "${_LT_C_RED}" "${_LT_C_RESET}" "${msg}"
  if [[ -n "${clue}" ]]; then
    printf '       %s-> Hint: %s%s\n' "${_LT_C_YELLOW}" "${clue}" "${_LT_C_RESET}"
  fi
}

check_info() {
  local msg="$1"
  printf '%s[INFO]%s %s\n' "${_LT_C_DIM}" "${_LT_C_RESET}" "${msg}"
}

check_summary() {
  local mission_id="$1"
  local phase="${2:-build}"
  local total=$((LT_PASS_COUNT + LT_FAIL_COUNT))

  printf '\n'
  if [[ "${total}" -eq 0 ]]; then
    printf '%s[FAIL]%s No checks executed for %s (%s).\n' "${_LT_C_RED}" "${_LT_C_RESET}" "${mission_id}" "${phase}"
    return 1
  fi

  if [[ "${LT_FAIL_COUNT}" -eq 0 ]]; then
    printf '%s==> ALL CHECKS PASSED (%d/%d)%s — %s [%s]\n' \
      "${_LT_C_GREEN}" "${LT_PASS_COUNT}" "${total}" "${_LT_C_RESET}" "${mission_id}" "${phase}"
    return 0
  else
    printf '%s==> %d/%d CHECKS PASSED (%d failed)%s — %s [%s]\n' \
      "${_LT_C_RED}" "${LT_PASS_COUNT}" "${total}" "${LT_FAIL_COUNT}" "${_LT_C_RESET}" "${mission_id}" "${phase}"
    return 1
  fi
}
