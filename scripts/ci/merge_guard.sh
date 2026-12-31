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
# A PR is also refused while its base gained, since the PR head, changes that
# need one of the same CI jobs (TAS-965, was rules files only in TAS-988):
# merge the base into the branch and wait for CI. Counted from the base the
# PR's GitHub CI tested when every needed job is green from that run
# (TAS-1064), else from the PR head.
# A Dart PR also waits its turn behind an older PR that holds the merge queue
# (label "merge-queue: waiting", TAS-1079): a PR that touches shared Dart code
# (pubspec, lib/core, ...) overlaps every Dart change, so without a turn it
# never lands while dev is busy. With --merge such a PR joins the queue by
# itself when it is refused or has to wait.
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

# TAS-1142: the iPhone journeys run after the merge, on this Mac only, so a red
# mac-gate went unseen for ten days. A notice, never a block: it is about dev.
mac_red="${TASHIL_CI_STATE:-/Users/Shared/tashil-ci/state}/mac-gate-red"
if [[ "$base" == dev && -f "$mac_red" ]]; then
  read -r red_n red_first red_since red_last <"$mac_red" || true
  echo "  NOTICE           mac-gate (iPhone journeys) is failing on dev: ${red_n:-?} in a row since ${red_since:-?} (first ${red_first:0:8}, last ${red_last:0:8}; /tmp/local-ci.noindex/${red_last:-}/SUMMARY.md)" >&2
fi

checks="$(gh api "repos/${GH_REPO}/commits/${sha}/check-runs?per_page=100" \
  -q '.check_runs[] | "\(.name)|\(.status)|\(.conclusion)"')"
statuses="$(gh api "repos/${GH_REPO}/commits/${sha}/status" -q '.statuses[] | "\(.context)|\(.state)"')"

changes_ok=0
grep -qF "Changes|completed|success" <<<"$checks" && changes_ok=1

blocked=0
gh_pass=" "   # jobs green from a GitHub check run (TAS-1064)
while IFS='|' read -r job name; do
  [[ -n "$job" ]] || continue
  gh_line="$(grep -F "${name}|" <<<"$checks" | head -1 || true)"
  local_line="$(grep -F "local-ci/${job}|" <<<"$statuses" | head -1 || true)"
  if [[ "$gh_line" == *"|completed|success" ]]; then
    gh_pass="$gh_pass$job "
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

