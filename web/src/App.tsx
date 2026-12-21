import { useEffect, useMemo, useState } from "react";
import rawBundle from "./generated/data.json";
import { MarkdownView } from "./components/MarkdownView";
import type {
  LabsBundle,
  MissionData,
  MissionProgress,
  MissionProgressStatus,
} from "./types";

const bundle = rawBundle as LabsBundle;
const PROGRESS_KEY = "linuxtro-labs-progress";
const THEME_KEY = "linuxtro-theme";

const STAGES = [
  {
    id: "stage1-linux",
    label: "Stage 1 · Linux Systems",
    months: "Months 1–3",
    desc: "On-Prem / Bare-Metal Linux: systemd, LVM/XFS storage, firewalld networking, Nginx/TLS/SELinux, verified backups, and cgroups v2/OOM triage.",
  },
  {
    id: "stage2-devops",
    label: "Stage 2 · DevOps",
    months: "Months 4–6",
    desc: "Upcoming after Stage 1 mastery: Git recovery, rootless Podman/Docker, Bash & Ansible automation of your Stage 1 servers, CI/CD, and Prometheus.",
  },
  {
    id: "stage3-cloud",
    label: "Stage 3 · Cloud Infra",
    months: "Months 7–9",
    desc: "Upcoming after Stage 2: Terraform IaC, Cloud VPC/IAM/Storage, and local k3s/Kubernetes troubleshooting.",
  },
  {
    id: "stage4-backend-go",
    label: "Stage 4 · Backend (Go)",
    months: "Months 10–12",
    desc: "Upcoming after Stage 3: Go HTTP APIs, PostgreSQL, concurrency/race debugging with go test -race, deployed onto your Stage 1–3 infra.",
  },
] as const;

type PhaseTab = "discover" | "build" | "break" | "incident";

function loadProgress(): Record<string, MissionProgress> {
  try {
    const raw = localStorage.getItem(PROGRESS_KEY);
    return raw ? (JSON.parse(raw) as Record<string, MissionProgress>) : {};
  } catch {
    return {};
  }
}

function saveProgress(data: Record<string, MissionProgress>): void {
  try {
    localStorage.setItem(PROGRESS_KEY, JSON.stringify(data));
  } catch {
    // ignore storage quota errors
  }
}

async function computeExpectedProof(id: string, mode: "COLD" | "ASST"): Promise<string> {
  const cleanId = id.toUpperCase().replace(/_/g, "-");
  if (typeof crypto !== "undefined" && crypto.subtle) {
    const bytes = new TextEncoder().encode(`${id}:${mode}:lt1`);
    const digest = await crypto.subtle.digest("SHA-256", bytes);
    const hex = Array.from(new Uint8Array(digest))
      .map((b) => b.toString(16).padStart(2, "0"))
      .join("")
      .slice(0, 6)
      .toUpperCase();
    return `LT1-${cleanId}-${mode}-${hex}`;
  }
  return `LT1-${cleanId}-${mode}`;
}

function StatusPill({ status }: { status: MissionProgressStatus }) {
  if (status === "solved-cold") return <span className="pill ok">Solved Cold</span>;
  if (status === "assisted") return <span className="pill warn">Assisted</span>;
  if (status === "in-progress") return <span className="pill accent">In Progress</span>;
  return <span className="pill">Not Started</span>;
}

function CopyCmdRow({ label, cmd }: { label: string; cmd: string }) {
  const [copied, setCopied] = useState(false);

  const handleCopy = () => {
    if (typeof navigator !== "undefined" && navigator.clipboard) {
      void navigator.clipboard.writeText(cmd);
    }
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1200);
  };

  return (
    <div>
      <div className="cmd-strip-label">{label}</div>
      <div className="cmd-row">
        <code>$ {cmd}</code>
        <button type="button" className="btn btn-ghost" onClick={handleCopy}>
          {copied ? "Copied" : "Copy"}
        </button>
      </div>
    </div>
  );
}

