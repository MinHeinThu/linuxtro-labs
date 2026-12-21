---
name: build-mission
description: >-
  Author ONE real-VM Infrastructure Engineering mission in linuxtro-labs under a
  strict token budget (symptom-only ticket, 4-stage loop, 4-tier unstuck hints,
  per-criterion grading scripts, shellcheck, commit, and stop).
---

# Build One Mission (Strict Token Budget)

Work on **ONE mission directory only** per fresh conversation (e.g., `missions/stage1-linux/01-systemd-service-ops`).

## 1. Token Budget (Read ONLY These)
- Read `docs/status.md` (1 small file).
- Read `cli/lib/grading.sh` (only the helper signatures).
- Read files inside the **single target mission directory** (if updating).
- **Do NOT** read other completed missions, `design/`, `web/`, or unrelated repo files.

## 2. Required Mission Files (Plain Beginner-Friendly English Only)
Inside `missions/<stage>/<mission-id>/` (English only — Myanmar script breaks in Linux terminals):
1. `mission.json` — id, titleEn, stage, summaryEn, referenceLinks (to `linuxtro`), estimatedMinutes.
2. `01-discover.md` — concise English mental model (10–15 min max) + 3–4 tiny atomic inspection commands with "what to read in the output". Never a 2,500-word essay.
3. `02-blueprint.md` — real build requirements spec + Tool Palette (no copy-paste solution chain).
4. `03-incident.md` — **Symptom-Only** on-call ticket (symptom, environment scope, acceptance criteria). Zero root-cause or file-line spoilers.
5. `hints.json` — **4-Tier Unstuck Ladder** for `build` and `incident` (`tier1` where to look, `tier2` tool & gotcha, `tier3` fill-in-the-blank command skeleton, `tier4` reference step).
6. `postmortem.md` — root cause analysis, under-the-hood mechanism, and production prevention (shown only after pass).
7. `scripts/` — `setup-build.sh`, `check-build.sh`, `break-built.sh`, `setup-incident.sh`, `check-incident.sh`, `clean.sh`.
   - Every `check-*.sh` must source `cli/lib/grading.sh` and print per-criterion `[PASS]` / `[FAIL]` with non-spoiler clues (plus checksum / negative security checks where applicable).
   - Never touch `/dev/vda`, `/dev/sda`, or host `/etc/fstab`; scope all temp paths to `/var/tmp/lt_<mission>*` or `/srv/lt_<mission>*`.

## 3. Targeted Validation & Stop
1. Run `shellcheck` **only** on the target mission's `scripts/*.sh`.
2. Update `docs/status.md` (1–2 lines only; keep under 30 lines).
3. Stage **explicit paths only** (`missions/<stage>/<id>` and `docs/status.md`), commit with `feat(stage1): add <mission-id> mission`, and **STOP**.
4. Give the user the exact 4 commands to verify on their UTM Rocky Linux VM (`start` → `check` FAIL → fix → `check` PASS → `break` → `clean`).
