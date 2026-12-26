import path from 'node:path';
import { CanvasError, createCanvas, joinSession } from '@github/copilot-sdk/extension';
import declaration from './extension.json' with { type: 'json' };
import { DECISIONS, getDecisionById } from './decision-catalog.mjs';
import { DEFAULT_ROADMAP_RELATIVE_PATH, parseRoadmapFile } from './roadmap-parser.mjs';
import { createCanvasServer } from './server.mjs';
import { loadUiState, saveUiState } from './state-store.mjs';

const instances = new Map();
let session;

function resolveRoadmapPath(inputPath) {
  if (typeof inputPath === 'string' && inputPath.trim().length > 0) {
    return path.resolve(process.cwd(), inputPath.trim());
  }
  return path.resolve(process.cwd(), DEFAULT_ROADMAP_RELATIVE_PATH);
}

function getInstanceOrThrow(instanceId) {
  const inst = instances.get(instanceId);
  if (!inst) {
    throw new CanvasError('INSTANCE_NOT_FOUND', `No open Auth Roadmap Canvas for instance "${instanceId}".`);
  }
  return inst;
}

async function openInstance({ instanceId, input }) {
  const opts = input && typeof input === 'object' ? input : {};
  const roadmapPath = resolveRoadmapPath(opts.roadmapPath);

  let roadmap;
  try {
    roadmap = await parseRoadmapFile(roadmapPath);
  } catch (error) {
    throw new CanvasError('ROADMAP_READ_FAILED', `Could not read roadmap at ${roadmapPath}: ${error.message}`);
  }

  let uiState;
  try {
    uiState = await loadUiState(roadmapPath);
  } catch (error) {
    throw new CanvasError('STATE_READ_FAILED', error.message);
  }

  let dirty = false;
  if (opts.step !== undefined) {
    const stepNum = Number(opts.step);
    if (!Number.isFinite(stepNum) || stepNum < 1 || stepNum > 10) {
      throw new CanvasError('INVALID_INPUT', 'step must be a valid roadmap step number between 1 and 10 (e.g. 6.5).');
    }
    uiState.selectedStep = stepNum;
    uiState.activeView = 'map';
    dirty = true;
  }

  if (typeof opts.decisionId === 'string' && opts.decisionId.trim().length > 0) {
    const dec = getDecisionById(opts.decisionId.trim());
    if (!dec) {
      throw new CanvasError('UNKNOWN_DECISION', `Unknown decisionId "${opts.decisionId}".`);
    }
    uiState.focusedDecisionId = dec.id;
    uiState.selectedStep = dec.step;
    uiState.activeView = dec.state === 'open' || dec.state === 'conditional' ? 'workbench' : 'decisions';
    dirty = true;
  }

  if (dirty) {
    try {
      uiState = await saveUiState(roadmapPath, uiState);
    } catch (error) {
      throw new CanvasError('STATE_WRITE_FAILED', error.message);
    }
  }

  const existing = instances.get(instanceId);
  if (existing) {
    existing.roadmapPath = roadmapPath;
    existing.roadmap = roadmap;
    existing.uiState = uiState;
    existing.server.broadcastSnapshot();
    session?.log(`Reopened Auth Roadmap Canvas (${instanceId}) for ${roadmapPath}`);
    return { url: existing.server.url };
  }

  const record = {
    instanceId,
    roadmapPath,
    roadmap,
    uiState,
    server: null,
  };

  const controller = {
    getSnapshot: () => ({
      roadmap: record.roadmap,
      decisions: DECISIONS,
      uiState: record.uiState,
    }),
    selectStep: async (step) => {
      record.uiState.selectedStep = step;
      record.uiState.focusedDecisionId = null;
      record.uiState.activeView = 'map';
      record.uiState = await saveUiState(record.roadmapPath, record.uiState);
    },
    setActiveView: async (activeView) => {
      record.uiState.activeView = activeView;
      record.uiState = await saveUiState(record.roadmapPath, record.uiState);
    },
    setDraftChoice: async (decisionId, optionId) => {
      record.uiState.draftChoices = {
        ...(record.uiState.draftChoices || {}),
        [decisionId]: optionId,
      };
      record.uiState = await saveUiState(record.roadmapPath, record.uiState);
    },
    refreshRoadmap: async () => {
      record.roadmap = await parseRoadmapFile(record.roadmapPath);
    },
  };

  record.server = await createCanvasServer(controller);
  instances.set(instanceId, record);
  session?.log(`Opened Auth Roadmap Canvas (${instanceId}) at ${record.server.url}`);
  return { url: record.server.url };
}