# TAS-965 (generalizes TAS-988): the CI result above was made on the PR head,
# so on the base as the head last merged it. Refuse while the base gained
# changes, since that head, that need one of the same CI jobs as the PR
# itself: then the two were never tested together (#1002 + #1014 both passed
# on an older dev and together broke the dev compile; #1032 + #1033 broke the
# rules token budget the same way). Jobs come from ci_jobs_for_paths
# (scripts/ci/jobs.sh), the mapping CI itself uses, so pubspec.yaml, .arb,
# analysis_options.yaml, rules and functions all count. The always-on guards
# (ios-guards, android-guards) are left out of the match, so a docs-only
# change on either side never asks for an update, and neither does, say, a
# functions-only PR behind a Dart-only dev change. The compare is head...base
# (everything the base gained since the head last merged it). Fails closed: a
# failed or truncated GitHub answer refuses.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=jobs.sh
source "$HERE/jobs.sh"
ALWAYS_ON_JOBS=" ios-guards android-guards "
matched_jobs() { # <jobs a> <jobs b>: jobs in both, guards left out
  local j out=""
  for j in $1; do
    case "$ALWAYS_ON_JOBS" in *" $j "*) continue ;; esac
    case " $2 " in *" $j "*) out="$out $j" ;; esac
  done
  echo "${out# }"
}
# TAS-1064: for the Dart jobs, sharing a job is not enough: with CI taking
# over an hour and dev taking a Dart merge every 20 minutes, every Dart PR was
# refused again and again. A Dart change only counts against the PR when it
# can break it: the same feature (lib/features/<x>, test/features/<x>; the
# web screens lib/web + test/web count as one), or
# code every feature builds on ("shared": the rest of lib/ and test/,
# pubspec, analysis_options, assets), which overlaps with any Dart change;
# lib/l10n overlaps with l10n and shared. The TAS-964 break (#1002 + #1014)
# was two PRs in one feature. Other jobs (functions, rules, ...) still count
# when shared.
DART_JOBS=" analyze test build-web "
dart_areas() { # paths on stdin -> one area per line, unique
  local p
  while IFS= read -r p; do
    case "$p" in
      test/rules/* | test/e2e/* | test/scripts/*) ;;
      lib/features/*/* | test/features/*/*) echo "feature:$(cut -d/ -f3 <<<"$p")" ;;
      lib/web/* | test/web/*) echo web ;;      # HR / admin web screens
      lib/l10n/* | l10n.yaml) echo l10n ;;
      lib/* | test/* | pubspec.yaml | pubspec.lock | analysis_options.yaml | assets/*) echo shared ;;
    esac
  done | sort -u
}
areas_overlap() { # <areas a> <areas b> (newline lists)
  [[ -n "$1" && -n "$2" ]] || return 1
  grep -qx shared <<<"$1" && return 0
  grep -qx shared <<<"$2" && return 0
  [[ -n "$(comm -12 <(printf '%s\n' "$1") <(printf '%s\n' "$2"))" ]]
}
without_dart() { local j out=""; for j in $1; do case "$DART_JOBS" in *" $j "*) ;; *) out="$out $j" ;; esac; done; echo "${out# }"; }
only_dart() { local j out=""; for j in $1; do case "$DART_JOBS" in *" $j "*) out="$out $j" ;; esac; done; echo "${out# }"; }

if ! pr_files="$(gh api "repos/${GH_REPO}/pulls/${PR}/files?per_page=100" --paginate -q '.[].filename')"; then
  echo "merge_guard: NOT mergeable (could not list the files of PR #$PR)" >&2
  exit 1
fi
pr_jobs="$(printf '%s\n' "$pr_files" | ci_jobs_for_paths)"
need_jobs="$(matched_jobs "$pr_jobs" "$CI_JOBS_GITHUB")"

# TAS-1079: merge queue. A PR that touches shared Dart code ("shared" in
# dart_areas) is refused after any Dart merge on the base, and with CI taking
# 20-60 min and a Dart merge every ~20 min it never lands (PR #1149 was
# refused five times). A green shared PR takes a turn by holding the label
# QUEUE_LABEL; while it holds it, other PRs with Dart files wait, so the base
# stays still for one CI cycle. The turn is fairness, not safety: the
# up-to-date check below is unchanged, so an error here never blocks (warns
# and skips) and a turn ends by itself after QUEUE_TTL_MIN minutes, counted
# from the label's "labeled" event (updatedAt moves with every comment).
# A holder counts only while it is open, not a draft, on this base, touches
# shared Dart code, has no failed check run on its head, and is inside the
# TTL. Between holders the older turn goes first (then the lower PR number),
# so two holders never block each other. PRs with no Dart files (docs,
# functions, rules) never wait.
QUEUE_LABEL="merge-queue: waiting"
QUEUE_TTL_MIN="${MERGE_QUEUE_TTL_MIN:-120}"
q_now="${MERGE_QUEUE_NOW:-$(date +%s)}"
pr_areas="$(printf '%s\n' "$pr_files" | dart_areas)"
q_labeled=0      # this PR has the label (even an expired turn)
q_own_t=""       # this PR's turn (epoch) when it is a valid holder
q_holders=""     # "<epoch> <pr>" of the other valid holders
q_label_time() { # <pr> -> epoch of the last time the label was added
  gh api "repos/${GH_REPO}/issues/$1/events?per_page=100" --paginate \
    -q ".[] | select(.event == \"labeled\" and .label.name == \"${QUEUE_LABEL}\") | .created_at | fromdateiso8601" \
    2>/dev/null | tail -1
}
queue_scan() {
  local list n draft hsha t files concl
  if ! list="$(gh pr list -R "$GH_REPO" --base "$base" --state open --label "$QUEUE_LABEL" --limit 50 \
      --json number,isDraft,headRefOid -q '.[] | "\(.number) \(.isDraft) \(.headRefOid)"' 2>/dev/null)"; then
    echo "  merge queue      could not list the queue; not enforced this time" >&2
    return 0
  fi
  while read -r n draft hsha; do
    [[ "$n" =~ ^[0-9]+$ ]] || continue
    [[ "$n" == "$PR" ]] && q_labeled=1
    [[ "$draft" == false ]] || continue
    t="$(q_label_time "$n")" || continue
    t="${t%%.*}"; [[ "$t" =~ ^[0-9]+$ ]] || continue
    (( q_now - t < QUEUE_TTL_MIN * 60 )) || continue
    if [[ "$n" == "$PR" ]]; then
      grep -qx shared <<<"$pr_areas" && q_own_t="$t"
      continue
    fi
    files="$(gh api "repos/${GH_REPO}/pulls/${n}/files?per_page=100" --paginate -q '.[].filename' 2>/dev/null)" || continue
    grep -qx shared <<<"$(printf '%s\n' "$files" | dart_areas)" || continue
    concl="$(gh api "repos/${GH_REPO}/commits/${hsha}/check-runs?per_page=100" -q '.check_runs[].conclusion' 2>/dev/null)" || continue
    grep -Eqx 'failure|cancelled|timed_out' <<<"$concl" && continue
    q_holders="${q_holders}${t} ${n}"$'\n'
  done <<<"$list"
}
queue_ahead() { # holders whose turn comes before this PR: "<pr> (<age> min)" list
  local t n out=""
  while read -r t n; do
    [[ -n "$n" ]] || continue
    if [[ -z "$q_own_t" ]] || (( t < q_own_t )) || { (( t == q_own_t )) && (( n < PR )); }; then
      out="$out #$n ($(( (q_now - t) / 60 )) min)"
    fi
  done <<<"$q_holders"
  echo "${out# }"
}
queue_join() { # with --merge, a shared PR takes (or renews) its turn
  (( MERGE )) && grep -qx shared <<<"$pr_areas" && [[ -z "$q_own_t" ]] || return 0
  gh label create "$QUEUE_LABEL" -R "$GH_REPO" --color FBCA04 --force \
    --description "merge_guard.sh: shared Dart PR waiting for its turn (TAS-1079)" >/dev/null 2>&1 || true
  # An expired turn: take the label off first, so the new "labeled" event
  # starts a new turn at the back of the queue.
  (( q_labeled )) && { gh pr edit "$PR" -R "$GH_REPO" --remove-label "$QUEUE_LABEL" >/dev/null 2>&1 || true; }
  if gh pr edit "$PR" -R "$GH_REPO" --add-label "$QUEUE_LABEL" >/dev/null 2>&1; then
    echo "  merge queue      PR #$PR took a turn (label \"$QUEUE_LABEL\"); other Dart PRs wait for it up to ${QUEUE_TTL_MIN} min" >&2
  else
    echo "  merge queue      could not add the label \"$QUEUE_LABEL\" to PR #$PR" >&2
  fi
}
[[ -n "$pr_areas" ]] && queue_scan

# TAS-1064: where to compare from. GitHub's pull_request CI checks out the
# merge commit (github.sha), so it tested the head together with the base as
# it was when the run started; the ci.yml job "tested-base" writes that base
# (parents[0] of github.sha) and the run id into a commit status on the head.
# Compare from it only when every required job this PR needs is green from a
# GitHub check run of that same run (a re-run keeps the run id and the merge
# commit). Otherwise compare from the head as before: a local-ci/<job>
# status tested the head alone, and a missing, malformed or older status
# proves nothing.
from_sha="$sha"; from_what="its head"
tested_base_from() {
  local tb tb_sha tb_run urls j name url
  tb="$(gh api "repos/${GH_REPO}/commits/${sha}/status" \
    -q '.statuses[] | select(.context == "tested-base") | .description' 2>/dev/null | head -1)" || return 1
  [[ "$tb" =~ ^([0-9a-f]{40})\ run\ ([0-9]+)$ ]] || return 1
  tb_sha="${BASH_REMATCH[1]}"; tb_run="${BASH_REMATCH[2]}"
  urls="$(gh api "repos/${GH_REPO}/commits/${sha}/check-runs?per_page=100" \
    -q '.check_runs[] | "\(.name)|\(.details_url)"' 2>/dev/null)" || return 1
  for j in $need_jobs; do
    name="$(grep "^${j}|" <<<"$REQUIRED" | head -1 | cut -d'|' -f2-)"
    [[ -n "$name" ]] || continue            # not a required job: not gated
    case "$gh_pass" in *" $j "*) ;; *) return 1 ;; esac
    url="$(grep -F "${name}|" <<<"$urls" | head -1 | cut -d'|' -f2-)"
    [[ "$url" == *"/actions/runs/${tb_run}/"* ]] || return 1
  done
  echo "$tb_sha"
}
if [[ -n "$need_jobs" ]] && tb_sha="$(tested_base_from)"; then
  from_sha="$tb_sha"; from_what="the base its CI tested (${tb_sha:0:8})"
fi

if [[ -n "$need_jobs" ]]; then
  if ! base_new="$(gh api "repos/${GH_REPO}/compare/${from_sha}...${base}" \
      -q '"\(.files | length)", (.files[].filename)')"; then
    echo "merge_guard: NOT mergeable (could not compare PR #$PR with $base)" >&2
    exit 1
  fi
  n_files="$(head -1 <<<"$base_new")"
  if ! [[ "$n_files" =~ ^[0-9]+$ ]] || (( n_files >= 300 )); then
    echo "merge_guard: NOT mergeable ($base changed too many files since PR #$PR; update the branch and wait for CI)" >&2
    exit 1
  fi
  base_jobs="$(tail -n +2 <<<"$base_new" | ci_jobs_for_paths)"
  stale="$(matched_jobs "$(without_dart "$pr_jobs")" "$base_jobs")"
  dart_stale="$(matched_jobs "$(only_dart "$pr_jobs")" "$base_jobs")"
  dart_refused=0
  if [[ -n "$dart_stale" ]] && areas_overlap "$pr_areas" "$(tail -n +2 <<<"$base_new" | dart_areas)"; then
    stale="${dart_stale}${stale:+ $stale}"; dart_refused=1
  fi
  if [[ -n "$stale" ]]; then
    (( dart_refused )) && queue_join
    echo "merge_guard: NOT mergeable ($base changed files since $from_what of PR #$PR that need the same CI jobs: $stale). Merge $base into the branch, push, and wait for CI." >&2
    exit 1
  fi
  echo "  up to date       $base has no changes since $from_what for: $need_jobs"
fi

if [[ -n "$pr_areas" ]]; then
  ahead="$(queue_ahead)"
  if [[ -n "$ahead" ]]; then
    queue_join
    echo "merge_guard: NOT mergeable (PR $ahead holds the Dart merge queue, label \"$QUEUE_LABEL\"; wait until it merges, closes, fails CI, or its turn passes ${QUEUE_TTL_MIN} min, then run merge_guard again)" >&2
    exit 1
  fi
  [[ -n "$q_own_t" ]] && echo "  merge queue      PR #$PR holds the turn"
fi

if (( MERGE )); then
  # The head checked above, not a commit pushed meanwhile.
  gh pr merge "$PR" -R "$GH_REPO" --merge --match-head-commit "$sha"
fi
