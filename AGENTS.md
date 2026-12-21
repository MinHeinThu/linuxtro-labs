# AGENTS.md — linuxtro-labs Operating Contract

> **Purpose:** Real-VM Infrastructure Engineering lab workbench built around a 1-year career progression.
> **Rule #0:** Build in **small fractions** (one tiny, testable deliverable per step). Do **not** over-engineer or bulk-generate content.

## 0. Token Budget & Scope Lock (Mandatory)

- **Start every session by reading ONLY `docs/status.md`** (~25 lines). Do **not** scan the repo, list all missions, or read `README.md` / `design/` unless the current fraction explicitly needs them.
- **Load only what the current fraction touches:**
  - VM setup (Fraction 2) → `vm/` only.
  - CLI work (Fraction 3) → `cli/` only.
  - Mission work (Fractions 4–9) → `.agents/skills/build-mission/SKILL.md` + `cli/lib/grading.sh` + the **single** target mission directory only.
  - Web viewer (Fraction 10) → `design/tokens.css` + `design/UI_DESIGN.md` + `web/` only.
- **Targeted checks only:** Run `shellcheck` or tests only on files you created/edited.
- **Stop at the fraction boundary:** Update `docs/status.md` (keep under 30 lines), commit explicit paths only, and **stop** — never chain the next fraction unless explicitly asked.

## 1. Career Progression (One Stage at a Time)

1. **Stage 1 — On-Prem / Bare-Metal & Linux Systems** (`missions/stage1-linux/`)
   - Real Rocky Linux 9/10 VM on UTM (full kernel, `systemd`, `firewalld`, `SELinux`, extra virtual disk or isolated loop devices).
   - Lab engine: `cli/lt-lab` (native shell/Go runner inside the VM).
   - Core missions (6): Systemd/Service Ops, Storage/LVM Survival, Networking/Firewall, Web/TLS/SELinux, Boot/Recovery/Backup, Performance/Crash Triage.
2. **Stage 2 — DevOps** (`missions/stage2-devops/`) — *start only after Stage 1 is tested on VM*
   - Git recovery/workflows, rootless Podman/Docker, Bash & Ansible automation of Stage 1 servers, CI/CD, Prometheus/logging.
3. **Stage 3 — Cloud Infrastructure** (`missions/stage3-cloud/`) — *start only after Stage 2*
   - Terraform IaC, Cloud VPC/IAM/Storage, local `k3s`/Kubernetes troubleshooting.
4. **Stage 4 — Backend / Software Engineer (Go)** (`missions/stage4-backend-go/`) — *start only after Stage 3*
   - Real Go HTTP API + PostgreSQL + concurrency/race debugging + deploy onto Stage 1–3 infra.
   - Lab engine: native `go test -race` (do **not** force `lt-lab` onto Go labs).

## 2. Hard Anti-Regression Rules (Never Repeat Legacy Copy-Paste Mistakes)

1. **No copy-paste command chains.** Never write 500–1,600 character `&&`-chained shell one-liners as learner tasks.
2. **Symptom-only incident tickets.** `03-incident.md` must describe only the observable **symptom**, environment scope, and **acceptance criteria** — never leak root causes, broken file lines, or fix commands.
3. **Zero raw script spoilers.** Never display raw `setup-*.sh`, `break-*.sh`, or `check-*.sh` source to the learner in docs or UI. Scripts run silently via `lt-lab`.
4. **No fake Predict boxes or magic echo validators.** Never grade with `echo "FOO_OK"` or `output.includes("FOO_OK")`.
5. **Per-criterion end-state checks.** Every `check-*.sh` must inspect real VM state and output individual `[PASS]` / `[FAIL]` lines with a non-spoiler diagnostic clue on failure. Include data-integrity checks (checksums) and negative security checks (e.g., fail if SELinux was disabled) where applicable.
6. **Progressive scaffolding for beginners (4-Stage Loop).** Every mission follows:
   - `01-discover.md` — concise mental model + 3–4 tiny atomic inspection commands ("what to read in the output").
   - `02-blueprint.md` — build from spec + tool palette (no copy-paste solution).
   - `hints.json` — **4-Tier Unstuck Ladder**: Tier 1 (where to look) → Tier 2 (which tool/gotcha) → Tier 3 (fill-in-the-blank command skeleton) → Tier 4 (full step reference, marks step assisted).
   - `break-built.sh` — Stage 3: secretly break what the learner just built.
   - `03-incident.md` + `setup-incident.sh` — Stage 4: cold unfamiliar broken VM.
   - `postmortem.md` — root cause + production prevention (unlocked after pass).
7. **Real VM verification mandatory.** Every mission script must pass `shellcheck` and be verified on a real Rocky Linux 9/10 VM:
   `setup -> check (FAIL) -> manual fix -> check (PASS) -> clean (zero leftovers)`.
8. **80/20 focus rule.** Prioritize hands-on VM engineering over UI/framework work. Do not build `web/` until Stage 1 Missions 01–02 are proven on the UTM VM.
9. **English-only in terminal/CLI mission files.** All `mission.json`, `01-discover.md`, `02-blueprint.md`, `03-incident.md`, `hints.json`, `postmortem.md`, and script outputs must be written in clear, plain beginner-friendly **English** (Myanmar Unicode shaping renders broken in Linux/SSH terminals).

## 3. VM Safety Rules (Hard)

- Never touch the host OS disk (`/dev/vda`, `/dev/sda`) or overwrite `/etc/fstab` destructively.
- Storage labs must use a dedicated secondary lab disk (explicitly detected/verified empty or tagged) or isolated loop devices backed by `/var/tmp/lt_*`.
- Never run `losetup -D` (`--detach-all`); detach only tracked loop devices created by the mission.
- Never run broad `rm -rf` on system paths (`/`, `/etc`, `/var`, `/usr`, `/home`, `/srv`). Always scope paths to mission-specific prefixes (e.g., `/var/tmp/lt_*`, `/srv/lt_*`, `lt-*.service`).
- Every mission must have an idempotent `clean.sh` that removes all services, mounts, LVM/loop objects, firewall rules, users, and temp files it created.

## 4. Visual Design (When `web/` Is Built Later)

- Always reuse `design/tokens.css` (exact Systems Monograph light/dark palette + `Newsreader` / `Noto Sans Myanmar` / `Geist Mono` fonts from `linuxtro`) and follow `design/UI_DESIGN.md` (3 screens only, flat hairline surfaces, zero shadows/gradients, shared `localStorage["linuxtro-theme"]`).

## 5. Small-Fraction Workflow

- Work on **one small fraction at a time** (e.g., CLI MVP only, or 1 mission only).
- Keep commits small, focused, and Conventional Commits (`chore:`, `feat(cli):`, `feat(stage1):`).
- Stop cleanly at the end of each fraction so the user can test on their UTM Rocky Linux VM before moving on.
