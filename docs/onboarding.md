# Onboarding

**Time required:** about 15 minutes  
**Outcome:** local gates and CI wired; Cursor rules and hooks active.

---

## Prerequisites

| Tool | Version | Needed for |
|------|---------|------------|
| [Cursor](https://cursor.com) | Latest | Rules, skills, hooks |
| Python | 3.11+ | pre-commit, diff-cover, Semgrep, xenon, radon |
| Node.js | 20+ | TypeScript projects: eslint-plugin-sonarjs, jscpd |
| JDK | 21+ | JVM projects: detekt, PMD, JaCoCo |

You do **not** need a SonarQube server. Blocking checks use OSS tools described in [architecture.md](architecture.md).

---

## Setup flow

```mermaid
flowchart TD
    A[Clone engineering-standards] --> B[pip install CLI tools]
    B --> C[Run bootstrap.sh in app repo]
    C --> D[pre-commit install]
    D --> E[Edit workflow YOUR-ORG]
    E --> F[Restart Cursor]
    F --> G[Run pre-pr-checklist]
    G --> H{All green?}
    H -->|yes| I[Open test PR]
    H -->|no| J[Fix per failure table below]
    J --> G

    classDef setup fill:#DBEAFE,stroke:#1D4ED8,color:#1E3A8A
    classDef tools fill:#CCFBF1,stroke:#0F766E,color:#134E4A
    classDef verify fill:#FEF3C7,stroke:#D97706,color:#92400E
    classDef decision fill:#FFF7ED,stroke:#EA580C,color:#9A3412
    classDef pass fill:#DCFCE7,stroke:#16A34A,color:#166534
    classDef retry fill:#FEE2E2,stroke:#DC2626,color:#991B1B
    class A,B,C,D,E,F,G setup
    class H decision
    class I pass
    class J retry
```

---

## Step 1: Install the toolkit

Clone this repository once per machine (path is arbitrary):

```bash
git clone https://github.com/YOUR-ORG/engineering-standards.git ~/engineering-standards
```

Install Python CLI tools used by hooks and CI:

```bash
pip install pre-commit diff-cover semgrep xenon radon
```

For TypeScript repositories, add dev dependencies in the **application** repo (not in engineering-standards):

```bash
npm install --save-dev eslint eslint-plugin-sonarjs jscpd
# or: pnpm add -D eslint eslint-plugin-sonarjs jscpd
```

---

## Step 2: Bootstrap your application repository

```bash
cd /path/to/your-app
~/engineering-standards/scripts/bootstrap.sh --stack=python,typescript
# Other examples: --stack=python  |  --stack=jvm  |  --stack=python,typescript,jvm
pre-commit install --install-hooks
```

Bootstrap copies:

| Artifact | Purpose |
|----------|---------|
| `.cursor/rules/` | Always-on agent guidance |
| `.cursor/skills/` | Named workflows (review, tests, refactor, pre-pr, babysit-pr) |
| `.cursor/hooks.json` + `.cursor/hooks/` | IDE-level gates |
| `.pre-commit-config.yaml` | Commit-time checks |
| `.github/workflows/quality.yml` | Calls your org’s reusable CI workflow |
| `.qlty/qlty.toml` | Optional Qlty dashboard |
| `.semgrep.yml`, `.jscpd.json` | Security and duplication config |
| `.quality.yml` | Project thresholds (`soft_launch`, `commit_gate`, `push_gate`, `pr_create_gate`, coverage %, complexity) |

**Important:** Open `.github/workflows/quality.yml` and replace `CHANGEME-ORG` with your GitHub org or username.

---

## Step 3: Verify Cursor integration

1. Restart Cursor completely (rules and hooks load at startup).
2. Open a source file in the bootstrapped repo.
3. Command palette → **Cursor: Rules** — confirm `quality-baseline`, `tests-required`, and stack-specific rules appear.
4. Settings → **Hooks** — confirm `lint-on-edit`, `gate-git-commit`, `gate-gh-pr-create`, `quality-loop`, and `policy-reminder` are loaded without errors.

---

## Step 4: Test the local gate

Intentionally break a file and attempt a commit:

```bash
echo "def bad(): pass" >> src/broken.py
git add src/broken.py
git commit -m "test: verify pre-commit gate"
```

**Expected:** pre-commit fails (lint, coverage, or secrets). Do not use `git commit --no-verify` in normal workflow.

Then verify the push gate runs the full PR check suite:

```bash
git push
```

**Expected:** `check-pr.sh` runs via the `gate-git-commit` hook (lint, tests, diff-cover, complexity, security). Fix failures before pushing.

---

## Step 5: Test the CI gate

Push a branch and open a pull request. The `quality` workflow should:

| Step | Blocks merge? |
|------|----------------|
| Lint (ruff / ESLint + sonarjs) via reviewdog | Yes |
| Typecheck (mypy / `tsc`) | Yes |
| Tests + coverage artifact | Yes |
| diff-cover ≥ 80% on changed lines | Yes |
| Semgrep (ERROR severity) | Yes |
| jscpd ≤ 3% duplication | Yes |
| xenon / detekt / PMD complexity | Yes |
| reviewdog inline comments | No (informational layout) |
| Qlty coverage upload | No |

Configure branch protection: **Require status check `quality`** on `main`.

Optional GitHub secrets:

- `QLTY_COVERAGE_TOKEN` — if not using OIDC for Qlty
- `SEMGREP_APP_TOKEN` — Semgrep Cloud publishing only

---

## Daily workflow

When you or an agent finishes a task:

```mermaid
flowchart LR
    done[Task complete] --> skill[pre-pr-checklist skill]
    skill --> fix[Fix failures]
    fix --> commit[git commit]
    commit --> push[git push]
    push --> pr[gh pr create]
    pr --> babysit[babysit-pr skill]
    babysit --> ci[CI quality gate]

    classDef local fill:#CCFBF1,stroke:#0F766E,color:#134E4A
    classDef git fill:#FEF3C7,stroke:#D97706,color:#92400E
    classDef remote fill:#FEE2E2,stroke:#DC2626,color:#991B1B
    class done,skill,fix,babysit local
    class commit,push,pr git
    class ci remote
```

1. Run the pre-PR checklist:
   ```bash
   bash .cursor/skills/pre-pr-checklist/scripts/check-pr.sh
   ```
   Or ask the agent to invoke the `pre-pr-checklist` skill.

2. Fix anything that fails locally.

3. Commit — pre-commit runs automatically (fast gate via Cursor hook).

4. Push — the Cursor hook re-runs the full `check-pr.sh` suite before allowing push.

5. Open a PR with `gh pr create` — gated by the same full suite; then invoke `babysit-pr` to watch CI and fix failures until merge-ready.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|--------------|-----|
| Pre-commit slow | Full-repo scan | `pre-commit run --files path/to/changed.py` |
| Coverage below 80% on diff | Missing tests on new lines | Use `write-validation-tests` skill |
| Complexity > 15 | Nested branches / long function | Use `refactor-for-complexity` skill |
| Rules not listed | Cursor not restarted | Restart; verify `.mdc` frontmatter |
| Hooks not firing | Wrong path or load error | Check Settings → Hooks; ensure `.cursor/hooks.json` exists |
| Push blocked unexpectedly | Full check-pr suite runs on push | Fix failing checks or set `push_gate: pre-commit` in `.quality.yml` during transition |
| CI workflow not found | Wrong org in `uses:` | Fix `YOUR-ORG/engineering-standards/...` reference |
| Need temporary bypass | Emergency only | [exception-process.md](exception-process.md) |

---

## Getting help

Replace these with your team’s channels when you fork:

- Team chat: `#eng-quality` (or your equivalent)
- Docs: link to your internal wiki from the fork’s README
- Office hours: optional weekly quality clinic

For toolkit bugs and improvements, open an issue or PR on the **engineering-standards** repository.

---

## Next steps

- Read [architecture.md](architecture.md) for diagrams and CI details.
- Read [rationale.md](rationale.md) before debating thresholds in review.
- Bookmark [exception-process.md](exception-process.md) before adding `noqa` or coverage exclusions.
