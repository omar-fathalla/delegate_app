#!/usr/bin/env bash
# Merge gate for dev. GitHub branch protection needs GitHub Pro on a private
# repo, so this script is the gate instead: humans and agents merge through it.
#
#   bash scripts/ci/merge_guard.sh <pr>           # check only
#   bash scripts/ci/merge_guard.sh <pr> --merge   # check, then gh pr merge --merge
#
# A job counts as green when, on the PR head SHA, EITHER the GitHub check run
# (ci.yml job name) succeeded OR the local commit status local-ci/<job> is
# success (scripts/local_ci.sh --post-status). A check run that was skipped
# also counts, but only when the "Changes" job succeeded on that SHA: then the
# skip means "this PR does not touch that job's files" (scripts/ci/ci_changes.sh).
# Any other state blocks.
# A PR that touches RULES_FILES is also refused while its base changed one of
# them since the PR head (TAS-988): update the branch and wait for CI.
set -euo pipefail
GH_REPO="omar-fathalla/delegate_app"
PR="${1:?usage: merge_guard.sh <pr> [--merge]}"
MERGE=0; [[ "${2:-}" == "--merge" ]] && MERGE=1

# job id | GitHub check-run name (ci.yml)
REQUIRED="
analyze|Analyze
test|Test
ios-guards|iOS dev config (static)
android-guards|Android dev config (static)
p0-scripts|P0 scripts (emulators)
functions|Functions lint & test
rules|Firestore rules & delegate login e2e (emulators)
build-web|Build web (release)
"

read -r sha base state draft < <(gh pr view "$PR" -R "$GH_REPO" --json headRefOid,baseRefName,state,isDraft \
  -q '"\(.headRefOid) \(.baseRefName) \(.state) \(.isDraft)"')
[[ "$state" == OPEN ]] || { echo "PR #$PR is $state" >&2; exit 1; }
[[ "$draft" == false ]] || { echo "PR #$PR is a draft" >&2; exit 1; }
echo "PR #$PR -> $base @ ${sha:0:8}"

checks="$(gh api "repos/${GH_REPO}/commits/${sha}/check-runs?per_page=100" \
  -q '.check_runs[] | "\(.name)|\(.status)|\(.conclusion)"')"
statuses="$(gh api "repos/${GH_REPO}/commits/${sha}/status" -q '.statuses[] | "\(.context)|\(.state)"')"

changes_ok=0
grep -qF "Changes|completed|success" <<<"$checks" && changes_ok=1

blocked=0
while IFS='|' read -r job name; do
  [[ -n "$job" ]] || continue
  gh_line="$(grep -F "${name}|" <<<"$checks" | head -1 || true)"
  local_line="$(grep -F "local-ci/${job}|" <<<"$statuses" | head -1 || true)"
  if [[ "$gh_line" == *"|completed|success" ]]; then
    printf '  %-16s PASS (GitHub)\n' "$job"
  elif [[ "$local_line" == *"|success" ]]; then
    printf '  %-16s PASS (local-ci)\n' "$job"
  elif (( changes_ok )) && [[ "$gh_line" == *"|completed|skipped" ]]; then
    printf '  %-16s PASS (not needed for this change)\n' "$job"
  else
    printf '  %-16s BLOCK  github=%s local=%s\n' "$job" "${gh_line#*|}" "${local_line#*|}"
    blocked=1
  fi
done <<<"$REQUIRED"

if (( blocked )); then
  echo "merge_guard: NOT mergeable (fix or rerun the blocked jobs)" >&2
  exit 1
fi
echo "merge_guard: all required jobs green"

# TAS-988: a PR that changes the rules (or how they are built and budgeted)
# is refused while its base gained rules changes its head does not have: the
# token budget (test/rules/deploy-rules-budget.json) was checked without them
# (#1032 + #1033 broke dev that way). Only when both sides touched the rules,
# so other PRs need no update. The compare is head...base (everything the
# base gained since the head last merged it), not "since the CI run": a PR
# whose GitHub CI already saw the change may be refused too. That is on the
# safe side, and right for local-ci/<job> statuses, which test the head
# alone. Fails closed: a failed or truncated GitHub answer refuses.
RULES_FILES="firestore.rules firestore.deploy.rules scripts/build_firestore_rules.js test/rules/deploy-rules-budget.json"
touches_rules() {
  local f r
  while IFS= read -r f; do
    for r in $RULES_FILES; do [[ "$f" == "$r" ]] && return 0; done
  done
  return 1
}
if ! pr_files="$(gh api "repos/${GH_REPO}/pulls/${PR}/files?per_page=100" --paginate -q '.[].filename')"; then
  echo "merge_guard: NOT mergeable (could not list the files of PR #$PR)" >&2
  exit 1
fi
if touches_rules <<<"$pr_files"; then
  if ! base_new="$(gh api "repos/${GH_REPO}/compare/${sha}...${base}" \
      -q '"\(.files | length)", (.files[].filename)')"; then
    echo "merge_guard: NOT mergeable (could not compare PR #$PR with $base)" >&2
    exit 1
  fi
  n_files="$(head -1 <<<"$base_new")"
  if ! [[ "$n_files" =~ ^[0-9]+$ ]] || (( n_files >= 300 )); then
    echo "merge_guard: NOT mergeable ($base changed too many files since PR #$PR; update the branch and wait for CI)" >&2
    exit 1
  fi
  if tail -n +2 <<<"$base_new" | touches_rules; then
    echo "merge_guard: NOT mergeable (PR #$PR touches the rules and $base changed them since its head: update the branch and wait for CI)" >&2
    exit 1
  fi
  echo "  rules            $base has no newer rules changes"
fi

if (( MERGE )); then
  # The head checked above, not a commit pushed meanwhile.
  gh pr merge "$PR" -R "$GH_REPO" --merge --match-head-commit "$sha"
fi
