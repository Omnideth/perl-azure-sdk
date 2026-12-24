import fs from 'node:fs/promises';
import path from 'node:path';
import { DECISIONS } from './decision-catalog.mjs';
import { DEFAULT_ROADMAP_RELATIVE_PATH, parseRoadmapFile } from './roadmap-parser.mjs';
import { renderCanvasHtml } from './render-canvas.mjs';

const roadmapPath = path.resolve(process.cwd(), process.argv[2] || DEFAULT_ROADMAP_RELATIVE_PATH);
const outputPath = path.resolve(
  process.cwd(),
  process.argv[3] || path.join(path.dirname(roadmapPath), 'auth-roadmap.html'),
);

const roadmap = await parseRoadmapFile(roadmapPath);
const html = renderCanvasHtml({
  roadmap,
  decisions: DECISIONS,
  uiState: {
    selectedStep: 7,
    activeView: 'map',
    focusedDecisionId: null,
    draftChoices: {},
    activeProposal: null,
  },
  mode: 'standalone',
});

await fs.writeFile(outputPath, html, 'utf8');
process.stdout.write(`Generated ${outputPath} (${roadmap.totals.tasksDone}/${roadmap.totals.tasksTotal} tasks, ${DECISIONS.length} decisions)\n`);
