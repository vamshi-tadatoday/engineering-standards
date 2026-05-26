# Architecture

This document describes how Engineering Standards fits into your development workflow: what runs where, what blocks a merge, and what is observation-only.

---

## Design principles

1. **OSS-first blocking** — Merge gates use open-source CLIs (`diff-cover`, `Semgrep`, `jscpd`, `xenon`, `eslint-plugin-sonarjs`, etc.). No SonarQube server is required.
2. **New-code focus** — Coverage and duplication gates apply to changed lines so brownfield repos can adopt without a big-bang rewrite.
3. **Defense in depth** — Steer agents early (rules/skills), catch mistakes in the IDE (hooks), at commit (pre-commit), and finally in CI.
4. **Optional visibility** — Qlty Cloud and Semgrep Cloud add dashboards; removing them does not weaken enforcement.

---

## System context

```mermaid
flowchart TB
    dev[Developer]
    agent[AI agent<br/>Cursor / Copilot / Claude]
    app[Application repo<br/>your product code]
    standards[engineering-standards<br/>rules, hooks, CI configs]
    gh[GitHub<br/>PRs, Actions, branch protection]
    qlty[Qlty Cloud<br/>optional]
    semcloud[Semgrep Cloud<br/>optional]

    dev -->|commit, review| app
    agent -->|generates patches| app
    standards -->|bootstrap.sh| app
    app -->|push, open PR| gh
    gh -->|workflow_call| standards
    gh -.->|coverage| qlty
    gh -.->|SARIF publish| semcloud

    classDef people fill:#E0F2FE,stroke:#0284C7,color:#075985
    classDef core fill:#F1F5F9,stroke:#475569,color:#1E293B
    classDef toolkit fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    classDef platform fill:#E0E7FF,stroke:#4338CA,color:#3730A3
    classDef observe fill:#EDE9FE,stroke:#7C3AED,color:#5B21B6
    class dev,agent people
    class app core
    class standards toolkit
    class gh platform
    class qlty,semcloud observe
```

---

## Layer model

| Layer | Location in app repo | Blocks? | Primary tools |
|-------|----------------------|---------|---------------|
| Rules | `.cursor/rules/*.mdc` | No (steers) | Cursor |
| Skills | `.cursor/skills/*/SKILL.md` | No (workflows) | Cursor |
| Hooks | `.cursor/hooks.json`, `.cursor/hooks/*.sh` | Yes (commit/push) | Shell + linters |
| pre-commit | `.pre-commit-config.yaml` | Yes (commit) | pre-commit hooks |
| CI | `.github/workflows/quality.yml` | Yes (PR merge) | GitHub Actions |
| Dashboard | `.qlty/qlty.toml` | No | Qlty Cloud |

```mermaid
flowchart LR
    subgraph L1["Layer 1 — Steer"]
        rules[Rules]
        skills[Skills]
    end
    subgraph L2["Layer 2 — IDE"]
        hooks[Hooks]
    end
    subgraph L3["Layer 3 — Git"]
        pc[pre-commit]
    end
    subgraph L4["Layer 4 — CI"]
        gha[quality workflow]
    end
    subgraph L5["Layer 5 — Observe"]
        qlty[Qlty]
    end

    rules --> skills --> hooks --> pc --> gha
    gha -.-> qlty

    style L1 fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    style L2 fill:#CCFBF1,stroke:#0F766E,color:#134E4A
    style L3 fill:#FEF3C7,stroke:#D97706,color:#92400E
    style L4 fill:#FEE2E2,stroke:#DC2626,color:#991B1B
    style L5 fill:#EDE9FE,stroke:#7C3AED,color:#5B21B6
```

---

## Pull request lifecycle

```mermaid
sequenceDiagram
    box rgba(224, 242, 254, 1) Local
        participant Dev as Developer / Agent
        participant IDE as Cursor + hooks
        participant Git as Git + pre-commit
    end
    box rgba(224, 231, 255, 1) CI
        participant GH as GitHub Actions
        participant RD as reviewdog
    end
    box rgba(241, 245, 249, 1) GitHub
        participant PR as Pull request
    end

    Dev->>IDE: Edit files
    IDE->>IDE: lint-on-edit (afterFileEdit)
    Dev->>IDE: git commit
    IDE->>IDE: gate-git-commit pre-commit (fast)
    Dev->>Git: commit
    Git->>Git: pre-commit hooks
    alt hooks fail
        Git-->>Dev: reject commit
    end
    Dev->>IDE: git push
    IDE->>IDE: gate-git-commit check-pr.sh (full)
    alt push gate fails
        IDE-->>Dev: block push
    end
    Dev->>IDE: gh pr create
    IDE->>IDE: gate-gh-pr-create check-pr.sh
    Dev->>GH: push branch, open PR
    Dev->>Dev: babysit-pr skill loop
    GH->>GH: lint, typecheck, test, coverage XML
    GH->>GH: xenon / sonarjs / detekt / PMD
    GH->>GH: Semgrep, jscpd, diff-cover
    GH->>RD: post inline findings
    RD->>PR: review comments on diff
    alt diff-cover or ERROR Semgrep
        GH-->>PR: failing quality check
    else all gates pass
        GH-->>PR: green quality check
    end
    Note over GH,PR: Qlty upload runs with continue-on-error
```

---

## CI pipeline (reusable workflow)

The canonical workflow lives at [`.github/workflows/quality.yml`](../.github/workflows/quality.yml). Application repos call it via `workflow_call`:

