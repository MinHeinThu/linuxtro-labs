# linuxtro-labs UI Design Spec (Systems Monograph)

> **Goal:** Feel like a native part of `https://linuxtro.pages.dev` (same warm-paper/charcoal palette, same fonts, same calm flat surfaces, shared light/dark theme via `localStorage["linuxtro-theme"]`), **without** any of the legacy copy-paste lab clutter.
>
> **Timing:** Do **not** build `web/` until Stage 1 Missions 01–02 are proven in the terminal on UTM Rocky Linux. This spec locks in the design so there is zero guesswork when `web/` is built.

---

## 1. Visual Identity (Exact Match with `linuxtro`)

- **Tokens:** Import `design/tokens.css` directly.
- **Colors:**
  - Light mode: warm paper `--bg: #faf8f4`, card surface `--bg-2: #f1ede4`, accent `--accent: #0b57d0`, ink `--fg: #191816`.
  - Dark mode: charcoal `--bg: #111214`, card surface `--bg-2: #1a1c1f`, accent `--accent: #58a6ff`, ink `--fg: #f2f2f3`.
  - Status pills: `--ok` (`[PASS]` / Solved Cold), `--warn` (Assisted / In Progress), `--danger` (`[FAIL]` / Incident Alert), `--accent` (Active stage).
- **Fonts (same Google Fonts link as `linuxtro/index.html`):**
  - Headings: `--serif` (`Newsreader`, `Noto Sans Myanmar`, Georgia)
  - Body / Burmese prose: `--sans` (`Noto Sans Myanmar`, `Inter`, system sans)
  - CLI commands, file paths, status pills: `--mono` (`Geist Mono`, `SF Mono`)
- **Surface Rules:** Flat surfaces, `1px solid var(--line)` borders, zero box-shadows, zero gradients, zero glassmorphism, max content width `960px`.
- **Top Header Bar:** Same minimal prompt style as `linuxtro` (`linuxtro://labs`), theme toggle (syncs `linuxtro-theme`), and one link back to `Reference Books (/)`.

---

## 2. Only 3 Screens (Keep It Calm & Focused)

### Screen 1 — Track Home (`/labs/`)
A single clean column (`max-width: 960px`):
- **Header:** Title + 1-line mission progress summary (`Stage 1 · 2/6 Solved Cold`).
- **4 Stage Tabs / Pills:** `Stage 1: Linux Systems` · `Stage 2: DevOps` · `Stage 3: Cloud` · `Stage 4: Backend (Go)`.
- **Mission Cards (flat `--bg-2` cards with `1px solid var(--line)`):**
  - Mission number + Burmese/English title (`--serif`)
  - 1-line real job summary (`--fg-2`)
  - Single status pill on the right: `Not Started` | `In Progress` | `Assisted` (`--warn`) | `Solved Cold` (`--ok`)
  - No noisy `Tier / risk / capturedOn / validator` metadata badges!

### Screen 2 — Mission Workspace (`/labs/mission/<id>`)
Clean top bar with **4 Stage Tabs** matching the learning loop:
`1. Discover` · `2. Build` · `3. Break` · `4. Cold Incident`

Inside each tab, only **4 clean blocks** ever appear:
1. **VM Command Strip (`--bg-3` monospace bar):**
   - Shows ONLY the single `lt-lab` command for this tab (e.g., `sudo lt-lab start 01-systemd-ops` and `sudo lt-lab check 01-systemd-ops`) with a small Copy button.
   - **Never** shows raw `setup.sh` or `check.sh` code.
2. **Brief Card (Clean editorial prose):**
   - *Discover tab:* Short mental model + 3–4 atomic commands + "what to read in output" + link to deep `linuxtro` Reference Chapter.
   - *Build tab:* Clear Spec checklist + Tool Palette (`systemctl`, `journalctl`, `ss`, etc.).
   - *Break / Incident tab:* **Incident Ticket** styled with a `--danger-soft` left border — **Symptom** + **Environment** + **Acceptance Criteria** ONLY.
3. **4-Tier Unstuck Ladder (Collapsed by default):**
   - Four sequential reveal buttons:
     - `Tier 1 · Where to look`
     - `Tier 2 · Tool & gotcha`
     - `Tier 3 · Command skeleton`
     - `Tier 4 · Full reference (marks Assisted)`
   - Tier N+1 stays muted until Tier N is opened so you never accidentally spoil yourself.
4. **Completion & Post-Mortem Drawer:**
   - Paste the short pass proof code printed by `lt-lab check` (or toggle completion locally) to mark `Solved Cold` / `Assisted` and **unlock the Post-Mortem** (Root Cause + Under-the-Hood + Production Prevention).

### Screen 3 — Triage Playbook (`/labs/playbook`)
- Quick-reference diagnostic checklists (*Service Down*, *Storage/LVM Full*, *Port/Firewall Blocked*, *SELinux Denial*) in flat 2-column cards — open beside your UTM terminal during incidents.

---

## 3. What We Explicitly Leave Out (Compared to Old `LabRunner.tsx`)
- No `Predict` text input gate.
- No giant `&&` command blocks.
- No `validator: contains:...` leaks.
- No giant textarea demanding raw terminal stdout dumps.
- No internal audit badge soup (`Tier A · risk · runAs · capturedOn`).
