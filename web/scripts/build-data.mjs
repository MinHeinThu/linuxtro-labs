#!/usr/bin/env node
/**
 * Build-time anti-spoiler data compiler for linuxtro-labs web viewer.
 * Reads mission markdown/json and playbook markdown ONLY.
 * NEVER bundles scripts/*.sh so setup/break/check spoilers cannot leak to the browser.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const WEB_DIR = path.resolve(__dirname, "..");
const REPO_ROOT = path.resolve(WEB_DIR, "..");
const MISSIONS_DIR = path.join(REPO_ROOT, "missions");
const PLAYBOOK_DIR = path.join(REPO_ROOT, "playbook");
const OUT_DIR = path.join(WEB_DIR, "src", "generated");
const OUT_FILE = path.join(OUT_DIR, "data.json");

function readIfExists(filePath) {
  return fs.existsSync(filePath) ? fs.readFileSync(filePath, "utf8") : "";
}

const missions = [];
if (fs.existsSync(MISSIONS_DIR)) {
  for (const stageName of fs.readdirSync(MISSIONS_DIR).sort()) {
    if (stageName.startsWith("_")) continue;
    const stagePath = path.join(MISSIONS_DIR, stageName);
    if (!fs.statSync(stagePath).isDirectory()) continue;

    for (const missionDir of fs.readdirSync(stagePath).sort()) {
      if (missionDir.startsWith("_")) continue;
      const mPath = path.join(stagePath, missionDir);
      const metaPath = path.join(mPath, "mission.json");
      if (!fs.existsSync(metaPath)) continue;

      const meta = JSON.parse(fs.readFileSync(metaPath, "utf8"));
      const hintsPath = path.join(mPath, "hints.json");
      const hints = fs.existsSync(hintsPath)
        ? JSON.parse(fs.readFileSync(hintsPath, "utf8"))
        : { build: {}, incident: {} };

      const idOrderMatch = String(meta.id || missionDir).match(/^(\d+)/);
      const parsedOrder = idOrderMatch ? Number.parseInt(idOrderMatch[1], 10) : 99;
      const normalizedRefs = (meta.referenceLinks ?? []).map((ref) => ({
        label: ref.label ?? ref.title ?? "Reference",
        path: ref.path ?? ref.url ?? "#",
      }));

      missions.push({
        id: meta.id,
        stage: meta.stage || stageName,
        order: meta.order ?? parsedOrder,
        titleEn: meta.titleEn,
        summaryEn: meta.summaryEn || "",
        estimatedMinutes: meta.estimatedMinutes ?? 45,
        referenceLinks: normalizedRefs,
        discoverMd: readIfExists(path.join(mPath, "01-discover.md")),
        blueprintMd: readIfExists(path.join(mPath, "02-blueprint.md")),
        incidentMd: readIfExists(path.join(mPath, "03-incident.md")),
        postmortemMd: readIfExists(path.join(mPath, "postmortem.md")),
        hints,
      });
    }
  }
}

missions.sort((a, b) => a.stage.localeCompare(b.stage) || a.order - b.order);

const playbooks = [];
if (fs.existsSync(PLAYBOOK_DIR)) {
  for (const file of fs.readdirSync(PLAYBOOK_DIR).sort()) {
    if (!file.endsWith(".md")) continue;
    const content = fs.readFileSync(path.join(PLAYBOOK_DIR, file), "utf8");
    const firstHeading = content.match(/^#\s+(.+)$/m)?.[1]?.trim() ?? file.replace(/\.md$/, "");
    playbooks.push({
      id: file.replace(/\.md$/, ""),
      title: firstHeading,
      markdown: content,
    });
  }
}

fs.mkdirSync(OUT_DIR, { recursive: true });
fs.writeFileSync(
  OUT_FILE,
  JSON.stringify({ generatedAt: new Date().toISOString(), missions, playbooks }, null, 2) + "\n",
  "utf8"
);

console.log(`Built web data: ${missions.length} missions, ${playbooks.length} playbooks -> ${path.relative(REPO_ROOT, OUT_FILE)}`);
