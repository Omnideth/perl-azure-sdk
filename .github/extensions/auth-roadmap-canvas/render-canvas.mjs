// Shared HTML/SVG/CSS/JS renderer for both:
//   - mode: 'extension'  (Copilot Extension Canvas served via 127.0.0.1 with SSE + API)
//   - mode: 'standalone' (Self-contained docs/plans/auth-roadmap/auth-roadmap.html)

function safeJsonForScript(data) {
  return JSON.stringify(data).replace(/</g, '\\u003c').replace(/>/g, '\\u003e').replace(/&/g, '\\u0026');
}

export function renderCanvasHtml({ roadmap, decisions, uiState, mode = 'extension' }) {
  const initialPayload = {
    mode,
    roadmap,
    decisions,
    uiState: uiState || {
      selectedStep: 2,
      activeView: 'map',
      focusedDecisionId: 'gate-2.4',
      draftChoices: {},
      activeProposal: null,
    },
  };

  const pageTitle = mode === 'extension'
    ? 'Auth Roadmap Canvas — Copilot Extension'
    : 'Perl Azure SDK — Authentication Roadmap Canvas';

  return `<!DOCTYPE html>
<html lang="en" data-theme="dark">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>${pageTitle}</title>
<style>
  :root {
    --bg: #0d1117;
    --surface: #161b22;
    --surface-2: #1f2630;
    --surface-3: #262f3c;
    --border: #303846;
    --border-strong: #475569;
    --text: #e6edf3;
    --text-muted: #9aa7b8;
    --text-dim: #768390;

    --done: #2ea043;
    --done-bg: rgba(46, 160, 67, 0.14);
    --done-border: rgba(63, 185, 80, 0.55);

    --prog: #d29922;
    --prog-bg: rgba(210, 153, 34, 0.16);
    --prog-border: rgba(227, 179, 65, 0.65);

    --plan: #58a6ff;
    --plan-bg: rgba(88, 166, 255, 0.13);
    --plan-border: rgba(88, 166, 255, 0.5);

    --block: #f85149;
    --block-bg: rgba(248, 81, 73, 0.14);
    --block-border: rgba(248, 81, 73, 0.55);

    --accent: #a371f7;
    --accent-bg: rgba(163, 113, 247, 0.16);
    --accent-border: rgba(163, 113, 247, 0.6);

    --focus: #58a6ff;
    --shadow: 0 8px 24px rgba(0, 0, 0, 0.35);
    --radius: 12px;
    --radius-sm: 8px;
  }

  [data-theme="light"] {
    --bg: #f6f8fa;
    --surface: #ffffff;
    --surface-2: #f0f3f7;
    --surface-3: #e6ebf1;
    --border: #d0d7de;
    --border-strong: #8c959f;
    --text: #1f2328;
    --text-muted: #57606a;
    --text-dim: #6e7781;

    --done: #1a7f37;
    --done-bg: rgba(26, 127, 55, 0.1);
    --done-border: rgba(26, 127, 55, 0.45);

    --prog: #9a6700;
    --prog-bg: rgba(154, 103, 0, 0.11);
    --prog-border: rgba(154, 103, 0, 0.5);

    --plan: #0969da;
    --plan-bg: rgba(9, 105, 218, 0.1);
    --plan-border: rgba(9, 105, 218, 0.45);

    --block: #cf222e;
    --block-bg: rgba(207, 34, 46, 0.1);
    --block-border: rgba(207, 34, 46, 0.45);

    --accent: #8250df;
    --accent-bg: rgba(130, 80, 223, 0.11);
    --accent-border: rgba(130, 80, 223, 0.45);

    --focus: #0969da;
    --shadow: 0 6px 18px rgba(31, 35, 40, 0.08);
  }

  * { box-sizing: border-box; }

  body {
    margin: 0;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
    background: var(--bg);
    color: var(--text);
    line-height: 1.45;
  }

  a { color: var(--plan); text-decoration: none; }
  a:hover { text-decoration: underline; }

  button, a, [tabindex="0"] {
    outline: none;
  }
  button:focus-visible, a:focus-visible, [tabindex="0"]:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }

  .app-shell {
    max-width: 1480px;
    margin: 0 auto;
    padding: 16px 20px 48px;
  }

  /* Header */
  .topbar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    padding: 14px 18px;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    box-shadow: var(--shadow);
  }
  .topbar-title {
    display: flex;
    flex-direction: column;
    gap: 4px;
  }
  .topbar-title h1 {
    margin: 0;
    font-size: 1.18rem;
    font-weight: 700;
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }
  .topbar-sub {
    font-size: 0.84rem;
    color: var(--text-muted);
    display: flex;
    align-items: center;
    gap: 10px;
    flex-wrap: wrap;
  }
  .topbar-actions {
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }

  .badge {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 3px 9px;
    border-radius: 999px;
    font-size: 0.76rem;
    font-weight: 600;
    border: 1px solid var(--border);
    background: var(--surface-2);
    color: var(--text);
    white-space: nowrap;
  }
  .badge.done { background: var(--done-bg); border-color: var(--done-border); color: var(--done); }
  .badge.in-progress { background: var(--prog-bg); border-color: var(--prog-border); color: var(--prog); }
  .badge.planned { background: var(--plan-bg); border-color: var(--plan-border); color: var(--plan); }
  .badge.blocked { background: var(--block-bg); border-color: var(--block-border); color: var(--block); }
  .badge.accent { background: var(--accent-bg); border-color: var(--accent-border); color: var(--accent); }

  .btn {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    padding: 6px 12px;
    font-size: 0.82rem;
    font-weight: 600;
    border-radius: var(--radius-sm);
    border: 1px solid var(--border);
    background: var(--surface-2);
    color: var(--text);
    cursor: pointer;
    transition: background 0.14s ease, border-color 0.14s ease;
  }
  .btn:hover { background: var(--surface-3); border-color: var(--border-strong); }
  .btn.primary { background: var(--plan-bg); border-color: var(--plan-border); color: var(--plan); }
  .btn.primary:hover { filter: brightness(1.08); }
  .btn.chosen-btn { background: var(--done-bg); border-color: var(--done-border); color: var(--done); }

  /* Progress + Focus Ribbon */
  .status-strip {
    margin-top: 14px;
    display: grid;
    grid-template-columns: 1.4fr 1fr;
    gap: 12px;
  }
  @media (max-width: 960px) {
    .status-strip { grid-template-columns: 1fr; }
  }
  .card {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    padding: 14px 16px;
  }
  .focus-banner {
    border-color: var(--prog-border);
    background: linear-gradient(135deg, var(--prog-bg), var(--surface) 60%);
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .focus-banner-head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 8px;
    flex-wrap: wrap;
  }
  .focus-banner h2 {
    margin: 0;
    font-size: 0.96rem;
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .pulse-dot {
    width: 10px;
    height: 10px;
    border-radius: 50%;
    background: var(--prog);
    box-shadow: 0 0 0 4px var(--prog-bg);
    display: inline-block;
  }
  .progress-metrics {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .progress-bar-track {
    height: 10px;
    border-radius: 999px;
    background: var(--surface-3);
    overflow: hidden;
    display: flex;
  }
  .seg-done { background: var(--done); }
  .seg-prog { background: var(--prog); }
  .seg-plan { background: var(--plan); }
  .seg-block { background: var(--block); opacity: 0.65; }
  .metric-pills {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }

  /* Agent Proposal Banner */
  .proposal-banner {
    margin-top: 14px;
    padding: 12px 16px;
    border-radius: var(--radius);
    border: 1px solid var(--accent-border);
    background: var(--accent-bg);
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    flex-wrap: wrap;
  }
  .proposal-banner.hidden { display: none; }

  /* Navigation Tabs */
  .nav-bar {
    margin-top: 16px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    flex-wrap: wrap;
  }
  .tabs {
    display: inline-flex;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
    padding: 4px;
    gap: 4px;
  }
  .tab {
    padding: 7px 14px;
    font-size: 0.85rem;
    font-weight: 600;
    border: none;
    border-radius: 6px;
    background: transparent;
    color: var(--text-muted);
    cursor: pointer;
  }
  .tab[aria-selected="true"] {
    background: var(--surface-3);
    color: var(--text);
  }
  .filter-pills {
    display: flex;
    align-items: center;
    gap: 6px;
    flex-wrap: wrap;
  }
  .pill {
    padding: 5px 10px;
    font-size: 0.78rem;
    font-weight: 600;
    border-radius: 999px;
    border: 1px solid var(--border);
    background: var(--surface);
    color: var(--text-muted);
    cursor: pointer;
  }
  .pill.active {
    background: var(--plan-bg);
    border-color: var(--plan-border);
    color: var(--plan);
  }

  /* Map Canvas */
  .canvas-wrap {
    margin-top: 12px;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    overflow: hidden;
  }
  .canvas-toolbar {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 10px 14px;
    border-bottom: 1px solid var(--border);
    background: var(--surface-2);
    gap: 10px;
    flex-wrap: wrap;
    font-size: 0.8rem;
    color: var(--text-muted);
  }
  .legend {
    display: flex;
    align-items: center;
    gap: 12px;
    flex-wrap: wrap;
  }
  .legend-item {
    display: inline-flex;
    align-items: center;
    gap: 5px;
  }
  .swatch {
    width: 11px;
    height: 11px;
    border-radius: 3px;
    display: inline-block;
  }
  .svg-scroll {
    width: 100%;
    overflow-x: auto;
    padding: 10px 8px 6px;
  }
  #roadmap-svg {
    width: 100%;
    min-width: 980px;
    height: auto;
    display: block;
  }
  .dag-node { cursor: pointer; transition: opacity 0.15s ease; }
  .dag-node.dimmed { opacity: 0.25; }
  .dag-edge { transition: opacity 0.15s ease, stroke-width 0.15s ease; }
  .dag-edge.dimmed { opacity: 0.14; }

  /* Step Detail Panel */
  .detail-panel {
    margin-top: 16px;
    display: grid;
    grid-template-columns: 1fr;
    gap: 16px;
  }
  .step-header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 12px;
    flex-wrap: wrap;
    border-bottom: 1px solid var(--border);
    padding-bottom: 12px;
    margin-bottom: 12px;
  }
  .step-header h2 { margin: 0 0 4px; font-size: 1.12rem; }
  .step-meta-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
    gap: 10px;
    margin-bottom: 14px;
  }
  .meta-box {
    background: var(--surface-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
    padding: 10px 12px;
    font-size: 0.84rem;
  }
  .meta-box h3 {
    margin: 0 0 4px;
    font-size: 0.76rem;
    text-transform: uppercase;
    letter-spacing: 0.04em;
    color: var(--text-muted);
  }
  .checklist {
    list-style: none;
    padding: 0;
    margin: 0;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .checklist li {
    display: flex;
    align-items: flex-start;
    gap: 8px;
    padding: 8px 10px;
    background: var(--surface-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
    font-size: 0.85rem;
  }
  .checklist li.done-task { border-color: var(--done-border); background: var(--done-bg); }
  .check-icon { flex-shrink: 0; font-size: 0.95rem; margin-top: 1px; }
  .subitems {
    margin: 6px 0 0;
    padding-left: 18px;
    color: var(--text-muted);
    font-size: 0.8rem;
  }

  /* Decision Cards & SVG Diagrams */
  .decision-stack {
    display: flex;
    flex-direction: column;
    gap: 18px;
    margin-top: 14px;
  }
  .decision-card {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius);
    padding: 16px;
    box-shadow: var(--shadow);
  }
  .decision-card.focused {
    border-color: var(--accent-border);
    box-shadow: 0 0 0 2px var(--accent-bg), var(--shadow);
  }
  .decision-head {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 12px;
    flex-wrap: wrap;
    margin-bottom: 10px;
  }
  .decision-head h3 {
    margin: 0 0 4px;
    font-size: 1.04rem;
    display: flex;
    align-items: center;
    gap: 8px;
    flex-wrap: wrap;
  }
  .decision-summary {
    margin: 0;
    font-size: 0.87rem;
    color: var(--text-muted);
  }

  .options-grid {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(380px, 1fr));
    gap: 14px;
    margin-top: 12px;
  }
  @media (max-width: 840px) {
    .options-grid { grid-template-columns: 1fr; }
  }
  .option-box {
    border: 1.5px solid var(--border);
    border-radius: var(--radius-sm);
    background: var(--surface-2);
    padding: 12px;
    display: flex;
    flex-direction: column;
    gap: 10px;
    position: relative;
  }
  .option-box.verdict-chosen {
    border-color: var(--done-border);
    background: linear-gradient(180deg, var(--done-bg), var(--surface-2) 55%);
  }
  .option-box.verdict-rejected {
    border-color: var(--block-border);
    background: linear-gradient(180deg, var(--block-bg), var(--surface-2) 55%);
    opacity: 0.92;
  }
  .option-box.verdict-proposed {
    border-color: var(--plan-border);
    background: linear-gradient(180deg, var(--plan-bg), var(--surface-2) 55%);
  }
  .option-box.verdict-alternative {
    border-color: var(--prog-border);
    background: linear-gradient(180deg, var(--prog-bg), var(--surface-2) 55%);
  }
  .option-box.draft-selected {
    border-color: var(--accent);
    box-shadow: 0 0 0 2px var(--accent-bg);
  }
  .option-head {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 8px;
  }
  .option-title {
    font-weight: 700;
    font-size: 0.92rem;
    margin: 0;
  }
  .option-tagline {
    font-size: 0.8rem;
    color: var(--text-muted);
    margin: 2px 0 0;
  }
  .diagram-frame {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 6px;
    overflow-x: auto;
  }
  .diagram-frame svg {
    width: 100%;
    min-width: 340px;
    height: auto;
    display: block;
  }
  .reasons-list {
    margin: 0;
    padding-left: 18px;
    font-size: 0.82rem;
    color: var(--text);
    display: flex;
    flex-direction: column;
    gap: 4px;
  }

  /* SDK Comparison Strip */
  .sdk-strip {
    margin-top: 12px;
    padding: 10px 12px;
    border-radius: var(--radius-sm);
    background: var(--surface-2);
    border: 1px dashed var(--border-strong);
  }
  .sdk-strip-title {
    font-size: 0.74rem;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.05em;
    color: var(--text-muted);
    margin-bottom: 6px;
  }
  .sdk-grid {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }
  .sdk-chip {
    font-size: 0.79rem;
    padding: 5px 9px;
    border-radius: 6px;
    background: var(--surface);
    border: 1px solid var(--border);
  }
  .sdk-chip strong { color: var(--plan); }

  /* Draft Export Box */
  .draft-export {
    margin-top: 16px;
    padding: 14px 16px;
    border-radius: var(--radius);
    border: 1px solid var(--accent-border);
    background: var(--surface);
  }
  .draft-export pre {
    margin: 10px 0 0;
    padding: 10px 12px;
    background: var(--surface-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-sm);
    font-size: 0.8rem;
    overflow-x: auto;
    white-space: pre-wrap;
  }

  .sr-only {
    position: absolute;
    width: 1px;
    height: 1px;
    padding: 0;
    margin: -1px;
    overflow: hidden;
    clip: rect(0, 0, 0, 0);
    border: 0;
  }
  .hidden { display: none !important; }
</style>
</head>
<body>
<div class="app-shell">
  <header class="topbar">
    <div class="topbar-title">
      <h1>
        <span id="roadmap-title">Authentication Roadmap</span>
        <span id="overall-badge" class="badge in-progress">🟡 In progress</span>
        <span id="mode-badge" class="badge accent"></span>
      </h1>
      <div class="topbar-sub">
        <span id="source-link-wrap"></span>
        <span id="last-updated"></span>
      </div>
    </div>
    <div class="topbar-actions">
      <button type="button" id="btn-refresh" class="btn hidden">↻ Refresh from .md</button>
      <button type="button" id="btn-theme" class="btn" aria-label="Toggle color theme">☀ Light / Dark</button>
    </div>
  </header>

  <section class="status-strip" aria-label="Current progress and focus">
    <div class="card focus-banner">
      <div class="focus-banner-head">
        <h2><span class="pulse-dot" aria-hidden="true"></span> Next Up: Step 7 (Credential Chain) &amp; Step 8 (Client Retrofit)</h2>
        <span class="badge done">✅ Steps 1–4 &amp; 6 Complete (30 Unit Test Files, 260 Tests Passing)</span>
      </div>
      <div style="font-size: 0.85rem; color: var(--text-muted);">
        Both <strong>Step 7</strong> (<code>ManagedIdentityCredential</code>, <code>AzureCliCredential</code>, <code>AzureDeveloperCliCredential</code>, <code>DefaultCredential</code>) and <strong>Step 8</strong> (Blob/Queue/Table/AppConfig Entra constructors) are now unblocked. Parallel tracks: <strong>Step 5</strong> &amp; <strong>Step 10</strong>.
      </div>
      <div style="display:flex; gap:8px; flex-wrap:wrap; margin-top:2px;">
        <button type="button" class="btn chosen-btn" id="btn-jump-locked">✅ Review Locked Decisions (Steps 1–3)</button>
        <button type="button" class="btn primary" id="btn-jump-open">⏸ View Phase 2 Deferred (Gate 2.5)</button>
      </div>
    </div>

    <div class="card progress-metrics">
      <div style="display:flex; justify-content:space-between; align-items:baseline; gap:8px;">
        <strong style="font-size:0.9rem;">Roadmap Completion</strong>
        <span id="task-summary" style="font-size:0.84rem; color:var(--text-muted);"></span>
      </div>
      <div class="progress-bar-track" id="progress-track" aria-label="Step status breakdown"></div>
      <div class="metric-pills" id="metric-pills"></div>
    </div>
  </section>

  <section id="proposal-banner" class="proposal-banner hidden" aria-live="polite"></section>

  <nav class="nav-bar" aria-label="Canvas views">
    <div class="tabs" role="tablist">
      <button type="button" class="tab" role="tab" id="tab-map" data-view="map" aria-selected="true">🗺 Roadmap Graph &amp; Steps</button>
      <button type="button" class="tab" role="tab" id="tab-decisions" data-view="decisions" aria-selected="false">🔀 All Decision Diagrams</button>
      <button type="button" class="tab" role="tab" id="tab-workbench" data-view="workbench" aria-selected="false">⚖ Open Proposals (Step 2)</button>
    </div>
    <div class="filter-pills" id="map-filters" aria-label="Filter steps">
      <button type="button" class="pill active" id="pill-all-steps" data-filter="all">All ${roadmap.totals.stepsTotal}</button>
      <button type="button" class="pill" data-filter="in-progress">🟡 Active</button>
      <button type="button" class="pill" data-filter="done">✅ Done</button>
      <button type="button" class="pill" data-filter="planned">⬜ Planned</button>
      <button type="button" class="pill" data-filter="blocked">⛔ Blocked</button>
      <button type="button" class="pill" data-filter="open-decisions">⚖ Open Gates</button>
    </div>
  </nav>

  <main>
    <section id="view-map" aria-label="Roadmap dependency canvas">
      <div class="canvas-wrap">
        <div class="canvas-toolbar">
          <div class="legend">
            <span class="legend-item"><span class="swatch" style="background:var(--done)"></span> Done</span>
            <span class="legend-item"><span class="swatch" style="background:var(--prog)"></span> In Progress</span>
            <span class="legend-item"><span class="swatch" style="background:var(--plan)"></span> Planned</span>
            <span class="legend-item"><span class="swatch" style="background:var(--block)"></span> Blocked</span>
            <span class="legend-item">━━ Hard blocker</span>
            <span class="legend-item">┅┅ Partial / conditional dependency</span>
          </div>
          <span>Click any step node to inspect blockers, tasks &amp; decision diagrams</span>
        </div>
        <div class="svg-scroll">
          <svg id="roadmap-svg" viewBox="0 0 1480 715" role="img" aria-label="Authentication roadmap dependency graph"></svg>
        </div>
      </div>

      <div id="step-detail" class="detail-panel"></div>
    </section>

    <section id="view-decisions" class="hidden" aria-label="Chosen vs not chosen decision diagrams">
      <div style="margin-top:12px; display:flex; align-items:center; justify-content:space-between; flex-wrap:wrap; gap:10px;">
        <div class="filter-pills" id="decision-filters">
          <button type="button" class="pill active" data-dfilter="all">All Decisions</button>
          <button type="button" class="pill" data-dfilter="locked">✅ Locked Choices</button>
          <button type="button" class="pill" data-dfilter="open">⚖ Open v1 Gates</button>
          <button type="button" class="pill" data-dfilter="deferred">⏸ Phase 2 / Deferred</button>
          <button type="button" class="pill" data-dfilter="planned">📋 Planned Architecture</button>
        </div>
        <span style="font-size:0.82rem; color:var(--text-muted);">Side-by-side diagrams of chosen, rejected, and proposed architectures + official Azure SDK comparisons</span>
      </div>
      <div id="decisions-container" class="decision-stack"></div>
    </section>

    <section id="view-workbench" class="hidden" aria-label="Open proposal workbench">
      <div class="card" style="margin-top:12px;">
        <strong style="font-size:0.95rem;">Step 2 Open Decision Workbench (v1 Blocking Gates: 2.4, 2.6, 2.7)</strong>
        <p style="margin:6px 0 0; font-size:0.85rem; color:var(--text-muted);">
          Click <em>Select as Draft Choice</em> on any open v1 gate below to compare visual impact and generate a ready-to-paste Markdown summary for <code>auth-roadmap.md</code>. Phase 2 / deferred items appear separately below.
        </p>
      </div>
      <div id="workbench-container" class="decision-stack"></div>
      <div id="draft-export" class="draft-export"></div>
      <div id="workbench-deferred" class="decision-stack" style="margin-top:20px;"></div>
    </section>
  </main>

  <div id="live-status" class="sr-only" aria-live="polite"></div>
</div>

<script type="application/json" id="initial-data">${safeJsonForScript(initialPayload)}</script>
<script>
(function () {
  const payload = JSON.parse(document.getElementById('initial-data').textContent);
  let state = {
    mode: payload.mode,
    roadmap: payload.roadmap,
    decisions: payload.decisions,
    selectedStep: (payload.uiState && payload.uiState.selectedStep) || 2,
    activeView: (payload.uiState && payload.uiState.activeView) || 'map',
    focusedDecisionId: (payload.uiState && payload.uiState.focusedDecisionId) || null,
    draftChoices: (payload.uiState && payload.uiState.draftChoices) || {},
    activeProposal: (payload.uiState && payload.uiState.activeProposal) || null,
    mapFilter: 'all',
    decisionFilter: 'all',
  };

  if (state.mode === 'standalone') {
    try {
      const saved = JSON.parse(localStorage.getItem('perl-azure-sdk-auth-drafts') || '{}');
      if (saved && typeof saved === 'object') state.draftChoices = { ...state.draftChoices, ...saved };
    } catch {}
  }

  function esc(str) {
    return String(str == null ? '' : str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function announce(msg) {
    const el = document.getElementById('live-status');
    if (el) el.textContent = msg;
  }

  function statusColorVar(status) {
    if (status === 'done') return 'var(--done)';
    if (status === 'in-progress') return 'var(--prog)';
    if (status === 'blocked') return 'var(--block)';
    return 'var(--plan)';
  }

  function statusBgVar(status) {
    if (status === 'done') return 'var(--done-bg)';
    if (status === 'in-progress') return 'var(--prog-bg)';
    if (status === 'blocked') return 'var(--block-bg)';
    return 'var(--plan-bg)';
  }

  function statusBorderVar(status) {
    if (status === 'done') return 'var(--done-border)';
    if (status === 'in-progress') return 'var(--prog-border)';
    if (status === 'blocked') return 'var(--block-border)';
    return 'var(--plan-border)';
  }

  function toneStyle(tone) {
    switch (tone) {
      case 'chosen': return { fill: 'var(--done-bg)', stroke: 'var(--done)', text: 'var(--text)' };
      case 'rejected': return { fill: 'var(--block-bg)', stroke: 'var(--block)', text: 'var(--text)' };
      case 'warn': return { fill: 'var(--prog-bg)', stroke: 'var(--prog)', text: 'var(--text)' };
      case 'accent': return { fill: 'var(--accent-bg)', stroke: 'var(--accent)', text: 'var(--text)' };
      case 'muted': return { fill: 'var(--surface-3)', stroke: 'var(--border-strong)', text: 'var(--text-muted)' };
      default: return { fill: 'var(--surface-2)', stroke: 'var(--border-strong)', text: 'var(--text)' };
    }
  }

  function renderMiniDiagramSvg(diagram, uid) {
    const w = diagram.width || 480;
    const h = diagram.height || 195;
    const nodeMap = new Map();
    (diagram.nodes || []).forEach((n) => nodeMap.set(n.id, n));

    let groupsHtml = '';
    for (const g of (diagram.groups || [])) {
      const s = toneStyle(g.tone);
      groupsHtml += \`
        <rect x="\${g.x}" y="\${g.y}" width="\${g.w}" height="\${g.h}" rx="10"
          fill="\${s.fill}" stroke="\${s.stroke}" stroke-width="1.2" stroke-dasharray="5 3" />
        <text x="\${g.x + 10}" y="\${g.y + 18}" fill="\${s.stroke}" font-size="11" font-weight="700">\${esc(g.title)}</text>
      \`;
    }

    let edgesHtml = '';
    for (const e of (diagram.edges || [])) {
      const a = nodeMap.get(e.from);
      const b = nodeMap.get(e.to);
      if (!a || !b) continue;
      const ax = a.x + a.w / 2;
      const ay = a.y + a.h / 2;
      const bx = b.x + b.w / 2;
      const by = b.y + b.h / 2;

      let x1 = ax, y1 = ay, x2 = bx, y2 = by;
      if (Math.abs(bx - ax) >= Math.abs(by - ay)) {
        if (bx >= ax) { x1 = a.x + a.w; x2 = b.x; }
        else { x1 = a.x; x2 = b.x + b.w; }
      } else {
        if (by >= ay) { y1 = a.y + a.h; y2 = b.y; }
        else { y1 = a.y; y2 = b.y + b.h; }
      }

      const mx = (x1 + x2) / 2;
      const my = (y1 + y2) / 2 + (e.curve || 0);
      const pathD = e.curve
        ? \`M \${x1} \${y1} Q \${mx} \${my} \${x2} \${y2}\`
        : \`M \${x1} \${y1} L \${x2} \${y2}\`;
      const stroke = e.crossed ? 'var(--block)' : 'var(--text-muted)';
      const dash = e.dashed ? 'stroke-dasharray="4 3"' : '';
      const marker = e.crossed ? \`url(#arrow-red-\${uid})\` : \`url(#arrow-\${uid})\`;

      edgesHtml += \`<path d="\${pathD}" fill="none" stroke="\${stroke}" stroke-width="1.6" \${dash} marker-end="\${marker}" />\`;

      if (e.crossed) {
        const cx = (x1 + x2) / 2;
        const cy = (y1 + y2) / 2;
        edgesHtml += \`
          <line x1="\${cx - 6}" y1="\${cy - 6}" x2="\${cx + 6}" y2="\${cy + 6}" stroke="var(--block)" stroke-width="2.2" />
          <line x1="\${cx + 6}" y1="\${cy - 6}" x2="\${cx - 6}" y2="\${cy + 6}" stroke="var(--block)" stroke-width="2.2" />
        \`;
      }
      if (e.label) {
        const lx = mx;
        const ly = e.curve ? my - 4 : (y1 + y2) / 2 - 5;
        edgesHtml += \`<text x="\${lx}" y="\${ly}" text-anchor="middle" fill="\${e.crossed ? 'var(--block)' : 'var(--text-muted)'}" font-size="10" font-weight="600">\${esc(e.label)}</text>\`;
      }
    }

    let nodesHtml = '';
    for (const n of (diagram.nodes || [])) {
      const s = toneStyle(n.tone);
      const subLines = String(n.sub || '').split('\\n').filter(Boolean);
      const titleY = subLines.length ? n.y + 19 : n.y + n.h / 2 + 4;
      const subs = subLines.map((line, idx) =>
        \`<text x="\${n.x + n.w / 2}" y="\${titleY + 14 + idx * 12}" text-anchor="middle" fill="var(--text-muted)" font-size="10">\${esc(line)}</text>\`
      ).join('');

      nodesHtml += \`
        <rect x="\${n.x}" y="\${n.y}" width="\${n.w}" height="\${n.h}" rx="7"
          fill="\${s.fill}" stroke="\${s.stroke}" stroke-width="1.5" />
        <text x="\${n.x + n.w / 2}" y="\${titleY}" text-anchor="middle" fill="\${s.text}" font-size="11.5" font-weight="700">\${esc(n.title)}</text>
        \${subs}
      \`;
    }

    return \`
      <svg viewBox="0 0 \${w} \${h}" role="img" aria-label="Architecture diagram">
        <defs>
          <marker id="arrow-\${uid}" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--text-muted)" />
          </marker>
          <marker id="arrow-red-\${uid}" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
            <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--block)" />
          </marker>
        </defs>
        \${groupsHtml}
        \${edgesHtml}
        \${nodesHtml}
      </svg>
    \`;
  }

  function renderHeader() {
    document.getElementById('roadmap-title').textContent = state.roadmap.title;
    const badge = document.getElementById('overall-badge');
    badge.textContent = state.roadmap.overallStatus;
    const modeBadge = document.getElementById('mode-badge');
    modeBadge.textContent = state.mode === 'extension' ? '⚡ Live Copilot Canvas' : '📄 Standalone HTML Canvas';

    const sourceWrap = document.getElementById('source-link-wrap');
    if (state.mode === 'standalone') {
      sourceWrap.innerHTML = 'Linked source: <a href="auth-roadmap.md">docs/plans/auth-roadmap/auth-roadmap.md</a>';
    } else {
      sourceWrap.innerHTML = 'Live source: <code>docs/plans/auth-roadmap/auth-roadmap.md</code>';
      document.getElementById('btn-refresh').classList.remove('hidden');
    }

    const mod = state.roadmap.lastModifiedIso ? new Date(state.roadmap.lastModifiedIso).toLocaleString() : '';
    document.getElementById('last-updated').textContent = mod ? \`Synced: \${mod}\` : '';

    const t = state.roadmap.totals;
    const pct = t.tasksTotal ? Math.round((t.tasksDone / t.tasksTotal) * 100) : 0;
    document.getElementById('task-summary').textContent = \`\${t.tasksDone} / \${t.tasksTotal} tasks done (\${pct}%)\`;

    const track = document.getElementById('progress-track');
    const total = Math.max(t.stepsTotal, 1);
    track.innerHTML = \`
      <div class="seg-done" style="width:\${(t.doneSteps / total) * 100}%" title="\${t.doneSteps} Done"></div>
      <div class="seg-prog" style="width:\${(t.inProgressSteps / total) * 100}%" title="\${t.inProgressSteps} In Progress"></div>
      <div class="seg-plan" style="width:\${(t.plannedSteps / total) * 100}%" title="\${t.plannedSteps} Planned"></div>
      <div class="seg-block" style="width:\${(t.blockedSteps / total) * 100}%" title="\${t.blockedSteps} Blocked"></div>
    \`;

    document.getElementById('metric-pills').innerHTML = \`
      <span class="badge done">✅ \${t.doneSteps} Done</span>
      <span class="badge in-progress">🟡 \${t.inProgressSteps} In Progress</span>
      <span class="badge planned">⬜ \${t.plannedSteps} Planned</span>
      <span class="badge blocked">⛔ \${t.blockedSteps} Blocked</span>
    \`;

    const propBanner = document.getElementById('proposal-banner');
    if (state.activeProposal && state.activeProposal.decisionId) {
      const dec = state.decisions.find((d) => d.id === state.activeProposal.decisionId);
      const opt = dec && dec.options.find((o) => o.id === state.activeProposal.optionId);
      propBanner.classList.remove('hidden');
      propBanner.innerHTML = \`
        <div>
          <strong style="color:var(--accent);">⚡ Live Copilot Proposal:</strong>
          <span>\${esc(dec ? dec.gateCode + ' — ' + dec.title : state.activeProposal.decisionId)}:</span>
          <strong>\${esc(opt ? opt.label : state.activeProposal.optionId)}</strong>
          \${state.activeProposal.rationale ? \`<div style="font-size:0.83rem; color:var(--text-muted); margin-top:2px;">\${esc(state.activeProposal.rationale)}</div>\` : ''}
        </div>
        <button type="button" class="btn primary" id="btn-inspect-proposal">Inspect Decision</button>
      \`;
      document.getElementById('btn-inspect-proposal').addEventListener('click', () => {
        state.focusedDecisionId = state.activeProposal.decisionId;
        switchView('workbench');
      });
    } else {
      propBanner.classList.add('hidden');
      propBanner.innerHTML = '';
    }
  }

  function stepMatchesFilter(step) {
    if (state.mapFilter === 'all') return true;
    if (state.mapFilter === 'open-decisions') {
      return state.decisions.some((d) => d.step === step.id && (d.state === 'open' || d.state === 'conditional'));
    }
    return step.status === state.mapFilter;
  }

  function renderDag() {
    const svg = document.getElementById('roadmap-svg');
    const W = 186;
    const H = 96;
    const stepMap = new Map();
    state.roadmap.steps.forEach((s) => stepMap.set(s.id, s));

    const selected = stepMap.get(state.selectedStep);
    const connectedSet = new Set([state.selectedStep]);
    if (selected) {
      selected.upstream.forEach((u) => connectedSet.add(u.step));
      selected.downstream.forEach((d) => connectedSet.add(d.step));
    }

    let edgesSvg = '';
    for (const edge of state.roadmap.edges) {
      const from = stepMap.get(edge.from);
      const to = stepMap.get(edge.to);
      if (!from || !to) continue;
      const x1 = from.layout.x + W;
      const y1 = from.layout.y + H / 2;
      const x2 = to.layout.x;
      const y2 = to.layout.y + H / 2;
      const dx = Math.max(40, (x2 - x1) * 0.48);
      const dPath = \`M \${x1} \${y1} C \${x1 + dx} \${y1}, \${x2 - dx} \${y2}, \${x2} \${y2}\`;

      const isUpstream = edge.to === state.selectedStep;
      const isDownstream = edge.from === state.selectedStep;
      const isRelated = isUpstream || isDownstream;
      const dimmed = state.mapFilter === 'all' && !isRelated;

      let stroke = 'var(--border-strong)';
      let width = 1.6;
      let marker = 'url(#dag-arrow)';
      if (isUpstream) {
        stroke = from.status === 'done' ? 'var(--done)' : 'var(--prog)';
        width = 2.6;
        marker = from.status === 'done' ? 'url(#dag-arrow-done)' : 'url(#dag-arrow-warn)';
      } else if (isDownstream) {
        stroke = 'var(--plan)';
        width = 2.4;
        marker = 'url(#dag-arrow-blue)';
      }

      edgesSvg += \`
        <path class="dag-edge \${dimmed ? 'dimmed' : ''}" d="\${dPath}" fill="none"
          stroke="\${stroke}" stroke-width="\${width}"
          \${edge.kind === 'partial' ? 'stroke-dasharray="5 4"' : ''}
          marker-end="\${marker}">
          <title>Step \${edge.from} → Step \${edge.to}: \${esc(edge.label)}</title>
        </path>
      \`;
    }

    const allPill = document.getElementById('pill-all-steps');
    if (allPill) allPill.textContent = \`All \${state.roadmap.steps.length}\`;

    const nextHereStep = (
      state.roadmap.steps.find((s) => s.status === 'in-progress' && s.id !== 10)
      || state.roadmap.steps.find((s) => s.status === 'planned' && s.upstream.filter((u) => u.kind === 'hard').every((u) => stepMap.get(u.step)?.status === 'done'))
      || state.roadmap.steps.find((s) => s.status !== 'done')
    )?.id;

    let nodesSvg = '';
    for (const step of state.roadmap.steps) {
      const { x, y } = step.layout;
      const isSelected = step.id === state.selectedStep;
      const isHere = step.id === nextHereStep;
      const matches = stepMatchesFilter(step);
      const dimmed = !matches;
      const decs = state.decisions.filter((d) => d.step === step.id);
      const openDecs = decs.filter((d) => d.state === 'open' || d.state === 'conditional').length;
      const pct = step.totalCount ? Math.round((step.doneCount / step.totalCount) * 100) : 0;
      const barW = Math.round(((W - 24) * pct) / 100);

      // Wrap title into 2 concise lines
      const words = step.name.split(' ');
      let l1 = '', l2 = '';
      for (const word of words) {
        if ((l1 + ' ' + word).trim().length <= 24) l1 = (l1 + ' ' + word).trim();
        else l2 = (l2 + ' ' + word).trim();
      }
      if (l2.length > 26) l2 = l2.slice(0, 24) + '…';

      const strokeColor = isSelected ? 'var(--accent)' : statusBorderVar(step.status);
      const strokeW = isSelected ? 3 : 1.8;

      nodesSvg += \`
        <g class="dag-node \${dimmed ? 'dimmed' : ''}" data-step="\${step.id}" tabindex="0" role="button"
           aria-label="Step \${step.id}: \${esc(step.name)}, \${esc(step.statusLabel)}">
          \${isHere ? \`<rect x="\${x - 5}" y="\${y - 5}" width="\${W + 10}" height="\${H + 10}" rx="14" fill="none" stroke="var(--prog)" stroke-width="2" stroke-dasharray="6 3" opacity="0.9" />\` : ''}
          <rect x="\${x}" y="\${y}" width="\${W}" height="\${H}" rx="10"
            fill="\${statusBgVar(step.status)}" stroke="\${strokeColor}" stroke-width="\${strokeW}" />
          <rect x="\${x}" y="\${y}" width="6" height="\${H}" rx="3" fill="\${statusColorVar(step.status)}" />
          <text x="\${x + 14}" y="\${y + 20}" fill="\${statusColorVar(step.status)}" font-size="11" font-weight="800">
            STEP \${step.id} · \${esc(step.statusLabel)}
          </text>
          \${isHere ? \`<text x="\${x + W - 10}" y="\${y + 20}" text-anchor="end" fill="var(--prog)" font-size="10" font-weight="800">HERE</text>\` : ''}
          <text x="\${x + 14}" y="\${y + 40}" fill="var(--text)" font-size="12" font-weight="700">\${esc(l1)}</text>
          <text x="\${x + 14}" y="\${y + 56}" fill="var(--text)" font-size="12" font-weight="700">\${esc(l2)}</text>

          <rect x="\${x + 14}" y="\${y + 68}" width="\${W - 24}" height="5" rx="3" fill="var(--surface-3)" />
          <rect x="\${x + 14}" y="\${y + 68}" width="\${barW}" height="5" rx="3" fill="\${statusColorVar(step.status)}" />

          <text x="\${x + 14}" y="\${y + 88}" fill="var(--text-muted)" font-size="10.5" font-weight="600">
            \${step.doneCount}/\${step.totalCount} tasks
          </text>
          \${decs.length ? \`
            <text x="\${x + W - 10}" y="\${y + 88}" text-anchor="end" fill="\${openDecs ? 'var(--prog)' : 'var(--accent)'}" font-size="10.5" font-weight="700">
              \${openDecs ? \`⚖ \${openDecs} open\` : \`🔀 \${decs.length} dec\`}
            </text>
          \` : ''}
        </g>
      \`;
    }

    svg.innerHTML = \`
      <defs>
        <marker id="dag-arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
          <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--border-strong)" />
        </marker>
        <marker id="dag-arrow-done" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
          <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--done)" />
        </marker>
        <marker id="dag-arrow-warn" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
          <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--prog)" />
        </marker>
        <marker id="dag-arrow-blue" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
          <path d="M 0 1 L 10 5 L 0 9 z" fill="var(--plan)" />
        </marker>
      </defs>
      \${edgesSvg}
      \${nodesSvg}
    \`;

    svg.querySelectorAll('.dag-node').forEach((nodeEl) => {
      const stepId = Number(nodeEl.getAttribute('data-step'));
      nodeEl.addEventListener('click', () => selectStep(stepId));
      nodeEl.addEventListener('keydown', (ev) => {
        if (ev.key === 'Enter' || ev.key === ' ') {
          ev.preventDefault();
          selectStep(stepId);
        }
      });
    });
  }

  function renderDecisionCard(decision, idxOffset) {
    const isFocused = state.focusedDecisionId === decision.id;
    const isOpen = decision.state === 'open' || decision.state === 'conditional';
    const draftOpt = state.draftChoices[decision.id];
    const proposedByAgent = state.activeProposal && state.activeProposal.decisionId === decision.id
      ? state.activeProposal.optionId
      : null;

    let stateBadge = '<span class="badge done">✅ Decision Locked</span>';
    if (decision.state === 'open') stateBadge = '<span class="badge in-progress">⚖ Open Decision</span>';
    else if (decision.state === 'conditional') stateBadge = '<span class="badge accent">⚡ Conditional on Gate 2.4</span>';
    else if (decision.state === 'deferred') stateBadge = '<span class="badge">⏸ Deferred (Phase 2 / Post-v1)</span>';
    else if (decision.state === 'planned' || decision.state === 'in-progress') stateBadge = '<span class="badge planned">📋 Preferred Architecture</span>';

    const optionsHtml = decision.options.map((opt, oIdx) => {
      const verdictMap = {
        chosen: { cls: 'done', label: '✅ CHOSEN' },
        rejected: { cls: 'blocked', label: '❌ NOT CHOSEN' },
        proposed: { cls: 'planned', label: '💡 PROPOSED' },
        alternative: { cls: 'in-progress', label: '⚖ ALTERNATIVE' },
      };
      const v = verdictMap[opt.verdict] || { cls: '', label: opt.verdict };
      const isDraft = draftOpt === opt.id;
      const isAgentProposed = proposedByAgent === opt.id;
      const uid = \`\${decision.id}-\${opt.id}-\${idxOffset}-\${oIdx}\`.replace(/[^a-zA-Z0-9_-]/g, '');

      return \`
        <div class="option-box verdict-\${esc(opt.verdict)} \${isDraft || isAgentProposed ? 'draft-selected' : ''}">
          <div class="option-head">
            <div>
              <p class="option-title">\${esc(opt.label)}</p>
              <p class="option-tagline">\${esc(opt.tagline)}</p>
            </div>
            <div style="display:flex; flex-direction:column; align-items:flex-end; gap:4px;">
              <span class="badge \${v.cls}">\${v.label}</span>
              \${isAgentProposed ? '<span class="badge accent">⚡ Copilot Proposal</span>' : ''}
              \${isDraft ? '<span class="badge accent">★ Your Draft</span>' : ''}
            </div>
          </div>

          <div class="diagram-frame">
            \${renderMiniDiagramSvg(opt.diagram, uid)}
          </div>

          <ul class="reasons-list">
            \${opt.reasons.map((r) => \`<li>\${esc(r)}</li>\`).join('')}
          </ul>

          \${isOpen && opt.verdict !== 'rejected' ? \`
            <div style="margin-top:auto; padding-top:6px;">
              <button type="button" class="btn \${isDraft ? 'chosen-btn' : 'primary'}"
                data-draft-decision="\${esc(decision.id)}" data-draft-option="\${esc(opt.id)}">
                \${isDraft ? '★ Selected as Draft Choice' : 'Select as Draft Choice'}
              </button>
            </div>
          \` : ''}
        </div>
      \`;
    }).join('');

    const sdkHtml = (decision.sdkComparison || []).length ? \`
      <div class="sdk-strip">
        <div class="sdk-strip-title">Official Azure SDK Comparison</div>
        <div class="sdk-grid">
          \${decision.sdkComparison.map((s) => \`
            <span class="sdk-chip"><strong>\${esc(s.sdk)}:</strong> \${esc(s.note)}</span>
          \`).join('')}
        </div>
      </div>
    \` : '';

    return \`
      <article class="decision-card \${isFocused ? 'focused' : ''}" id="dec-\${esc(decision.id)}">
        <div class="decision-head">
          <div>
            <h3>
              <span class="badge">Step \${decision.step}</span>
              <span class="badge accent">\${esc(decision.gateCode)}</span>
              <span>\${esc(decision.title)}</span>
            </h3>
            <p class="decision-summary">\${esc(decision.summary)}</p>
          </div>
          \${stateBadge}
        </div>
        <div class="options-grid">\${optionsHtml}</div>
        \${sdkHtml}
      </article>
    \`;
  }

  function wireDraftButtons(root) {
    root.querySelectorAll('[data-draft-decision]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const decisionId = btn.getAttribute('data-draft-decision');
        const optionId = btn.getAttribute('data-draft-option');
        setDraftChoice(decisionId, optionId);
      });
    });
  }

  function renderStepDetail() {
    const container = document.getElementById('step-detail');
    const step = state.roadmap.steps.find((s) => s.id === state.selectedStep) || state.roadmap.steps[0];
    if (!step) {
      container.innerHTML = '';
      return;
    }

    const mdLink = state.mode === 'standalone'
      ? \`<a class="btn primary" href="auth-roadmap.md#\${esc(step.anchor)}">Open Step \${step.id} in auth-roadmap.md ↗</a>\`
      : \`<span class="badge">Section: #\${esc(step.anchor)}</span>\`;

    const upstreamBadges = step.upstream.length
      ? step.upstream.map((u) => \`<button type="button" class="pill" data-jump-step="\${u.step}">← Step \${u.step} (\${esc(u.label)})</button>\`).join(' ')
      : '<span style="color:var(--text-muted)">None — starting baseline</span>';

    const downstreamBadges = step.downstream.length
      ? step.downstream.map((d) => \`<button type="button" class="pill" data-jump-step="\${d.step}">Step \${d.step} (\${esc(d.label)}) →</button>\`).join(' ')
      : '<span style="color:var(--text-muted)">Final validation gate</span>';

    const stepDecisions = state.decisions.filter((d) => d.step === step.id);

    container.innerHTML = \`
      <div class="card">
        <div class="step-header">
          <div>
            <h2>Step \${step.id}: \${esc(step.name)}</h2>
            <div style="display:flex; gap:8px; flex-wrap:wrap; align-items:center;">
              <span class="badge \${esc(step.status)}">\${esc(step.statusLabel)}</span>
              <span class="badge">\${step.doneCount} / \${step.totalCount} tasks complete</span>
              <span class="badge">Blocker: \${esc(step.blockerText)}</span>
            </div>
          </div>
          <div>\${mdLink}</div>
        </div>

        <div class="step-meta-grid">
          <div class="meta-box">
            <h3>Outcome</h3>
            <div>\${esc(step.outcome || 'See auth-roadmap.md')}</div>
          </div>
          <div class="meta-box">
            <h3>Exit Gate</h3>
            <div>\${esc(step.gate || 'See auth-roadmap.md')}</div>
          </div>
          <div class="meta-box">
            <h3>Depends On (Upstream)</h3>
            <div style="display:flex; flex-wrap:wrap; gap:6px; margin-top:4px;">\${upstreamBadges}</div>
          </div>
          <div class="meta-box">
            <h3>Unblocks (Downstream)</h3>
            <div style="display:flex; flex-wrap:wrap; gap:6px; margin-top:4px;">\${downstreamBadges}</div>
          </div>
        </div>

        <h3 style="margin:0 0 8px; font-size:0.9rem;">Checklist (\${step.doneCount}/\${step.totalCount})</h3>
        <ul class="checklist">
          \${step.tasks.map((t) => \`
            <li class="\${t.done ? 'done-task' : ''}">
              <span class="check-icon" aria-hidden="true">\${t.done ? '✅' : '⬜'}</span>
              <div>
                <div>\${esc(t.text)}</div>
                \${t.subitems && t.subitems.length ? \`
                  <ul class="subitems">
                    \${t.subitems.map((sub) => \`<li>\${esc(sub)}</li>\`).join('')}
                  </ul>
                \` : ''}
              </div>
            </li>
          \`).join('')}
        </ul>
      </div>

      \${stepDecisions.length ? \`
        <div>
          <h3 style="margin:4px 0 0; font-size:0.98rem;">
            Decision Diagrams for Step \${step.id} (\${stepDecisions.length})
          </h3>
          <div class="decision-stack">
            \${stepDecisions.map((d, idx) => renderDecisionCard(d, idx)).join('')}
          </div>
        </div>
      \` : ''}
    \`;

    container.querySelectorAll('[data-jump-step]').forEach((btn) => {
      btn.addEventListener('click', () => selectStep(Number(btn.getAttribute('data-jump-step'))));
    });
    wireDraftButtons(container);
  }

  function renderDecisionsView() {
    const container = document.getElementById('decisions-container');
    const filtered = state.decisions.filter((d) => {
      if (state.decisionFilter === 'all') return true;
      if (state.decisionFilter === 'locked') return d.state === 'locked';
      if (state.decisionFilter === 'open') return d.state === 'open' || d.state === 'conditional';
      if (state.decisionFilter === 'deferred') return d.state === 'deferred';
      return d.state === 'planned' || d.state === 'in-progress';
    });
    container.innerHTML = filtered.map((d, i) => renderDecisionCard(d, 100 + i)).join('');
    wireDraftButtons(container);
  }

  function renderWorkbenchView() {
    const container = document.getElementById('workbench-container');
    const openDecisions = state.decisions.filter((d) => d.state === 'open' || d.state === 'conditional');
    const deferredDecisions = state.decisions.filter((d) => d.state === 'deferred');
    if (openDecisions.length) {
      container.innerHTML = openDecisions.map((d, i) => renderDecisionCard(d, 200 + i)).join('');
      wireDraftButtons(container);
    } else {
      container.innerHTML = \`
        <div class="card" style="border-color: var(--done-border); background: var(--done-bg);">
          <strong style="font-size:0.95rem; color: var(--done);">✅ All v1 Architecture Gates Locked (Steps 1–4 Complete)</strong>
          <p style="margin:6px 0 0; font-size:0.85rem; color:var(--text-muted);">
            No open v1 architecture blockers remain. Next critical-path step is <strong>Step 6</strong> (Core Bearer policy and TokenCredential foundation).
          </p>
        </div>
      \`;
    }

    const deferredContainer = document.getElementById('workbench-deferred');
    if (deferredContainer) {
      deferredContainer.innerHTML = deferredDecisions.length
        ? \`
          <div class="card">
            <strong style="font-size:0.95rem;">⏸ Phase 2 / Post-v1 Deferred Decisions</strong>
            <p style="margin:6px 0 0; font-size:0.85rem; color:var(--text-muted);">
              Not part of v1 Entra scope; tracked here for Phase 2 / post-v1 planning.
            </p>
          </div>
          \${deferredDecisions.map((d, i) => renderDecisionCard(d, 300 + i)).join('')}
        \`
        : '';
    }

    const exportBox = document.getElementById('draft-export');
    if (!openDecisions.length) {
      exportBox.classList.add('hidden');
      exportBox.innerHTML = '';
      return;
    }
    exportBox.classList.remove('hidden');
    const lines = [];
    for (const d of openDecisions) {
      const picked = state.draftChoices[d.id];
      const opt = d.options.find((o) => o.id === picked);
      if (opt) {
        lines.push(\`- **\${d.gateCode} (\${d.title})**: \${opt.label} — \${opt.tagline}\`);
      } else {
        lines.push(\`- **\${d.gateCode} (\${d.title})**: _(not yet selected)_\`);
      }
    }
    const mdSnippet = lines.join('\\n');
    exportBox.innerHTML = \`
      <div style="display:flex; justify-content:space-between; align-items:center; gap:8px; flex-wrap:wrap;">
        <strong>Draft Decision Summary (for auth-roadmap.md Step 2)</strong>
        <button type="button" class="btn primary" id="btn-copy-md">📋 Copy Markdown Summary</button>
      </div>
      <pre id="draft-md-pre">\${esc(mdSnippet)}</pre>
    \`;
    document.getElementById('btn-copy-md').addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(mdSnippet);
        announce('Copied draft decision markdown to clipboard.');
        document.getElementById('btn-copy-md').textContent = '✅ Copied!';
        setTimeout(() => {
          const b = document.getElementById('btn-copy-md');
          if (b) b.textContent = '📋 Copy Markdown Summary';
        }, 1600);
      } catch {
        announce('Select and copy the summary text above.');
      }
    });
  }

  function renderActiveView() {
    const views = ['map', 'decisions', 'workbench'];
    for (const v of views) {
      document.getElementById('view-' + v).classList.toggle('hidden', state.activeView !== v);
      const tab = document.getElementById('tab-' + v);
      tab.setAttribute('aria-selected', state.activeView === v ? 'true' : 'false');
    }
    document.getElementById('map-filters').classList.toggle('hidden', state.activeView !== 'map');

    if (state.activeView === 'map') {
      renderDag();
      renderStepDetail();
    } else if (state.activeView === 'decisions') {
      renderDecisionsView();
    } else {
      renderWorkbenchView();
    }

    if (state.focusedDecisionId) {
      const target = document.getElementById('dec-' + state.focusedDecisionId);
      if (target) target.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }

  function postAction(endpoint, body) {
    if (state.mode !== 'extension') return;
    fetch(endpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body || {}),
    }).catch(() => {});
  }

  function selectStep(stepId) {
    state.selectedStep = stepId;
    state.focusedDecisionId = null;
    if (state.activeView !== 'map') state.activeView = 'map';
    renderActiveView();
    announce('Selected Step ' + stepId);
    postAction('/api/select-step', { step: stepId });
  }

  function switchView(viewName) {
    state.activeView = viewName;
    renderActiveView();
    announce('Switched to ' + viewName + ' view');
    postAction('/api/view', { activeView: viewName });
  }

  function setDraftChoice(decisionId, optionId) {
    state.draftChoices[decisionId] = optionId;
    if (state.mode === 'standalone') {
      try { localStorage.setItem('perl-azure-sdk-auth-drafts', JSON.stringify(state.draftChoices)); } catch {}
    } else {
      postAction('/api/draft-choice', { decisionId, optionId });
    }
    renderActiveView();
    announce(\`Selected draft choice \${optionId} for \${decisionId}\`);
  }

  // Event wiring
  document.querySelectorAll('.tab').forEach((tab) => {
    tab.addEventListener('click', () => switchView(tab.getAttribute('data-view')));
  });

  document.querySelectorAll('#map-filters .pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      state.mapFilter = pill.getAttribute('data-filter');
      document.querySelectorAll('#map-filters .pill').forEach((p) => p.classList.toggle('active', p === pill));
      renderDag();
    });
  });

  document.querySelectorAll('#decision-filters .pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      state.decisionFilter = pill.getAttribute('data-dfilter');
      document.querySelectorAll('#decision-filters .pill').forEach((p) => p.classList.toggle('active', p === pill));
      renderDecisionsView();
    });
  });

  document.getElementById('btn-jump-open').addEventListener('click', () => {
    state.focusedDecisionId = 'gate-2.4';
    switchView('workbench');
  });

  document.getElementById('btn-jump-locked').addEventListener('click', () => {
    state.decisionFilter = 'locked';
    state.focusedDecisionId = 'gate-2.1';
    document.querySelectorAll('#decision-filters .pill').forEach((p) => {
      p.classList.toggle('active', p.getAttribute('data-dfilter') === 'locked');
    });
    switchView('decisions');
  });

  document.getElementById('btn-theme').addEventListener('click', () => {
    const html = document.documentElement;
    html.setAttribute('data-theme', html.getAttribute('data-theme') === 'dark' ? 'light' : 'dark');
  });

  document.getElementById('btn-refresh').addEventListener('click', async () => {
    if (state.mode !== 'extension') return;
    try {
      const res = await fetch('/api/refresh', { method: 'POST' });
      if (res.ok) {
        const next = await res.json();
        applyServerSnapshot(next);
        announce('Roadmap refreshed from auth-roadmap.md');
      }
    } catch {}
  });

  function applyServerSnapshot(snapshot) {
    if (snapshot.roadmap) state.roadmap = snapshot.roadmap;
    if (snapshot.decisions) state.decisions = snapshot.decisions;
    if (snapshot.uiState) {
      state.selectedStep = snapshot.uiState.selectedStep || state.selectedStep;
      state.activeView = snapshot.uiState.activeView || state.activeView;
      state.focusedDecisionId = snapshot.uiState.focusedDecisionId || null;
      state.draftChoices = snapshot.uiState.draftChoices || state.draftChoices;
      state.activeProposal = snapshot.uiState.activeProposal || null;
    }
    renderHeader();
    renderActiveView();
  }

  if (state.mode === 'extension') {
    const es = new EventSource('/api/events');
    es.addEventListener('state', (ev) => {
      try {
        applyServerSnapshot(JSON.parse(ev.data));
      } catch {}
    });
  }

  renderHeader();
  renderActiveView();
})();
</script>
</body>
</html>`;
}
