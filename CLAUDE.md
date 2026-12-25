@AGENTS.md

# Working on a change (every task, every agent)

Lifecycle: **start-work → work → pr-gate → merge_guard**. Rules in Arabic: `docs/DEV_WORKFLOW_RULES_AR.md` (هـ).

1. **Start**: use the `start-work` skill. New branch + worktree from `origin/dev`, never commit on `dev` / `main`.
2. **Work**: every behaviour change ships with its test in the same branch. dev / `tashil-dev` and fake accounts only.
3. **Check**: `bash scripts/local_ci.sh --changed --no-apk HEAD` whenever useful. The `pre-push` hook runs a fast check (analyze + changed tests); CI runs only the jobs the change needs.
4. **Finish**: use the `pr-gate` skill on the PR, then merge only through `bash scripts/ci/merge_guard.sh <pr> --merge` once CI is green.

Push, PR and merge **to `dev`** need no question (user decision 2026-12-10, TAS-812): a verified change the user asked for goes commit → push → PR → `merge_guard.sh` merge. Deploys to `tashil-dev` (rules, functions by name, indexes) from a clean worktree on `origin/dev` need no question either (user rule 2026-12-13). Still ask first for: `main` / release / production, any production deploy, PR comments, history rewrites, another session's work, or a new unexplained CI failure (stop and report). Never print secrets.
