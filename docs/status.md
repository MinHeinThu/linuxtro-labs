# Current Status (Keep Under 30 Lines)

- **Active Stage:** Stage 1 — On-Prem / Bare-Metal & Linux Systems (UTM Rocky Linux 9/10)
- **Current Fraction:** Fractions 1–11 complete → **Next: Run `sudo bash vm/verify-stage1.sh` on UTM VM & master Stage 1 cold before Stage 2 (DevOps)**
- **Last Completed:** Fraction 11 (`linuxtro-labs` CI + `linuxtro` Cloudflare Pages `/labs/` deploy wiring)

## Fraction Queue (Do ONE Per Fresh Session)
- [x] **Fraction 1:** Repo foundation + Systems Monograph design lock + token-saving structure
- [x] **Fraction 2:** UTM Rocky Linux 9/10 setup guide & `vm/bootstrap.sh`
- [x] **Fraction 3:** `cli/lt-lab` MVP + `cli/lib/grading.sh` + `_smoke-test`
- [x] **Fraction 4:** Stage 1 · Mission `01-systemd-service-ops`
- [x] **Fraction 5:** Stage 1 · Mission `02-storage-lvm-survival`
- [x] **Fraction 6:** Stage 1 · Mission `03-networking-firewall`
- [x] **Fraction 7:** Stage 1 · Mission `04-web-tls-selinux`
- [x] **Fraction 8:** Stage 1 · Mission `05-boot-recovery-backup`
- [x] **Fraction 9:** Stage 1 · Mission `06-perf-crash-triage` + `playbook/`
- [x] **Fraction 10:** Lightweight `web/` viewer (`design/tokens.css` + `design/UI_DESIGN.md`)
- [x] **Fraction 11:** Wire `dist/labs/` deploy into `linuxtro` Cloudflare Pages workflow

## Target Reference Docs (Load ONLY When Needed)
- UI styling/layout (Fraction 10 only): `design/tokens.css`, `design/UI_DESIGN.md`
- Mission authoring (Fractions 4–9): `.agents/skills/build-mission/SKILL.md`
