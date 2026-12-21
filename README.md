# linuxtro-labs

Real-VM Infrastructure Engineering labs designed around a **1-year hands-on career path** — built for genuine troubleshooting on **Rocky Linux 9/10 (UTM)** rather than copy-paste command worksheets.

> **Reference Books:** Deep textbook explanations stay in the separate `linuxtro` repository. This repo is the hands-on engineering workbench (`lt-lab` CLI + real VM missions). Later, an optional lightweight static viewer in `web/` can deploy alongside the reference site at `https://linuxtro.pages.dev/labs/`.

---

## 1-Year Career Track

| Months | Stage | Focus | Lab Engine |
|---|---|---|---|
| 1–3 | **Stage 1 · On-Prem & Linux Systems** | Services (`systemd`), Storage/LVM/XFS, Networking/`firewalld`, Nginx/TLS/SELinux, Boot/Backup, Performance Triage | `lt-lab` CLI on Rocky Linux UTM VM |
| 4–6 | **Stage 2 · DevOps** | Git recovery, rootless Podman/Docker, Bash & Ansible automation, CI/CD, Prometheus/logging | `lt-lab` VM + Git + Ansible |
| 7–9 | **Stage 3 · Cloud Infrastructure** | Terraform IaC, Cloud VPC/IAM/Storage, local `k3s`/Kubernetes troubleshooting | Terraform + `k3s` + sandbox |
| 10–12 | **Stage 4 · Backend Engineer (Go)** | Go APIs, PostgreSQL, concurrency/race debugging, deploy onto Stage 1–3 infra | Native `go test -race` |

---

## How Each Mission Works (Beginner → Confident Engineer)

1. **Discover** — Short mental model + tiny atomic commands to read the machine.
2. **Build From Blueprint** — Build a real working setup from a spec + tool palette, backed by a **4-Tier Unstuck Ladder** (`lt-lab hint --tier 1..4`) so beginners never freeze without falling into copy-paste.
3. **Break What You Built** (`lt-lab break`) — Secretly injects realistic faults into the exact setup you just built so you practice troubleshooting with confidence.
4. **Cold Incident** (`lt-lab start --incident`) — Unfamiliar broken-VM ticket graded per requirement (`[PASS]` / `[FAIL]`) by `lt-lab check`, unlocking the Engineering Post-Mortem after you solve it.

---

## Build Plan (Small Fractions)

- [x] **Fraction 1:** Repo foundation (`.gitignore`, `AGENTS.md`, `README.md`)
- [ ] **Fraction 2:** UTM Rocky Linux 9/10 VM setup guide & bootstrap script (`vm/`)
- [ ] **Fraction 3:** `lt-lab` CLI MVP (`cli/lt-lab`)
- [ ] **Fraction 4:** Stage 1 · Mission 01 (`01-systemd-service-ops`) — verified on UTM VM
- [ ] **Fraction 5:** Stage 1 · Mission 02 (`02-storage-lvm-survival`) — verified on UTM VM
- [ ] **Fraction 6+:** Stage 1 · Missions 03–06 → Optional `web/` viewer deployed to `linuxtro.pages.dev/labs/`
