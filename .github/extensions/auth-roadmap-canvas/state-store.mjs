import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';

export const CANVAS_ID = 'perl-azure-sdk-auth-roadmap';
const FORMAT_MARKER = 'perl-azure-sdk.auth-roadmap-canvas.state';
const SCHEMA_VERSION = 1;

export function resolveCopilotHome() {
  const configured = process.env.COPILOT_HOME;
  if (typeof configured === 'string' && configured.length > 0) {
    return configured;
  }
  return path.join(os.homedir(), '.copilot');
}

export function getStateDir() {
  return path.join(resolveCopilotHome(), 'extension-data', CANVAS_ID);
}

export function computeDomainKey(roadmapPath) {
  const normalized = path.resolve(roadmapPath).toLowerCase();
  return crypto.createHash('sha256').update(normalized).digest('hex').slice(0, 24);
}

export function getStateFilePath(roadmapPath) {
  return path.join(getStateDir(), `${computeDomainKey(roadmapPath)}.json`);
}

export function createDefaultUiState(roadmapPath) {
  return {
    format: FORMAT_MARKER,
    version: SCHEMA_VERSION,
    roadmapPath: path.resolve(roadmapPath),
    selectedStep: 2,
    activeView: 'map',
    focusedDecisionId: 'gate-2.4',
    draftChoices: {},
    activeProposal: null,
    updatedAt: new Date().toISOString(),
  };
}

function validateStateShape(parsed) {
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return 'State payload must be a JSON object.';
  }
  if (parsed.format !== FORMAT_MARKER) {
    return `Unexpected state format marker: ${String(parsed.format)}`;
  }
  if (parsed.version !== SCHEMA_VERSION) {
    return `Unsupported state schema version: ${String(parsed.version)}`;
  }
  if (typeof parsed.selectedStep !== 'number' || parsed.selectedStep < 1 || parsed.selectedStep > 10) {
    return 'Invalid selectedStep in saved state.';
  }
  if (typeof parsed.draftChoices !== 'object' || parsed.draftChoices === null || Array.isArray(parsed.draftChoices)) {
    return 'Invalid draftChoices map in saved state.';
  }
  return null;
}

export async function loadUiState(roadmapPath) {
  const filePath = getStateFilePath(roadmapPath);
  try {
    const raw = await fs.readFile(filePath, 'utf8');
    let parsed;
    try {
      parsed = JSON.parse(raw);
    } catch {
      throw new Error(`Corrupt JSON in canvas state file: ${filePath}`);
    }
    const validationError = validateStateShape(parsed);
    if (validationError) {
      throw new Error(`Unrecognized canvas state in ${filePath}: ${validationError}`);
    }
    return parsed;
  } catch (error) {
    if (error && error.code === 'ENOENT') {
      return createDefaultUiState(roadmapPath);
    }
    throw error;
  }
}

export async function saveUiState(roadmapPath, state) {
  const dir = getStateDir();
  await fs.mkdir(dir, { recursive: true });
  const targetPath = getStateFilePath(roadmapPath);
  const payload = {
    ...state,
    format: FORMAT_MARKER,
    version: SCHEMA_VERSION,
    roadmapPath: path.resolve(roadmapPath),
    updatedAt: new Date().toISOString(),
  };
  const validationError = validateStateShape(payload);
  if (validationError) {
    throw new Error(`Refusing to write invalid state: ${validationError}`);
  }
  const tmpName = `.${path.basename(targetPath)}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
  const tmpPath = path.join(dir, tmpName);
  const serialized = JSON.stringify(payload, null, 2) + '\n';
  await fs.writeFile(tmpPath, serialized, 'utf8');
  await fs.rename(tmpPath, targetPath);
  return payload;
}