function MissionWorkspace({
  mission,
  progress,
  onUpdateProgress,
  onBack,
}: {
  mission: MissionData;
  progress?: MissionProgress;
  onUpdateProgress: (id: string, next: MissionProgress) => void;
  onBack: () => void;
}) {
  const [tab, setTab] = useState<PhaseTab>("discover");
  const [maxRevealedTier, setMaxRevealedTier] = useState(0);
  const [proofInput, setProofInput] = useState(progress?.proofCode ?? "");
  const [proofError, setProofError] = useState<string | null>(null);
  const [forcePostmortem, setForcePostmortem] = useState(false);

  const status: MissionProgressStatus = progress?.status ?? "not-started";
  const postmortemUnlocked =
    status === "solved-cold" || status === "assisted" || forcePostmortem;

  const hintBucket =
    tab === "incident" || tab === "break"
      ? mission.hints.incident ?? mission.hints.build
      : mission.hints.build;

  const vmCommand =
    tab === "discover"
      ? `sudo lt-lab info ${mission.id} discover`
      : tab === "build"
        ? `sudo lt-lab start ${mission.id}`
        : tab === "break"
          ? `sudo lt-lab break ${mission.id}`
          : `sudo lt-lab start ${mission.id} --incident`;

  const handleRevealTier = (tier: number) => {
    if (tier > maxRevealedTier) {
      setMaxRevealedTier(tier);
    }
    if (status === "not-started") {
      onUpdateProgress(mission.id, {
        status: "in-progress",
        updatedAt: new Date().toISOString(),
      });
    }
  };

  const handleVerifyProof = async () => {
    setProofError(null);
    const cleaned = proofInput.trim().toUpperCase();
    if (!cleaned) {
      setProofError("Paste the LT1-... proof code printed by sudo lt-lab check.");
      return;
    }
    const [coldExpected, asstExpected] = await Promise.all([
      computeExpectedProof(mission.id, "COLD"),
      computeExpectedProof(mission.id, "ASST"),
    ]);

    if (cleaned === coldExpected) {
      onUpdateProgress(mission.id, {
        status: maxRevealedTier >= 4 ? "assisted" : "solved-cold",
        proofCode: cleaned,
        updatedAt: new Date().toISOString(),
      });
    } else if (cleaned === asstExpected) {
      onUpdateProgress(mission.id, {
        status: "assisted",
        proofCode: cleaned,
        updatedAt: new Date().toISOString(),
      });
    } else {
      setProofError("Proof code does not match this mission. Run Stage 4 incident check on your VM.");
    }
  };

  const tiers: Array<{ n: number; label: string; text?: string }> = [
    { n: 1, label: "Tier 1 · Where to Look (Triage)", text: hintBucket?.tier1 },
    { n: 2, label: "Tier 2 · Tool & Gotcha", text: hintBucket?.tier2 },
    { n: 3, label: "Tier 3 · Fill-in-the-Blank Skeleton", text: hintBucket?.tier3 },
    { n: 4, label: "Tier 4 · Full Reference (Marks Assisted)", text: hintBucket?.tier4 },
  ];

  return (
    <div>
      <div className="pill-row">
        <button type="button" className="btn btn-ghost" onClick={onBack}>
          ← All Missions
        </button>
        <span className="pill accent">{mission.id}</span>
        <span className="pill">~{mission.estimatedMinutes} min</span>
        <StatusPill status={status} />
      </div>

      <h1>{mission.titleEn}</h1>
      <p className="lead">{mission.summaryEn}</p>

      {mission.referenceLinks.length > 0 ? (
        <div className="pill-row">
          {mission.referenceLinks.map((ref) => (
            <a key={ref.path} className="pill" href={ref.path}>
              Reference: {ref.label} ↗
            </a>
          ))}
        </div>
      ) : null}

      <div className="stage-tabs" role="tablist" aria-label="Mission workflow">
        {(
          [
            ["discover", "1. Discover"],
            ["build", "2. Build"],
            ["break", "3. Break"],
            ["incident", "4. Cold Incident"],
          ] as Array<[PhaseTab, string]>
        ).map(([key, label]) => (
          <button
            key={key}
            type="button"
            role="tab"
            aria-selected={tab === key}
            className={`tab-btn${tab === key ? " active" : ""}`}
            onClick={() => {
              setTab(key);
              setMaxRevealedTier(0);
            }}
          >
            {label}
          </button>
        ))}
      </div>

      <div className="cmd-strip">
        <CopyCmdRow label={`Run on Rocky Linux VM (${tab})`} cmd={vmCommand} />
        {tab !== "discover" ? (
          <div style={{ display: "grid", gap: 8 }}>
            <CopyCmdRow label="Verify End-State" cmd={`sudo lt-lab check ${mission.id}`} />
            <CopyCmdRow label="Clean Up When Finished" cmd={`sudo lt-lab clean ${mission.id}`} />
          </div>
        ) : null}
      </div>

      <div className={`brief-card${tab === "incident" || tab === "break" ? " incident" : ""}`}>
        {tab === "discover" ? <MarkdownView markdown={mission.discoverMd} /> : null}
        {tab === "build" ? <MarkdownView markdown={mission.blueprintMd} /> : null}
        {tab === "break" ? (
          <div className="md-body">
            <h2>Stage 3 · Break What You Just Built</h2>
            <p>
              Run <code>sudo lt-lab break {mission.id}</code> right after passing Stage 2. It
              silently injects realistic faults into your own working configuration.
            </p>
            <p>
              Diagnose what changed using your triage commands, repair it, and re-run{" "}
              <code>sudo lt-lab check {mission.id}</code> until every check passes again.
            </p>
          </div>
        ) : null}
        {tab === "incident" ? <MarkdownView markdown={mission.incidentMd} /> : null}
      </div>

      {tab !== "discover" ? (
        <section className="hint-ladder" aria-label="4-Tier Unstuck Ladder">
          <div>
            <h3 style={{ marginBottom: 4 }}>4-Tier Unstuck Ladder (Zero Copy-Paste Spoilers)</h3>
            <p className="lead" style={{ marginBottom: 0, fontSize: "0.86rem" }}>
              Open one tier at a time only if stuck. Tier 4 reveals reference steps and marks your
              attempt Assisted.
            </p>
          </div>

          {tiers.map((t) => {
            const revealed = maxRevealedTier >= t.n;
            const locked = t.n > maxRevealedTier + 1;
            return (
              <div className="hint-tier" key={t.n}>
                <div className="hint-tier-header">
                  <span style={{ fontFamily: "var(--mono)", fontSize: "0.82rem" }}>
                    {t.label}
                  </span>
                  <button
                    type="button"
                    className="btn btn-ghost"
                    disabled={locked || revealed || !t.text}
                    onClick={() => handleRevealTier(t.n)}
                  >
                    {revealed ? "Revealed" : locked ? `Unlock Tier ${t.n - 1} First` : "Reveal"}
                  </button>
                </div>
                {revealed && t.text ? <pre>{t.text}</pre> : null}
              </div>
            );
          })}
        </section>
      ) : null}

      <section className="proof-box" aria-label="Completion & Post-Mortem">
        <div>
          <h3 style={{ marginBottom: 4 }}>Verify Completion &amp; Unlock Post-Mortem</h3>
          <p className="lead" style={{ marginBottom: 0, fontSize: "0.86rem" }}>
            When Stage 4 Cold Incident passes on your Rocky Linux VM,{" "}
            <code>sudo lt-lab check {mission.id}</code> prints an <code>LT1-...</code> proof code.
          </p>
        </div>

        <div className="input-row">
          <input
            type="text"
            className="text-input"
            value={proofInput}
            onChange={(e) => setProofInput(e.target.value)}
            placeholder={`LT1-${mission.id.toUpperCase()}-COLD-...`}
          />
          <button type="button" className="btn" onClick={() => void handleVerifyProof()}>
            Verify Proof Code
          </button>
          {!postmortemUnlocked ? (
            <button
              type="button"
              className="btn btn-ghost"
              onClick={() => setForcePostmortem(true)}
            >
              Peek Post-Mortem
            </button>
          ) : null}
        </div>

        {proofError ? (
          <div style={{ color: "var(--danger)", fontSize: "0.86rem" }}>{proofError}</div>
        ) : null}

        {postmortemUnlocked ? (
          <div className="brief-card" style={{ marginBottom: 0 }}>
            <MarkdownView markdown={mission.postmortemMd} />
          </div>
        ) : null}
      </section>
    </div>
  );
}

