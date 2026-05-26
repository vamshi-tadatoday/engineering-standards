# Engineering Standards

**A portable, multi-stack toolkit for SonarQube-grade code quality—without running a SonarQube server.**

Teams using AI coding assistants (Cursor, Claude Code, GitHub Copilot) ship code faster, but reviews alone rarely catch complexity creep, missing tests, or silent error handling. This repository gives you **defense-in-depth quality gates** from the IDE through CI, using open-source tools for blocking checks and optional SaaS dashboards for trends.

---

## Who this is for

| Audience | How to use this repo |
|----------|----------------------|
| **Engineering leads** | Adopt thresholds, wire CI, review [metrics](docs/metrics.md) weekly |
| **Application developers** | Run [onboarding](docs/onboarding.md), use Cursor rules/skills daily |
| **Platform / DevEx** | Fork, replace `CHANGEME-ORG`, customize `.quality.yml` per org |

Supported stacks: **Python**, **TypeScript/JavaScript**, **JVM (Java/Kotlin)**. More stacks can be added via `pre-commit/` bundles and CI workflow inputs.

---

## How it works

Quality is enforced at five layers. Each layer catches failures the previous one missed; none is optional for production repos.

```mermaid
flowchart TB
    subgraph steer["Steer - before code lands"]
        A[AI agent writes code]
        R["Cursor rules<br/>quality-baseline, tests-required"]
        S["Cursor skills<br/>review, refactor, write-tests, pre-pr, babysit-pr"]
    end

    subgraph local["Block locally"]
        H["Cursor hooks<br/>lint-on-edit, gate-git-commit, gate-gh-pr-create"]
        P["pre-commit<br/>lint, secrets, coverage smoke"]
    end

    subgraph remote["Block on merge"]
        GHA[GitHub Actions quality workflow]
        DC["diff-cover - 80% line coverage on diff"]
        SEC["Semgrep, bandit, npm audit"]
        DUP["jscpd - 3% max duplication"]
        CC["xenon, eslint-plugin-sonarjs, detekt, PMD"]
        RD[reviewdog inline PR comments]
    end

    subgraph observe["Observe - non-blocking"]
        Q["Qlty Cloud dashboard<br/>optional, free up to 5 users"]
    end

    A --> R --> S --> H --> P
    P -->|git push| GHA
    GHA --> DC
    GHA --> SEC
    GHA --> DUP
    GHA --> CC
    GHA --> RD
    GHA -.->|upload coverage| Q

    style steer fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    style local fill:#CCFBF1,stroke:#0F766E,color:#134E4A
    style remote fill:#FEE2E2,stroke:#DC2626,color:#991B1B
    style observe fill:#EDE9FE,stroke:#7C3AED,color:#5B21B6
```

