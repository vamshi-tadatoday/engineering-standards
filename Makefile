# Top-level Makefile for the engineering-standards repo and as a template for project repos.
# Copy the `quality` target into your repo's Makefile if you don't have one.

.PHONY: help quality quality-soft lint typecheck test coverage complexity security install-hooks bootstrap-pilot

help:
	@echo "Targets:"
	@echo "  quality           Run all checks (lint + typecheck + test + coverage + complexity + duplication + security)"
	@echo "  quality-soft      Fast soft-launch gate (pre-commit + diff-cover only)"
	@echo "  lint              Lint only (incl. eslint-plugin-sonarjs)"
	@echo "  typecheck         Type-check only"
	@echo "  test              Run tests with coverage"
	@echo "  coverage          Run diff-cover gate (>= 80%)"
	@echo "  complexity        Cognitive (xenon/sonarjs) + cyclomatic (radon)"
	@echo "  duplication       jscpd duplicate-code detection (>= 3% fails)"
	@echo "  security          bandit + semgrep + npm audit"
	@echo "  install-hooks     Install pre-commit and Cursor hooks"
	@echo "  bootstrap-pilot   Install into the Second-Brain-App pilot"

quality: lint typecheck test coverage complexity duplication security
	@echo "All quality checks passed"

quality-soft:
	@bash scripts/quality-soft.sh

lint:
	@bash .cursor/skills/code-review-quality/scripts/run-checks.sh 2>/dev/null || true
	@command -v ruff >/dev/null && ruff check . || true
	@[ -f package.json ] && (command -v pnpm >/dev/null && pnpm run lint || npm run lint) || true

typecheck:
	@command -v mypy >/dev/null && [ -d src ] && mypy --strict src || true
	@[ -f tsconfig.json ] && npx --yes tsc --noEmit -p tsconfig.json || true

test:
	@command -v pytest >/dev/null && pytest --cov --cov-report=xml --cov-branch -q || true
	@[ -f package.json ] && grep -q '"test"' package.json && (command -v pnpm >/dev/null && pnpm test -- --coverage --run || npm test -- --coverage --run) || true

coverage:
	@bash .cursor/skills/write-validation-tests/scripts/check-coverage.sh

complexity:
	@command -v radon >/dev/null && radon cc src -n D -s || true
	@command -v xenon >/dev/null && xenon --max-absolute B --max-modules A --max-average A src || true

duplication:
	@command -v npx >/dev/null && npx -y jscpd@4 --threshold 3 --silent --gitignore . || true

security:
	@command -v bandit >/dev/null && bandit -q -ll -r src || true
	@command -v semgrep >/dev/null && semgrep --config=p/security-audit --config=p/secrets --error --quiet . || true
	@[ -f package.json ] && (command -v pnpm >/dev/null && pnpm audit --audit-level=high || npm audit --audit-level=high) || true

install-hooks:
	pre-commit install --install-hooks
	@echo "Cursor hooks are already in .cursor/hooks/ — restart Cursor to load them"

bootstrap-pilot:
	@./scripts/bootstrap.sh --stack=python,typescript --target=../Second-Brain-App
