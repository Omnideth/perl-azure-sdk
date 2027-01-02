import fs from 'node:fs/promises';
import path from 'node:path';

export const DEFAULT_ROADMAP_RELATIVE_PATH = path.join('docs', 'plans', 'auth-roadmap', 'auth-roadmap.md');

function classifyStatus(rawStatus) {
  const text = String(rawStatus || '').trim();
  if (text.includes('✅') || /\bdone\b/i.test(text)) return 'done';
  if (text.includes('🟡') || /\bin progress\b/i.test(text)) return 'in-progress';
  if (text.includes('⛔') || /\bblocked\b/i.test(text)) return 'blocked';
  return 'planned';
}

function stripInlineMarkdown(text) {
  return String(text || '')
    .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
    .replace(/`([^`]+)`/g, '$1')
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
}

function parseOverviewTable(markdown) {
  const sectionMatch = markdown.match(/## Roadmap Overview\s+([\s\S]*?)(?:\r?\n## |\s*$)/);
  if (!sectionMatch) return [];

  const rows = [];
  const lines = sectionMatch[1].split(/\r?\n/);
  for (const line of lines) {
    if (!line.trim().startsWith('|')) continue;
    const cells = line.split('|').slice(1, -1).map((c) => c.trim());
    if (cells.length < 4) continue;
    if (!/^\d+(?:\.\d+)?$/.test(cells[0])) continue;

    const stepNum = Number(cells[0]);
    const linkMatch = cells[1].match(/^\[([\s\S]+)\]\(#([^)]+)\)$/);
    const name = stripInlineMarkdown(linkMatch ? linkMatch[1] : cells[1]);
    const anchor = linkMatch ? linkMatch[2] : `${stepNum}-${name.toLowerCase().replace(/[^a-z0-9]+/g, '-')}`;
    const blockerText = stripInlineMarkdown(cells[2]);
    const statusLabel = cells[3];

    rows.push({
      id: stepNum,
      name,
      anchor,
      blockerText,
      statusLabel,
      status: classifyStatus(statusLabel),
    });
  }
  return rows;
}

function parseStepSections(markdown) {
  const sections = new Map();
  const headingRegex = /^## (\d+(?:\.\d+)?)\.\s+(.+)$/gm;
  const matches = [...markdown.matchAll(headingRegex)];

  for (let i = 0; i < matches.length; i += 1) {
    const match = matches[i];
    const stepNum = Number(match[1]);
    const title = match[2].trim();
    const start = match.index + match[0].length;
    const end = i + 1 < matches.length ? matches[i + 1].index : markdown.length;
    let body = markdown.slice(start, end);
    const nextNonStep = body.search(/\r?\n## (?!\d+(?:\.\d+)?\.)/);
    if (nextNonStep !== -1) {
      body = body.slice(0, nextNonStep);
    }

    const extractParagraph = (prefix) => {
      const rx = new RegExp(`^${prefix}:\\s*([\\s\\S]*?)(?:\\r?\\n\\r?\\n|$)`, 'm');
      const m = body.match(rx);
      return m ? stripInlineMarkdown(m[1]) : '';
    };

    const tasks = [];
    const lines = body.split(/\r?\n/);
    let currentTask = null;
    for (const line of lines) {
      const taskMatch = line.match(/^- \[([ xX])\]\s+(.+)$/);
      if (taskMatch) {
        if (currentTask) tasks.push(currentTask);
        currentTask = {
          done: taskMatch[1].toLowerCase() === 'x',
          text: taskMatch[2].trim(),
        };
      } else if (currentTask && /^\s{2,}\S/.test(line) && !/^\s{2,}- /.test(line)) {
        currentTask.text += ' ' + line.trim();
      } else if (currentTask && /^\s{2,}- /.test(line)) {
        currentTask.subitems = currentTask.subitems || [];
        currentTask.subitems.push(stripInlineMarkdown(line.replace(/^\s+- /, '')));
      } else if (currentTask && line.trim() === '') {
        tasks.push(currentTask);
        currentTask = null;
      }
    }
    if (currentTask) tasks.push(currentTask);

    const normalizedTasks = tasks.map((t) => ({
      done: t.done,
      text: stripInlineMarkdown(t.text),
      subitems: t.subitems || [],
    }));

    sections.set(stepNum, {
      id: stepNum,
      title,
      outcome: extractParagraph('Outcome'),
      statusNote: extractParagraph('Status'),
      affected: extractParagraph('Affected files and components'),
      constraints: extractParagraph('Constraints'),
      alternatives: extractParagraph('Alternatives'),
      validation: extractParagraph('Focused validation'),
      gate: extractParagraph('Gate'),
      tasks: normalizedTasks,
      doneCount: normalizedTasks.filter((t) => t.done).length,
      totalCount: normalizedTasks.length,
    });
  }

  return sections;
}

function parseChangelog(markdown) {
  const sectionMatch = markdown.match(/## Changelog\s+([\s\S]*)$/);
  if (!sectionMatch) return [];
  const entries = [];
  for (const line of sectionMatch[1].split(/\r?\n/)) {
    if (!line.trim().startsWith('|')) continue;
    const cells = line.split('|').slice(1, -1).map((c) => c.trim());
    if (cells.length < 2 || cells[0] === 'Timestamp' || /^-+$/.test(cells[0])) continue;
    entries.push({
      timestamp: cells[0].replace(/^`|`$/g, ''),
      summary: stripInlineMarkdown(cells[1]),
    });
  }
  return entries;
}

// Explicit dependency graph matching the Roadmap Overview Blocker column.
export const ROADMAP_EDGES = [
  { from: 1, to: 2, kind: 'hard', label: 'Baseline locked' },
  { from: 1, to: 3, kind: 'hard', label: 'Baseline locked' },
  { from: 1, to: 5, kind: 'hard', label: 'Independent track' },
  { from: 1, to: 9, kind: 'partial', label: 'Account / Service SAS' },
  { from: 2, to: 4, kind: 'hard', label: 'Architecture locked' },
  { from: 3, to: 4, kind: 'hard', label: 'Wire contracts' },
  { from: 2, to: 6, kind: 'hard', label: 'Token + cache spec' },
  { from: 3, to: 6, kind: 'hard', label: 'OAuth / CAE spec' },
  { from: 4, to: 6, kind: 'hard', label: 'Core fixes landed' },
  { from: 3, to: 7, kind: 'hard', label: 'IMDS / CLI spec' },
  { from: 6, to: 7, kind: 'hard', label: 'TokenCredential core' },
  { from: 4, to: 8, kind: 'hard', label: 'x-ms-date + URI TLS' },
  { from: 6, to: 8, kind: 'hard', label: 'BearerToken policy' },
  { from: 7, to: 8, kind: 'partial', label: 'DefaultCredential docs/tests' },
  { from: 6, to: 9, kind: 'partial', label: 'User-Delegation SAS' },
  { from: 8, to: 9, kind: 'partial', label: 'User-Delegation SAS' },
  { from: 4, to: 10, kind: 'partial', label: 'Live gates' },
  { from: 5, to: 6.5, kind: 'hard', label: 'HTTP opt-in tests' },
  { from: 6, to: 6.5, kind: 'partial', label: 'Before Entra suites' },
  { from: 6.5, to: 6.6, kind: 'hard', label: 'Per-behavior pattern' },
  { from: 6.5, to: 6.7, kind: 'hard', label: 'Per-behavior pattern' },
  { from: 6.5, to: 6.8, kind: 'hard', label: 'Per-behavior pattern' },
  { from: 6.5, to: 6.9, kind: 'hard', label: 'Per-behavior pattern' },
  { from: 6.9, to: 7, kind: 'partial', label: 'xUnit Theory pattern' },
  { from: 6.9, to: 8, kind: 'partial', label: 'xUnit Theory pattern' },
  { from: 5, to: 10, kind: 'partial', label: 'Live gates' },
  { from: 6, to: 10, kind: 'partial', label: 'Live Entra' },
  { from: 7, to: 10, kind: 'partial', label: 'Live MI/CLI' },
  { from: 8, to: 10, kind: 'partial', label: 'Live clients' },
  { from: 9, to: 10, kind: 'partial', label: 'Live SAS issuance' },
];

// Spatial DAG coordinates (SVG viewBox 1480 x 715).
export const STEP_LAYOUT = {
  1:   { x: 30,   y: 220, col: 0, track: 'Foundation' },
  2:   { x: 235,  y: 40,  col: 1, track: 'Entra Decisions' },
  3:   { x: 235,  y: 210, col: 1, track: 'Protocol Research' },
  5:   { x: 235,  y: 400, col: 1, track: 'Shared Key Track' },
  4:   { x: 440,  y: 120, col: 2, track: 'Core Prerequisites' },
  6:   { x: 645,  y: 120, col: 3, track: 'Identity Core' },
  6.5: { x: 645,  y: 400, col: 3, track: 'HTTP Opt-In Split' },
  6.6: { x: 855,  y: 265, col: 4, track: 'Blob Audit' },
  6.7: { x: 855,  y: 375, col: 4, track: 'Queue Audit' },
  6.8: { x: 855,  y: 485, col: 4, track: 'Table Audit' },
  6.9: { x: 855,  y: 595, col: 4, track: 'Config & Wiring' },
  7:   { x: 1065, y: 40,  col: 5, track: 'Credential Chain' },
  8:   { x: 1065, y: 160, col: 5, track: 'Client Retrofit' },
  9:   { x: 1065, y: 280, col: 5, track: 'SAS Issuance' },
  10:  { x: 1275, y: 160, col: 6, track: 'Live Validation' },
};

export async function parseRoadmapFile(roadmapPath) {
  const resolved = path.resolve(roadmapPath);
  const raw = await fs.readFile(resolved, 'utf8');
  const stat = await fs.stat(resolved);

  const titleMatch = raw.match(/^#\s+(.+)$/m);
  const overallMatch = raw.match(/^Overall status:\s*(.+)$/m);
  const overview = parseOverviewTable(raw);
  const details = parseStepSections(raw);
  const changelog = parseChangelog(raw);

  const steps = overview.map((row) => {
    const detail = details.get(row.id) || {
      title: row.name,
      outcome: '',
      statusNote: '',
      affected: '',
      constraints: '',
      alternatives: '',
      validation: '',
      gate: '',
      tasks: [],
      doneCount: 0,
      totalCount: 0,
    };
    const layout = STEP_LAYOUT[row.id] || { x: 40, y: 40, col: 0, track: '' };
    return {
      ...row,
      ...detail,
      layout,
      upstream: ROADMAP_EDGES.filter((e) => e.to === row.id).map((e) => ({ step: e.from, kind: e.kind, label: e.label })),
      downstream: ROADMAP_EDGES.filter((e) => e.from === row.id).map((e) => ({ step: e.to, kind: e.kind, label: e.label })),
    };
  });

  const totals = {
    stepsTotal: steps.length,
    doneSteps: steps.filter((s) => s.status === 'done').length,
    inProgressSteps: steps.filter((s) => s.status === 'in-progress').length,
    plannedSteps: steps.filter((s) => s.status === 'planned').length,
    blockedSteps: steps.filter((s) => s.status === 'blocked').length,
    tasksDone: steps.reduce((acc, s) => acc + s.doneCount, 0),
    tasksTotal: steps.reduce((acc, s) => acc + s.totalCount, 0),
  };

  return {
    title: titleMatch ? titleMatch[1].trim() : 'Authentication Roadmap',
    overallStatus: overallMatch ? overallMatch[1].trim() : '🟡 In progress',
    roadmapPath: resolved,
    roadmapFileName: path.basename(resolved),
    lastModifiedIso: stat.mtime.toISOString(),
    steps,
    edges: ROADMAP_EDGES,
    totals,
    changelog: changelog.slice(0, 8),
  };
}
