# Current Status (Keep Concise — Single Source of Truth for Fresh Chats)

- **Active Stage:** Stage 1 — On-Prem / Bare-Metal & Linux Systems (Rocky Linux 10.3 `aarch64` on UTM, `SELinux Enforcing`, SSH host `lmslab`)
- **Completed:** Fractions 1–11 (CLI `lt-lab`, Stage 1 Missions `01`–`06` verified 6/6 on UTM VM, `playbook/`, Systems Monograph `web/` viewer deployed at `/labs/`)
- **Current Focus:** **Stage 1B Expansion — Missions `07`–`12`** (1 atomic Conventional Commit per mission, English-only CLI docs, zero spoilers, per-criterion `[PASS]`/`[FAIL]` grading, then update `vm/verify-stage1.sh` and rebuild `web/`)

## Next Queue (Build One Atomic Commit Per Mission)
- [x] **Mission 07 (`07-cli-log-forensics`):** Must-understand CLI tools (`find`, `grep -E`, `awk`, `sed`, `sort | uniq -c`, `cut`, `jq`, pipes & `2>&1`) — log & file forensics + safe config repair *(authored; ready for UTM VM verification)*.
- [x] **Mission 08 (`08-bash-ops-scripting`):** Production Bash scripting (`set -euo pipefail`, quoting `"$var"`, exit codes, `trap`, `bash -x`) — write & debug a broken ops maintenance script *(verified on UTM VM)*.
- [x] **Mission 09 (`09-users-sudo-acls`):** Multi-team shared folders (`setgid`, sticky bit, `setfacl`/`getfacl`), groups, and least-privilege `/etc/sudoers.d/` rules verified via `visudo -c` *(verified on UTM VM)*.
- [x] **Mission 10 (`10-ssh-hardening-audit`):** Real `sshd` hardening (`PermitRootLogin no`, key-only auth, `AllowUsers`, `sshd -t`/`sshd -T`) using an **isolated secondary `sshd` instance on port `2222`** (NEVER touch host port 22 or lock out `ssh lmslab`) *(verified on UTM VM)*.
- [x] **Mission 11 (`11-disk-inodes-openfiles-sysctl`):** Hidden disk-full outage (deleted-but-open log file found via `lsof`/`/proc/<pid>/fd`), inode exhaustion (`df -i`), and persistent `/etc/sysctl.d/` tuning *(authored; ready for UTM VM verification)*.
- [x] **Mission 12 (`12-stage1-capstone-outage`):** Stage 1 Boss Fight — combined multi-layer outage (Storage/LVM + Systemd + Firewalld + Nginx/SELinux + Broken Ops Script) on one VM *(authored; ready for UTM VM verification)*.
- [ ] **Wrap-up:** Update `vm/verify-stage1.sh` for all 12 missions, run `web/` `npm run build` anti-spoiler check, verify `6` → `12` missions bundled.

## Career Roadmap (Do NOT Start Next Stage Until Current Stage Is Mastered Cold)
- **Stage 1:** On-Prem / Bare-Metal & Linux Systems (`01`–`12`) ← **ACTIVE**
- **Stage 2:** DevOps (Git, rootless Podman/Docker, Bash/Ansible automating Stage 1 servers, CI/CD, Prometheus)
- **Stage 3:** Cloud Infrastructure (Terraform IaC, Cloud VPC/IAM/Storage, local `k3s`/Kubernetes)
- **Stage 4:** Backend / Software Engineer (Go APIs + Postgres + `go test -race`, deployed onto Stage 1–3 infra)

## Target Reference Docs (Load ONLY When Needed)
- Mission authoring rules: `.agents/skills/build-mission/SKILL.md` + `cli/lib/grading.sh`
- UI styling/layout (`web/` only): `design/tokens.css`, `design/UI_DESIGN.md`