export function App() {
  const [hash, setHash] = useState(() => window.location.hash || "#/");
  const [activeStage, setActiveStage] = useState<string>("stage1-linux");
  const [progress, setProgress] = useState<Record<string, MissionProgress>>(loadProgress);
  const [theme, setTheme] = useState<"light" | "dark">(() => {
    const saved = localStorage.getItem(THEME_KEY);
    if (saved === "light" || saved === "dark") return saved;
    return window.matchMedia?.("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  });

  useEffect(() => {
    const onHashChange = () => setHash(window.location.hash || "#/");
    window.addEventListener("hashchange", onHashChange);
    return () => window.removeEventListener("hashchange", onHashChange);
  }, []);

  useEffect(() => {
    document.documentElement.setAttribute("data-theme", theme);
    localStorage.setItem(THEME_KEY, theme);
  }, [theme]);

  const navigate = (nextHash: string) => {
    window.location.hash = nextHash;
    setHash(nextHash);
    window.scrollTo({ top: 0, behavior: "instant" });
  };

  const handleUpdateProgress = (id: string, next: MissionProgress) => {
    setProgress((prev) => {
      const updated = { ...prev, [id]: next };
      saveProgress(updated);
      return updated;
    });
  };

  const route = useMemo(() => {
    const clean = hash.replace(/^#/, "") || "/";
    if (clean.startsWith("/mission/")) {
      const id = decodeURIComponent(clean.slice("/mission/".length));
      return { screen: "mission" as const, id };
    }
    if (clean === "/playbook") {
      return { screen: "playbook" as const };
    }
    return { screen: "home" as const };
  }, [hash]);

  const stageMissions = bundle.missions.filter((m) => m.stage === activeStage);
  const stage1Missions = bundle.missions.filter((m) => m.stage === "stage1-linux");
  const solvedColdCount = stage1Missions.filter(
    (m) => progress[m.id]?.status === "solved-cold"
  ).length;
  const currentStageMeta = STAGES.find((s) => s.id === activeStage) ?? STAGES[0];
  const selectedMission =
    route.screen === "mission"
      ? bundle.missions.find((m) => m.id === route.id)
      : undefined;

  return (
    <>
      <header className="topbar">
        <div className="topbar-inner">
          <a
            href="#/"
            className="brand"
            onClick={(e) => {
              e.preventDefault();
              navigate("#/");
            }}
          >
            linuxtro://labs
          </a>

          <nav className="nav-links" aria-label="Primary navigation">
            <button
              type="button"
              className={`nav-btn${route.screen === "home" || route.screen === "mission" ? " active" : ""}`}
              onClick={() => navigate("#/")}
            >
              Missions
            </button>
            <button
              type="button"
              className={`nav-btn${route.screen === "playbook" ? " active" : ""}`}
              onClick={() => navigate("#/playbook")}
            >
              Triage Playbook
            </button>
            <a className="nav-btn" href="/">
              Reference Books ↗
            </a>
            <button
              type="button"
              className="nav-btn"
              onClick={() => setTheme((t) => (t === "dark" ? "light" : "dark"))}
            >
              {theme === "dark" ? "Light" : "Dark"}
            </button>
          </nav>
        </div>
      </header>

      <main className="container">
        {route.screen === "mission" && selectedMission ? (
          <MissionWorkspace
            mission={selectedMission}
            progress={progress[selectedMission.id]}
            onUpdateProgress={handleUpdateProgress}
            onBack={() => navigate("#/")}
          />
        ) : route.screen === "playbook" ? (
          <div>
            <h1>Triage Playbook</h1>
            <p className="lead">
              Keep these repeatable diagnostic checklists open beside your Rocky Linux UTM terminal
              during Stage 3 &amp; Stage 4 incidents.
            </p>
            <div className="playbook-grid">
              {bundle.playbooks.map((doc) => (
                <article key={doc.id} className="card">
                  <MarkdownView markdown={doc.markdown} />
                </article>
              ))}
            </div>
          </div>
        ) : (
          <div>
            <div className="pill-row">
              <span className="pill accent">Real-VM Engineering Track</span>
              <span className="pill ok">
                Stage 1 Solved Cold: {solvedColdCount}/{stage1Missions.length}
              </span>
              <span className="pill">Rocky Linux 9/10 (UTM)</span>
            </div>

            <h1>Infrastructure Engineering Missions</h1>
            <p className="lead">
              Real server, storage, networking, SELinux, backup, and performance troubleshooting on
              your own VM — zero copy-paste scripts, zero leaked setup code.
            </p>

            <div className="stage-tabs" role="tablist" aria-label="Career stages">
              {STAGES.map((s) => (
                <button
                  key={s.id}
                  type="button"
                  role="tab"
                  aria-selected={activeStage === s.id}
                  className={`tab-btn${activeStage === s.id ? " active" : ""}`}
                  onClick={() => setActiveStage(s.id)}
                >
                  {s.label}
                </button>
              ))}
            </div>

            <div className="card" style={{ marginBottom: 18 }}>
              <div className="pill-row" style={{ marginBottom: 6 }}>
                <span className="pill accent">{currentStageMeta.months}</span>
                <span className="pill">{currentStageMeta.label}</span>
              </div>
              <p style={{ margin: 0, color: "var(--fg-2)" }}>{currentStageMeta.desc}</p>
            </div>

            {stageMissions.length > 0 ? (
              <div className="card-list">
                {stageMissions.map((m) => (
                  <button
                    key={m.id}
                    type="button"
                    className="card mission-card"
                    onClick={() => navigate(`#/mission/${m.id}`)}
                  >
                    <div>
                      <div className="pill-row" style={{ marginBottom: 6 }}>
                        <span className="pill accent">
                          Mission {String(m.order).padStart(2, "0")}
                        </span>
                        <span className="pill">~{m.estimatedMinutes} min</span>
                      </div>
                      <h3>{m.titleEn}</h3>
                      <p>{m.summaryEn}</p>
                    </div>
                    <StatusPill status={progress[m.id]?.status ?? "not-started"} />
                  </button>
                ))}
              </div>
            ) : (
              <div className="card">
                <h3>Locked Until Previous Stage Is Mastered</h3>
                <p style={{ margin: 0, color: "var(--fg-2)" }}>
                  Focus on completing Stage 1 missions cold on your Rocky Linux VM first. This stage
                  will unlock as your next career milestone.
                </p>
              </div>
            )}
          </div>
        )}
      </main>
    </>
  );
}
