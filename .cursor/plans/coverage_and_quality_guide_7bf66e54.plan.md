---
name: Coverage and Quality Guide
overview: Yes — this project defines test coverage and code quality gates end-to-end (local IDE → pre-commit → CI). You see results in the terminal, on GitHub PRs, and optionally in Qlty Cloud. For a 4-person startup, fork once, bootstrap each app repo, soft-launch for one week, then require the `quality` check on `main`.
todos:
  - id: fork-standards
    content: Fork engineering-standards to org; fix YOUR-ORG in reusable workflow reference
    status: pending
  - id: bootstrap-app
    content: "Run bootstrap.sh on main app repo; pre-commit install; soft_launch: true"
    status: pending
  - id: verify-github
    content: Open test PR; confirm quality check, diff-cover comment, branch protection
    status: pending
  - id: optional-qlty
    content: Enable Qlty GitHub App (≤5 users) for trend dashboard
    status: pending
  - id: hard-launch
    content: "Week 2–3: soft_launch false, require quality on main, weekly metrics review"
    status: pending
isProject: false
---

# Test Coverage and Code Quality — What Exists and Where to See It

## Short answer

**Yes.** The [engineering-standards](https://github.com/YOUR-ORG/engineering-standards) repo is a **portable quality toolkit** (not an application with its own test suite). It defines:

| Concern | What runs | Default threshold |
|---------|-----------|-------------------|
| **Test coverage (new/changed code)** | pytest / vitest / JaCoCo → **diff-cover** | ≥ 80% lines on the PR diff; ≥ 70% branches ([README](README.md)) |
| **Code quality** | Lint, typecheck, cognitive/cyclomatic complexity, duplication (jscpd), security (Semgrep, bandit, npm audit), secrets | See [README “What gets enforced”](README.md) |

Those checks run in **your application repo** after you run [`scripts/bootstrap.sh`](scripts/bootstrap.sh). This standards repo itself has **no app code** and its [`.github/workflows/quality.yml`](.github/workflows/quality.yml) is a **reusable** workflow (`workflow_call`) — it will not show green/red checks on PRs in *this* repo until an app repo calls it.

```mermaid
flowchart TB
    subgraph local [See locally]
        term[Terminal: check-pr.sh / make quality]
        cursor[Cursor: hooks + rules + skills]
        precommit[git commit: pre-commit]
    end

    subgraph github [See on GitHub]
        checks[PR Checks tab: quality job]
        comment[Sticky PR comment: diff-coverage.md]
        reviewdog[Inline review comments: lint]
        artifacts[Actions artifacts: HTML reports]
    end

    subgraph optional [Optional dashboard]
        qlty[Qlty Cloud - free up to 5 users]
    end

    local --> push[git push + open PR]
    push --> github
    github -.-> qlty
```

---

## Where you see results (by layer)

### 1. Local — before you push

| Command / trigger | What you see |
|-------------------|--------------|
| [`bash .cursor/skills/pre-pr-checklist/scripts/check-pr.sh`](cursor/skills/pre-pr-checklist/scripts/check-pr.sh) | Pass/fail per step + **`STATUS: READY FOR PR`** or list of failures (lint, tests, diff-cover, xenon, Semgrep, jscpd, etc.) |
| `make quality` ([Makefile](Makefile)) | Full local mirror: lint → typecheck → test+coverage → diff-cover → complexity → duplication → security |
| `git commit` | [pre-commit](pre-commit/common.yaml) + [gate-git-commit.sh](cursor/hooks/gate-git-commit.sh) (partial gate; diff-cover only if a coverage report already exists) |
| Cursor while editing | [lint-on-edit.sh](cursor/hooks/lint-on-edit.sh) surfaces linter findings to the agent |

**Note:** The full PR parity suite is **manual or skill-driven** today ([pre-pr-checklist skill](cursor/skills/pre-pr-checklist/SKILL.md)), not automatically on every `git push` (a planned improvement is in [pr_agent_automation plan](.cursor/plans/pr_agent_automation_e00e344a.plan.md)).

### 2. GitHub — on every pull request (after bootstrap)

Once bootstrap wires [`.github/workflows/quality.yml`](.github/workflows/quality.yml) in your **app repo**:

| Surface | Coverage | Code quality |
|---------|----------|----------------|
| **PR → Checks** | `quality` job: tests + **diff-cover gate** (blocks merge) | Same job: ruff/ESLint, mypy/tsc, xenon/eslint-plugin-sonarjs/detekt, Semgrep, jscpd |
| **PR conversation** | Bot comment from **diff-coverage.md** (workflow step in [quality.yml](.github/workflows/quality.yml)) | — |
| **PR diff inline** | — | **reviewdog** comments on changed lines ([reviewdog/README.md](reviewdog/README.md)) |
| **Actions → run → Artifacts** | `diff-coverage.html` | `jscpd-report/`, complexity logs |

Configure **branch protection**: require status check **`quality`** on `main` ([onboarding Step 5](docs/onboarding.md)).

### 3. Optional trend dashboard (good fit for 4 people)

[**Qlty Cloud**](qlty/README.md) — SonarQube-style trends, **free for up to 5 users** (covers a team of 4).

- Coverage trends, hotspots, PR analytics
- **Does not block merge** — blocking stays on OSS tools (diff-cover, Semgrep, etc.)
- Setup: GitHub App + `.qlty/qlty.toml` (copied by bootstrap) + optional `QLTY_COVERAGE_TOKEN`

Weekly KPIs without Qlty: use [docs/metrics.md](docs/metrics.md) (GitHub Actions pass rate, artifact exports).

---

## What gets enforced (reference)

From [README](README.md) and [check-pr.sh](cursor/skills/pre-pr-checklist/scripts/check-pr.sh):

- **Coverage:** diff-cover on changed lines vs `origin/main` (configurable in `.quality.yml` / `--coverage=` at bootstrap)
- **Quality:** lint, typecheck, tests, cognitive complexity (≤15), cyclomatic (≤10), duplication ≤3%, Semgrep ERROR, secret scanning

Project knobs live in **`.quality.yml`** in the app repo (created by bootstrap):

```yaml
soft_launch: true          # week 1: warn instead of block on commit hooks
coverage_threshold: 80
branch_coverage_threshold: 70
```

---

## How to do this for a startup of 4

Recommended **minimal ownership**: one person acts as DevEx (fork + GitHub settings); all four run the same local setup.

### Phase 0 — One-time org setup (~1 hour)

1. **Fork** `engineering-standards` to your GitHub org (or personal account).
2. Replace `CHANGEME-ORG` / `YOUR-ORG` in docs and in the workflow `uses:` line your apps will reference.
3. **Optional but recommended:** [Qlty](https://qlty.sh) — install GitHub App (≤5 seats free); one person creates the org project.

### Phase 1 — Per developer machine (~15 min each)

Follow [docs/onboarding.md](docs/onboarding.md):

```bash
git clone https://github.com/YOUR-ORG/engineering-standards.git ~/engineering-standards
pip install pre-commit diff-cover semgrep xenon radon
```

In **each application repo**:

```bash
cd /path/to/your-app
~/engineering-standards/scripts/bootstrap.sh --stack=python,typescript
# For a gentler start: --coverage=70
pre-commit install --install-hooks
```

Edit app repo `.github/workflows/quality.yml`:

```yaml
uses: YOUR-ORG/engineering-standards/.github/workflows/quality.yml@main
```

Restart Cursor; verify with:

```bash
bash .cursor/skills/pre-pr-checklist/scripts/check-pr.sh
```

### Phase 2 — Soft launch (week 1)

| Action | Who |
|--------|-----|
| Set `soft_launch: true` in `.quality.yml` | DevEx |
| CI runs on PRs but commit hooks **ask** instead of hard-block | Everyone |
| Open one **test PR** to confirm Checks + diff-cover comment | DevEx |
| 15-min standup: “what failed and why” | Whole team |

### Phase 3 — Hard launch (week 2–3)

| Action | Who |
|--------|-----|
| `soft_launch: false` | DevEx |
| Branch protection: **require `quality`** on `main` | DevEx |
| Daily habit: run pre-PR checklist before opening PRs | All 4 |
| Weekly 15-min review using [docs/metrics.md](docs/metrics.md) KPIs | Lead / rotating |

### Phase 4 — Sustain (low overhead)

- Use Cursor skills when stuck: `write-validation-tests` (coverage), `refactor-for-complexity`, `code-review-quality`, `pre-pr-checklist`.
- Exceptions only via [docs/exception-process.md](docs/exception-process.md).
- Quarterly threshold review per [docs/rationale.md](docs/rationale.md).

### Practical tips for a team of 4

- **Do not run SonarQube** — this stack is the intended replacement ([README](README.md)).
- **Start at 70% coverage** if 80% blocks velocity: `bootstrap.sh --coverage=70`, raise later.
- **One repo at a time** — bootstrap your main product first; add services as you touch them.
- **Single source of truth for “are we green?”** — GitHub PR **Checks** tab + local `check-pr.sh` before push.
- **Avoid `--no-verify`** except documented emergencies.

---

## If you only cloned this repo today

You will **not** see coverage or quality checks running *in this repository* — there is no application code here. Clone/bootstrap your **product repo**, then look at:

1. Terminal output of `check-pr.sh`
2. GitHub PR **Checks** and **Artifacts** after the first PR
3. Optional Qlty dashboard after enabling the app

---

## Optional follow-up work (not required to adopt)

The open [PR agent automation plan](.cursor/plans/pr_agent_automation_e00e344a.plan.md) would auto-run the full `check-pr.sh` suite on `git push` / `gh pr create` and add a `babysit-pr` skill — today that full suite is opt-in via the pre-PR checklist.