async function closeInstance({ instanceId }) {
  const existing = instances.get(instanceId);
  if (!existing) return;
  instances.delete(instanceId);
  await existing.server.close();
  session?.log(`Closed Auth Roadmap Canvas (${instanceId})`);
}

const actionHandlers = {
  select_step: async ({ instanceId, input }) => {
    const inst = getInstanceOrThrow(instanceId);
    const step = Number(input?.step);
    if (!Number.isFinite(step) || step < 1 || step > 10) {
      throw new CanvasError('INVALID_INPUT', 'step must be a valid roadmap step number between 1 and 10 (e.g. 6.5).');
    }
    inst.uiState.selectedStep = step;
    inst.uiState.focusedDecisionId = null;
    inst.uiState.activeView = 'map';
    try {
      inst.uiState = await saveUiState(inst.roadmapPath, inst.uiState);
    } catch (error) {
      throw new CanvasError('STATE_WRITE_FAILED', error.message);
    }
    inst.server.broadcastSnapshot();
    const matched = inst.roadmap.steps.find((s) => s.id === step);
    return {
      selectedStep: step,
      name: matched?.name || '',
      status: matched?.statusLabel || '',
      tasksDone: matched?.doneCount ?? 0,
      tasksTotal: matched?.totalCount ?? 0,
    };
  },

  focus_decision: async ({ instanceId, input }) => {
    const inst = getInstanceOrThrow(instanceId);
    const dec = getDecisionById(String(input?.decisionId || ''));
    if (!dec) {
      throw new CanvasError('UNKNOWN_DECISION', `Unknown decisionId "${String(input?.decisionId || '')}".`);
    }
    inst.uiState.focusedDecisionId = dec.id;
    inst.uiState.selectedStep = dec.step;
    inst.uiState.activeView = dec.state === 'open' || dec.state === 'conditional' ? 'workbench' : 'decisions';
    try {
      inst.uiState = await saveUiState(inst.roadmapPath, inst.uiState);
    } catch (error) {
      throw new CanvasError('STATE_WRITE_FAILED', error.message);
    }
    inst.server.broadcastSnapshot();
    return {
      decisionId: dec.id,
      gateCode: dec.gateCode,
      title: dec.title,
      state: dec.state,
      optionIds: dec.options.map((o) => o.id),
    };
  },

  propose_decision: async ({ instanceId, input }) => {
    const inst = getInstanceOrThrow(instanceId);
    const dec = getDecisionById(String(input?.decisionId || ''));
    if (!dec) {
      throw new CanvasError('UNKNOWN_DECISION', `Unknown decisionId "${String(input?.decisionId || '')}".`);
    }
    const opt = dec.options.find((o) => o.id === input?.optionId);
    if (!opt) {
      throw new CanvasError('UNKNOWN_OPTION', `Unknown optionId "${String(input?.optionId || '')}" for ${dec.id}.`);
    }
    const rationale = typeof input?.rationale === 'string' ? input.rationale.trim() : '';
    inst.uiState.focusedDecisionId = dec.id;
    inst.uiState.selectedStep = dec.step;
    inst.uiState.activeView = dec.state === 'open' || dec.state === 'conditional' ? 'workbench' : 'decisions';
    inst.uiState.activeProposal = {
      decisionId: dec.id,
      optionId: opt.id,
      rationale,
      proposedAt: new Date().toISOString(),
    };
    try {
      inst.uiState = await saveUiState(inst.roadmapPath, inst.uiState);
    } catch (error) {
      throw new CanvasError('STATE_WRITE_FAILED', error.message);
    }
    inst.server.broadcastSnapshot();
    return {
      decisionId: dec.id,
      optionId: opt.id,
      optionLabel: opt.label,
      rationale,
    };
  },

  refresh_roadmap: async ({ instanceId }) => {
    const inst = getInstanceOrThrow(instanceId);
    try {
      inst.roadmap = await parseRoadmapFile(inst.roadmapPath);
    } catch (error) {
      throw new CanvasError('ROADMAP_READ_FAILED', error.message);
    }
    inst.server.broadcastSnapshot();
    return {
      roadmapPath: inst.roadmapPath,
      overallStatus: inst.roadmap.overallStatus,
      totals: inst.roadmap.totals,
    };
  },
};

session = await joinSession({
  canvases: declaration.canvases.map((canvas) =>
    createCanvas({
      ...canvas,
      ...(canvas.actions
        ? {
            actions: canvas.actions.map((action) => ({
              ...action,
              handler: actionHandlers[action.name],
            })),
          }
        : {}),
      open: openInstance,
      onClose: closeInstance,
    }),
  ),
});
