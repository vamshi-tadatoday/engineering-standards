---
name: PR Agent Automation
overview: This repo does not include a dedicated PR agent today. The plan adds (1) automatic full PR-check parity on `git push` / `gh pr create` via Cursor hooks, and (2) a new `babysit-pr` skill that keeps a PR merge-ready by fixing CI and triaging comments—chained from the existing pre-PR workflow.
todos:
  - id: split-commit-push-gates
    content: "Refactor gate-git-commit.sh: fast pre-commit on commit, full check-pr.sh on push; add .quality.yml gate modes"
    status: completed
  - id: add-pr-create-hook
    content: Add gate-gh-pr-create.sh + hooks.json entry (600s timeout) to gate gh pr create
    status: completed
  - id: fix-quality-soft
    content: Create scripts/quality-soft.sh and Makefile quality-soft target
    status: completed
  - id: babysit-pr-skill
    content: Add cursor/skills/babysit-pr/ with SKILL.md and watch-pr-ci.sh helper
    status: completed
  - id: chain-pre-pr-skill
    content: "Update pre-pr-checklist skill: fix check-pr path, add Step 9 babysit chain"
    status: completed
  - id: extend-quality-loop
    content: Update quality-loop.sh follow-up messages to reference full check-pr suite
    status: completed
  - id: docs-bootstrap
    content: Update README, architecture.md, onboarding.md, bootstrap.sh for new PR agent workflow
    status: completed
isProject: false
---

# PR Agent and Commit-Time PR Checks

## Current state (answer to your question)

**No — there is no dedicated “PR agent” that runs full PR checks when you commit.**

What exists today is a **layered quality system**, not a single PR agent:

| When | What runs | Full PR parity? |
|------|-----------|-----------------|
| `git commit` | [`gate-git-commit.sh`](cursor/hooks/gate-git-commit.sh) → pre-commit (+ diff-cover if a coverage file already exists) | Partial |
| Agent finishes (subagent) | [`quality-loop.sh`](cursor/hooks/quality-loop.sh) → quick lint + coverage nudge (max 3 loops) | Partial |
| Before push/PR (manual) | [`pre-pr-checklist`](cursor/skills/pre-pr-checklist/SKILL.md) skill → [`check-pr.sh`](cursor/skills/pre-pr-checklist/scripts/check-pr.sh) | **Yes** (local CI mirror) |
| After PR opened | GitHub Actions [`quality.yml`](.github/workflows/quality.yml) in **bootstrapped app repos** + reviewdog | **Yes** (remote merge gate) |

The full check suite in `check-pr.sh` (lint, typecheck, tests, diff-cover, complexity, Semgrep, jscpd, secrets) is **opt-in via skill**, not wired to commit hooks.

```mermaid
flowchart LR
    subgraph today [Today]
        commit[git commit] --> gate[gate-git-commit]
        gate --> pc[pre-commit only]
        push[git push] --> gate
        skill[pre-pr-checklist skill] --> checkpr[check-pr.sh full suite]
        pr[open PR] --> gha[GitHub Actions quality]
    end
```

**Known gap:** [`gate-git-commit.sh`](cursor/hooks/gate-git-commit.sh) references `make quality-soft`, but [`scripts/quality-soft.sh`](scripts/) does not exist in the repo.

---

## Target architecture

```mermaid
flowchart TB
    commit[git commit] --> fastGate[pre-commit fast gate]
    push[git push] --> fullGate[check-pr.sh full gate]
    prCreate[gh pr create] --> prGate[check-pr.sh + readiness report]
    prCreate --> babysit[babysit-pr skill loop]
    babysit --> ghChecks[gh pr checks + comments]
    ghChecks -->|fail| fix[agent fixes scoped issues]
    fix --> push
    ghChecks -->|green| ready[merge-ready]
```

Two complementary pieces:

