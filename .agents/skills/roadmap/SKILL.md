---
name: roadmap
description: "Use when creating, expanding, reviewing, or updating a project roadmap, phased implementation plan, delivery plan, milestone tracker, status chart, blocker map, or roadmap changelog. Ensures human-manageable overview links, explicit dependencies and emoji statuses, detailed alternatives and decision gates, section back-links, and timestamped change tracking."
---

# Roadmap Skill

Create roadmaps that work as both an at-a-glance management view and an executable implementation plan.

## Required Structure

Place these elements near the top, in this order:

1. A literal maintenance statement: `This roadmap should be updated as work is done.`
2. Overall roadmap status when useful.
3. A `Roadmap Overview` heading and table.
4. Goal, scope, baseline, or other orienting context.
5. Detailed implementation sections.
6. A timestamped `Changelog` at the bottom.

The overview table must contain:

| Step # | Name | Blocker | Status |
| --- | --- | --- | --- |
| 1 | Linked step name | Required predecessor or `-` | Emoji plus status text |

Use stable heading-derived GitHub Markdown anchors. For example, `### 1. Define The Contract` links as `#1-define-the-contract`. Link every overview name to its matching detail heading. End every numbered detail section with `[Back to roadmap overview](#roadmap-overview)`. Avoid inline HTML anchors when repository Markdown rules prohibit them.

## Status Vocabulary

Use one consistent status vocabulary across the entire roadmap:

- `⬜ Planned`
- `🟡 In progress`
- `⛔ Blocked`
- `✅ Done`

Do not mark a step done while unchecked required work or a failing gate remains. When a step becomes blocked, name the actual dependency or decision in both the chart and detail section.

## Detail Section Contract

Each step should answer:

1. What outcome does this step produce?
2. What concrete files, components, APIs, or processes change?
3. What tasks are required?
4. What security, reliability, compatibility, and operational constraints apply?
5. Which alternatives exist, and why is one preferred?
6. What focused validation can disprove the implementation?
7. What gate allows the next dependent step to start?

Use checkboxes for trackable work. Keep tasks small enough that status changes are meaningful, but do not turn individual lines of code into roadmap items.

## Alternatives And Decisions

Scrutinize each step before finalizing it. Add an `Alternatives And Decisions` subsection with a table when meaningful choices exist:

| Topic | Preferred approach | Alternative | Tradeoff or rejection reason |
| --- | --- | --- | --- |

Consider at least:

- dependencies and installation portability;
- public API shape and future compatibility;
- data formats and parsing safety;
- authentication and secret handling;
- state persistence and concurrency;
- failure, retry, cancellation, and cleanup behavior;
- local emulator versus real-service differences;
- unit, integration, live, and manual validation options;
- simpler first-slice design versus later extensibility.

Do not list fake alternatives. Record viable choices, concrete tradeoffs, and deferred conditions. State when an attractive guarantee, such as exactly-once delivery, cannot be supported by the proposed architecture.

## Dependency And Ordering Review

Before writing the chart:

1. Identify the smallest step that establishes protocol or requirements.
2. Put shared foundations before consumers.
3. Allow independent steps to branch after their common blocker.
4. Join branches only when integration needs both.
5. Place end-to-end validation after all behavior it proves.

The `Blocker` column describes prerequisites, not general risks. Put risks and mitigations in their own section.

## Changelog Discipline

Keep the changelog at the bottom with this shape:

| Timestamp | Summary |
| --- | --- |
| `YYYY-MM-DD HH:MM:SS ±HH:MM` | Concise description of status, dependency, scope, decision, or structural changes. |

For every roadmap update:

1. Update task checkboxes and detail prose from verified work.
2. Update chart status and blockers in the same edit.
3. Add a timestamped changelog entry.
4. Keep old entries; append newest entries at the top or bottom consistently.
5. Do not claim validation or completion that has not run.

## Review Checklist

- Maintenance statement appears at top.
- Every overview link reaches one detail heading.
- Every detail section links back to overview.
- Step numbering, blockers, statuses, and headings agree.
- Alternatives contain real tradeoffs and a preferred direction.
- Validation gates are executable and outcome-based.
- Risks, non-goals, and deferred work are explicit.
- Changelog contains the current edit with timestamp and offset.
- Markdown diagnostics pass.