```mermaid
flowchart TD
    start([checkout fetch-depth 0]) --> stack{stack input}

    stack -->|python| py[Python: ruff, mypy, bandit, xenon, pytest+cov]
    stack -->|typescript| ts[Node: eslint+sonarjs, typecheck, vitest/jest cov]
    stack -->|jvm| jvm[Gradle/Maven: test, jacoco, detekt, pmd]

    py --> cross
    ts --> cross
    jvm --> cross

    cross[jscpd duplication gate]
    cross --> sem[Semgrep + SARIF upload]
    sem --> codeql[CodeQL analyze optional]
    codeql --> diff[diff-cover vs base branch]
    diff --> artifact[Upload diff-coverage.html]
    artifact --> qlty[Qlty coverage upload optional]

    diff -->|fail-under not met| fail([Job fails — PR blocked])
    diff -->|pass| ok([Job succeeds])

    classDef neutral fill:#F1F5F9,stroke:#475569,color:#1E293B
    classDef stack fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    classDef gate fill:#FEE2E2,stroke:#DC2626,color:#991B1B
    classDef optional fill:#EDE9FE,stroke:#7C3AED,color:#5B21B6
    classDef pass fill:#DCFCE7,stroke:#16A34A,color:#166534
    classDef fail fill:#FEE2E2,stroke:#B91C1C,color:#7F1D1D
    class start,stack neutral
    class py,ts,jvm stack
    class cross,sem,diff gate
    class codeql,artifact,qlty optional
    class ok pass
    class fail fail
```

### Workflow inputs (customize per org)

| Input | Default | Purpose |
|-------|---------|---------|
| `stack` | required | `python`, `typescript`, `jvm` (comma-separated) |
| `coverage_threshold` | 80 | diff-cover line % on changed code |
| `branch_coverage_threshold` | 70 | diff-cover branch % |
| `duplication_threshold` | 3 | jscpd max % duplicate lines |
| `complexity_threshold` | 15 | cognitive complexity per function |
| `enable_qlty` | true | Upload coverage to Qlty (non-blocking) |

---

## Bootstrap installer

`scripts/bootstrap.sh` copies standards into an application repository in one pass:

```mermaid
flowchart LR
    B[bootstrap.sh] --> C1[Cursor rules, skills, hooks]
    B --> C2[Assemble .pre-commit-config.yaml]
    B --> C3[.github/workflows/quality.yml caller stub]
    B --> C4[.qlty, .semgrep.yml, .jscpd.json]
    B --> C5[.quality.yml thresholds]

    classDef script fill:#FFF7ED,stroke:#EA580C,color:#9A3412
    classDef cursor fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    classDef git fill:#FEF3C7,stroke:#D97706,color:#92400E
    classDef ci fill:#E0E7FF,stroke:#4338CA,color:#3730A3
    classDef config fill:#EDE9FE,stroke:#7C3AED,color:#5B21B6
    classDef policy fill:#CCFBF1,stroke:#0F766E,color:#134E4A
    class B script
    class C1 cursor
    class C2 git
    class C3 ci
    class C4 config
    class C5 policy
```

After bootstrap, engineers must:

1. Replace `CHANGEME-ORG` / `YOUR-ORG` in the generated workflow.
2. Run `pre-commit install --install-hooks`.
3. Restart Cursor.

---

## Configuration files in the app repo

| File | Purpose |
|------|---------|
| `.quality.yml` | Thresholds; `soft_launch` toggles hook strictness; `commit_gate`, `push_gate`, `pr_create_gate` control hook behavior |
| `.pre-commit-config.yaml` | Assembled from `pre-commit/common.yaml` + stack bundles |
| `.cursor/rules/` | Agent behavior |
| `.cursor/hooks.json` | When hooks run |
| `.github/workflows/quality.yml` | Invokes org’s reusable workflow |
| `.semgrep.yml` | Custom security/correctness rules |
| `.jscpd.json` | Duplication ignores and thresholds |
| `.qlty/qlty.toml` | Optional Qlty project config |

Coverage exclusions for generated code belong in `pyproject.toml`, `.coveragerc`, or ESLint ignore patterns—not in a SonarQube properties file. See [exception-process.md](exception-process.md).

---

## Failure routing

```mermaid
flowchart TD
    fail[Quality check failed] --> q{Which gate?}

    q -->|coverage| cov[write-validation-tests skill<br/>or add tests for changed lines]
    q -->|complexity| cc[refactor-for-complexity skill<br/>guard clauses → extract method]
    q -->|Semgrep ERROR| sec[Fix security issue or file exception]
    q -->|jscpd| dup[Extract shared helper / module]
    q -->|lint| lint[Fix ruff/eslint or narrow rule if false positive]
    q -->|secrets| sec2[Rotate secret, use env var, update baseline]

    cov --> retry[Re-run pre-pr-checklist]
    cc --> retry
    sec --> retry
    dup --> retry
    lint --> retry
    sec2 --> retry
    retry --> babysit[babysit-pr skill if PR open]

    classDef failNode fill:#FEE2E2,stroke:#DC2626,color:#991B1B
    classDef decision fill:#FEF3C7,stroke:#D97706,color:#92400E
    classDef fix fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    classDef security fill:#FFE4E6,stroke:#E11D48,color:#9F1239
    classDef success fill:#DCFCE7,stroke:#16A34A,color:#166534
    class fail failNode
    class q decision
    class cov,cc,dup,lint fix
    class sec,sec2 security
    class retry success
```

---

## Related reading

- [onboarding.md](onboarding.md) — setup steps
- [rationale.md](rationale.md) — why each threshold exists
- [exception-process.md](exception-process.md) — when and how to exempt code
- [metrics.md](metrics.md) — operational KPIs