See [docs/architecture.md](docs/architecture.md) for sequence diagrams, PR lifecycle, and tool wiring. Diagram colors are defined in [docs/README.md](docs/README.md#diagram-color-legend-light-mode).

---

## Quick start

### 1. Clone this repository

```bash
git clone https://github.com/YOUR-ORG/engineering-standards.git ~/engineering-standards
```

Replace `YOUR-ORG` with your GitHub organization (or your username for a personal fork).

### 2. Bootstrap a project repository

```bash
cd /path/to/your-application-repo
~/engineering-standards/scripts/bootstrap.sh --stack=python,typescript
pre-commit install --install-hooks
```

Edit `.github/workflows/quality.yml` in the **application** repo and set the reusable workflow reference to your fork:

```yaml
uses: YOUR-ORG/engineering-standards/.github/workflows/quality.yml@main
```

### 3. Configure GitHub

| Step | Action |
|------|--------|
| Branch protection | Require the `quality` check on `main` |
| Optional secrets | `QLTY_COVERAGE_TOKEN` (Qlty dashboard), `SEMGREP_APP_TOKEN` (Semgrep Cloud) |
| Optional app | Install [Qlty GitHub App](https://qlty.sh) for trend dashboards |

No SonarQube server or `SONAR_TOKEN` is required.

### 4. Verify locally

```bash
bash .cursor/skills/pre-pr-checklist/scripts/check-pr.sh
```

Restart Cursor after bootstrap so rules and hooks load.

### PR agent workflow

Cursor hooks and skills automate PR readiness end-to-end:

| Stage | What runs | Blocks? |
|-------|-----------|---------|
| `git commit` | pre-commit (fast gate) | Yes (or warn in soft launch) |
| `git push` | full `check-pr.sh` suite (CI parity) | Yes (or warn in soft launch) |
| `gh pr create` | full `check-pr.sh` + babysit reminder | Yes (or warn in soft launch) |
| After PR open | `babysit-pr` skill watches CI and fixes failures | Agent-driven loop |

Configure gate modes in `.quality.yml`: `commit_gate`, `push_gate`, `pr_create_gate` (`pre-commit`, `full`, or `none`).

---

## What gets enforced

### Coverage (new/changed code)

| Metric | Threshold | Tool |
|--------|-------------|------|
| Line coverage on diff | ≥ 80% | [diff-cover](https://github.com/Bachmann1234/diff-cover) |
| Branch coverage on diff | ≥ 70% | diff-cover |
| Per-file floor | ≥ 60% | Project policy in `.quality.yml` |

Legacy code is grandfathered until touched—see [rationale](docs/rationale.md#coverage--80-line---70-branch-on-new-code).

### Complexity (SonarSource-aligned)

| Rule | Limit | Python | TypeScript | JVM |
|------|-------|--------|------------|-----|
| Cognitive complexity / function | ≤ 15 | xenon + radon | eslint-plugin-sonarjs | detekt / PMD |
| Cyclomatic complexity / function | ≤ 10 | radon | eslint | PMD |
| Function length | ≤ 60 lines | policy | policy | policy |
| Parameter count | ≤ 5 | policy | policy | policy |

### Security and reliability

- No hard-coded secrets ([detect-secrets](https://github.com/Yelp/detect-secrets) baseline in pre-commit)
- No swallowed exceptions; typed errors with context
- Structured logging (no raw `print` in production paths)
- [Semgrep](semgrep/README.md) blocks on ERROR-level findings

### Tests

Every change ships tests with happy-path, error, and boundary cases—no placeholder assertions. Cursor skill `write-validation-tests` scaffolds coverage gaps.

### Duplication

≤ 3% duplicated lines ([jscpd](jscpd/README.md)), aligned with SonarQube’s `new_duplicated_lines_density` gate.

---

## Repository layout

```
engineering-standards/
├── .github/workflows/quality.yml   # Reusable CI workflow (callable from app repos)
├── cursor/
│   ├── rules/                      # Always-on agent guidance (.mdc)
│   ├── skills/                     # Named workflows (review, tests, refactor, pre-pr, babysit-pr)
│   └── hooks/                      # IDE gates (lint on save, commit/push/PR create gates)
├── scripts/
│   └── quality-soft.sh             # Fast soft-launch gate (pre-commit + diff-cover)
├── pre-commit/                     # Stack bundles (common + python | typescript | jvm)
├── ci/github-actions/              # Mirror of workflow (reference copy)
├── qlty/                           # Qlty Cloud config (observation-only)
├── semgrep/                        # Custom Semgrep rules template
├── jscpd/                          # Duplication detector config
├── reviewdog/                      # Inline PR comment patterns
├── scripts/bootstrap.sh            # One-command installer into app repos
└── docs/                           # Onboarding, architecture, rationale, exceptions, metrics
```

---

## Tool map

| Capability | OSS gate (blocks merge) | Optional SaaS (observation) |
|------------|-------------------------|-----------------------------|
| Cognitive complexity (TS) | eslint-plugin-sonarjs | Qlty |
| Cognitive complexity (Python) | xenon + radon | Qlty |
| Cognitive complexity (JVM) | detekt, PMD | Qlty |
| Coverage on new code | diff-cover | Qlty, Codecov |
| Duplication | jscpd | Qlty |
| Security | Semgrep, bandit, npm audit, SpotBugs | Semgrep Cloud |
| PR inline comments | reviewdog | Qlty PR summary |
| Quality dashboard | CI artifacts (HTML/markdown) | Qlty Cloud |

---

## Documentation

| Document | Description |
|----------|-------------|
| [docs/onboarding.md](docs/onboarding.md) | 15-minute engineer setup |
| [docs/architecture.md](docs/architecture.md) | Layer diagrams, PR flow, CI pipeline |
| [docs/rationale.md](docs/rationale.md) | Threshold research and quarterly review |
| [docs/exception-process.md](docs/exception-process.md) | Exemptions and suppressions |
| [docs/metrics.md](docs/metrics.md) | KPIs and dashboard guidance |
| [qlty/README.md](qlty/README.md) | Optional Qlty Cloud setup |
| [semgrep/README.md](semgrep/README.md) | Security scanning |
| [jscpd/README.md](jscpd/README.md) | Duplication detection |
| [reviewdog/README.md](reviewdog/README.md) | Inline PR comments |

---

## Rollout playbook

```mermaid
gantt
    dateFormat  YYYY-MM-DD
    title Suggested adoption timeline
    section Phase 1 Soft launch
    Rules skills hooks live             :done, p1, 2026-01-01, 7d
    CI report-only soft launch          :active, p2, after p1, 7d
    section Phase 2 Hard launch
    Pre-commit blocking                 :crit, p3, after p2, 7d
    CI gates blocking on new code       :crit, p4, after p3, 14d
    section Phase 3 Sustain
    Weekly metrics review               :p5, after p4, 90d
    Quarterly threshold revisit         :milestone, p6, 2026-05-06, 0d
```

1. **Soft launch (week 1):** Install rules, skills, and hooks; set `soft_launch: true` in `.quality.yml`; CI runs but warns only.
2. **Hard launch (week 3):** Set `soft_launch: false`; require `quality` on `main`; enforce diff-cover and complexity gates.
3. **Sustain:** Review [metrics](docs/metrics.md) weekly; revisit thresholds quarterly per [rationale](docs/rationale.md).

---

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Improvements to rules, thresholds, and stack bundles are welcome via pull request.

---

## License

[MIT License](LICENSE) — use, modify, and distribute freely with attribution.
