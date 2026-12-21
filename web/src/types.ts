export interface ReferenceLink {
  label: string;
  path: string;
}

export interface HintBucket {
  tier1?: string;
  tier2?: string;
  tier3?: string;
  tier4?: string;
}

export interface MissionData {
  id: string;
  stage: string;
  order: number;
  titleEn: string;
  summaryEn: string;
  estimatedMinutes: number;
  referenceLinks: ReferenceLink[];
  discoverMd: string;
  blueprintMd: string;
  incidentMd: string;
  postmortemMd: string;
  hints: {
    build?: HintBucket;
    incident?: HintBucket;
  };
}

export interface PlaybookDoc {
  id: string;
  title: string;
  markdown: string;
}

export interface LabsBundle {
  generatedAt: string;
  missions: MissionData[];
  playbooks: PlaybookDoc[];
}

export type MissionProgressStatus =
  | "not-started"
  | "in-progress"
  | "assisted"
  | "solved-cold";

export interface MissionProgress {
  status: MissionProgressStatus;
  proofCode?: string;
  updatedAt: string;
}
