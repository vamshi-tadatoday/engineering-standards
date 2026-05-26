---
name: babysit-pr
description: Keep a PR merge-ready by watching CI, triaging review comments, and fixing in-scope failures in a loop. Use after gh pr create, when the user says "babysit this PR", "get CI green", or when pre-pr-checklist opens a PR.
---

# Babysit PR

Your job is to get this PR to a **merge-ready state**: green CI, no unresolved change requests, no merge conflicts.

## When to invoke

- Immediately after `gh pr create` succeeds (the PR create hook will remind you).
- When the user says "babysit this PR", "get CI green", or "fix the PR checks".
- As Step 9 of the `pre-pr-checklist` skill after opening a PR.

## Hard rules

1. **Never weaken CI or workflows** just to make failures pass.
2. **Never make unrelated code changes** to fix CI. If a failure is out of this PR's scope, report back instead.
3. **Merge conflicts**: resolve intelligently, preserving intent on both sides. If intents conflict, abort and ask for clarification.
4. **Review comments**: read only unresolved threads. Validate Bugbot findings; fix valid issues, explain when you disagree.
5. For merge-blocking failures that seem unrelated to this PR, merge latest base branch first — another PR may have fixed them.

## Workflow loop

```
- [ ] 1. Confirm PR context
- [ ] 2. Watch CI until complete
- [ ] 3. Triage unresolved review comments
- [ ] 4. Fix in-scope failures
- [ ] 5. Push and re-watch CI
- [ ] 6. Repeat until merge-ready or blocked
```

### Step 1: Confirm PR context

```bash
gh pr view --json number,url,title,state,mergeable,baseRefName,headRefName
git fetch origin
git status
```

Record: PR number, URL, base branch, mergeable state.

### Step 2: Watch CI

```bash
bash .cursor/skills/babysit-pr/scripts/watch-pr-ci.sh
```

Or with explicit PR number and timeout (seconds):

```bash
bash .cursor/skills/babysit-pr/scripts/watch-pr-ci.sh <PR_NUMBER> 900 30
```

If CI is green and mergeable, skip to Step 3. If CI fails, go to Step 4.

### Step 3: Triage review comments

Fetch unresolved review threads (read only comment bodies and file locations needed to act):

```bash
gh api graphql -f query='
  query($owner: String!, $repo: String!, $number: Int!) {
    repository(owner: $owner, name: $repo) {
      pullRequest(number: $number) {
        reviewThreads(first: 50) {
          nodes { isResolved comments(first: 5) { nodes { body path line author { login } } } }
        }
      }
    }
  }' -f owner=OWNER -f repo=REPO -F number=PR_NUMBER
```

Resolve valid change requests. Skip or explain invalid ones.

### Step 4: Fix in-scope failures

Map CI failures to the right skill:

| Failure type | Skill / action |
|--------------|----------------|
| Lint / typecheck | `code-review-quality` — run checks, fix violations |
| Test failures | Fix the failing test or implementation |
| Coverage / diff-cover | `write-validation-tests` |
| Complexity (xenon, radon, sonarjs) | `refactor-for-complexity` |
| Security (Semgrep, bandit) | Fix the flagged issue; do not disable rules |
| Merge conflicts | Rebase/merge base, resolve conflicts |

Before pushing fixes, verify locally:

```bash
bash .cursor/skills/pre-pr-checklist/scripts/check-pr.sh
```

### Step 5: Push and re-watch

```bash
git push
bash .cursor/skills/babysit-pr/scripts/watch-pr-ci.sh
```

### Step 6: Done or blocked

**Merge-ready** when all of:
- CI checks green
- `mergeable` is not `CONFLICTING`
- No unresolved change-request comments

Produce a final report:

```markdown
| Check | Status |
|-------|--------|
| CI | GREEN / FAILING (list checks) |
| Mergeable | YES / CONFLICTING |
| Comments | N unresolved |

Status: MERGE-READY / BLOCKED (reason)
```

If blocked after 3 fix-push cycles on the same failure, stop and report what is blocking merge.

## Related skills

- `pre-pr-checklist` — run before opening the PR
- `write-validation-tests` — coverage gaps
- `refactor-for-complexity` — complexity violations
- `code-review-quality` — lint and type issues