1. **Deterministic gates (hooks + scripts)** — block or warn before push/PR create
2. **Agent workflow (new skill)** — after PR exists, loop on CI/comments until green (like Cursor’s global [`babysit`](file:///Users/vamshipokala/.cursor/skills-cursor/babysit/SKILL.md) skill, but tailored to this repo’s quality gates)

---

## Part 1: Auto-run full PR checks on push / PR create

### 1a. Split commit vs push behavior in `gate-git-commit.sh`

Refactor [`cursor/hooks/gate-git-commit.sh`](cursor/hooks/gate-git-commit.sh):

- **`git commit`** — keep current fast path: `pre-commit run` (respect `soft_launch` in [`.quality.yml`](scripts/bootstrap.sh))
- **`git push`** — run full suite:
  ```bash
  bash .cursor/skills/pre-pr-checklist/scripts/check-pr.sh
  ```
- Read new `.quality.yml` knobs (with sensible defaults):
  ```yaml
  commit_gate: pre-commit      # pre-commit | none
  push_gate: full              # full | pre-commit | none
  pr_create_gate: full         # used by separate hook
  ```
- Reuse existing `deny_or_warn()` so `soft_launch: true` still warns/asks instead of blocking

### 1b. Add `gate-gh-pr-create.sh` hook

New script + entry in [`cursor/hooks/hooks.json`](cursor/hooks/hooks.json):

```json
{
  "command": ".cursor/hooks/gate-gh-pr-create.sh",
  "matcher": "gh\\s+pr\\s+create",
  "timeout": 600,
  "failClosed": true
}
```

Behavior:
- Run `check-pr.sh` before allowing `gh pr create`
- On success, inject `agent_message` instructing the agent to invoke `babysit-pr` after PR creation
- On failure, deny (or ask in soft launch) with the same tail summary pattern as today

### 1c. Fix missing soft-gate script

Add [`scripts/quality-soft.sh`](scripts/quality-soft.sh) and a `quality-soft` Makefile target (referenced today but missing):
- Runs pre-commit + diff-cover only (fast “soft launch” check)
- Wire `make quality-soft` in the template [`Makefile`](Makefile)

### 1d. Hook timeouts

Update [`cursor/hooks/hooks.json`](cursor/hooks/hooks.json):
- Keep `git commit` timeout at ~120s
- Split push into its own `beforeShellExecution` entry with `matcher: "git\\s+push"` and **timeout: 600** (full test runs can exceed 2 minutes)

### 1e. Extend `quality-loop.sh` (optional but low-cost)

Point subagent follow-ups at the full gate when push is imminent:
- If lint/coverage fails, message should reference `check-pr.sh` (not just `run-checks.sh`) so agent fixes align with CI

---

## Part 2: PR lifecycle agent (`babysit-pr` skill)

### 2a. New skill: `cursor/skills/babysit-pr/SKILL.md`

Port and adapt the global babysit pattern into this repo:

**Triggers:** after `gh pr create`, when user says “babysit this PR”, “get CI green”, or when pre-PR checklist reaches READY and opens a PR.

**Workflow loop:**
1. `gh pr view --json number,url,mergeable,state`
2. `gh pr checks --watch` (or helper script with timeout)
3. Fetch unresolved review comments (`gh api` — filter resolved threads)
4. Fix **in-scope** failures (lint, tests, coverage, complexity) using existing skills:
   - `write-validation-tests` for coverage
   - `refactor-for-complexity` for xenon/radon violations
   - `code-review-quality` for lint/type issues
5. Push fixes, re-watch CI until mergeable + green + comments triaged
6. **Hard rules** (from global babysit): never weaken CI/workflows to pass; abort if failure is out of PR scope

### 2b. Helper script: `cursor/skills/babysit-pr/scripts/watch-pr-ci.sh`

Deterministic polling wrapper the skill (and agent) can call:
- Inputs: PR number, max wait, poll interval
- Outputs: pass/fail summary + failing check names + log URLs
- Keeps agent behavior consistent and testable

### 2c. Chain from existing pre-PR skill

Update [`cursor/skills/pre-pr-checklist/SKILL.md`](cursor/skills/pre-pr-checklist/SKILL.md):
- Add **Step 9**: after successful `gh pr create`, invoke `babysit-pr` until CI is green or report blockers
- Fix the script path in Step 2 (currently says `bash scripts/check-pr.sh`; correct path is `.cursor/skills/pre-pr-checklist/scripts/check-pr.sh`)

### 2d. Steer agents via rules (light touch)

Add a short section to [`cursor/rules/quality-baseline.mdc`](cursor/rules/quality-baseline.mdc) or a tiny new rule:
- “When opening or babysitting a PR, use `pre-pr-checklist` then `babysit-pr`”

---

## Part 3: Documentation and bootstrap

Update these so adopters know the new behavior:

- [`README.md`](README.md) — add “PR agent workflow” row to the enforcement table
- [`docs/architecture.md`](docs/architecture.md) — extend PR lifecycle sequence diagram with push gate + babysit loop
- [`docs/onboarding.md`](docs/onboarding.md) — verify steps: push blocked until `check-pr.sh` passes; babysit after PR open
- [`scripts/bootstrap.sh`](scripts/bootstrap.sh) — copy new skill/scripts; document new `.quality.yml` keys in generated config comment

---

## What this does **not** include

- **No GitHub-hosted AI agent** — CI remains traditional GitHub Actions; the “PR agent” is the Cursor agent following the new skill + hooks
- **No automatic babysit on every commit** — babysit runs after PR creation (hook nudge + skill workflow), not on every local commit
- **No Cursor SDK / Cloud Agent** — that would be a separate follow-up if you want CI babysitting outside the IDE

---

## Verification plan

After implementation, validate in a bootstrapped app repo:

1. `git commit` with lint error → blocked (or asked in soft launch)
2. `git push` with failing tests → blocked; fix → push allowed
3. `gh pr create` with failing diff-cover → blocked before PR is created
4. Open PR with intentional CI failure → invoke babysit skill → agent fixes, pushes, CI goes green
5. Confirm `make quality-soft` works (fixes current broken reference)
