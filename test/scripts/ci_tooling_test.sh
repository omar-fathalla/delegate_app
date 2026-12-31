#!/usr/bin/env bash
# Self-test for scripts/ci (jobs, leases, path selection) + drift guard for ci.yml.
# Runs in ios-guards. bash 3.2 compatible.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
# shellcheck source=../../scripts/ci/jobs.sh
source scripts/ci/jobs.sh

fail() { echo "FAIL ci_tooling_test: $*" >&2; exit 1; }

# 1. Every GitHub job has a body and a timeout in jobs.sh.
# TAS-194: ci.yml keeps its inline commands for now. It runs on GitHub-hosted
# ubuntu runners while the repo is public (TAS-178), and run_job.sh is
# Mac-only (slot leases, TMPDIR under /Users/Shared). Keep the job bodies in
# jobs.sh in step with ci.yml by hand until ci.yml moves to run_job.sh.
for j in $CI_JOBS_GITHUB; do
  [[ "$(ci_job_timeout "$j")" -gt 0 ]] || fail "no timeout for job '$j'"
  declare -F "job_$j" >/dev/null || fail "no function job_$j"
done
grep -q -- '--exclude-tags golden' .github/workflows/ci.yml \
  && ! declare -f job_test | grep -q -- '--exclude-tags golden' \
  && fail "ci.yml skips golden tests but job_test in jobs.sh does not"

# 2. Every rules suite in package.json is picked up.
n_pkg="$(node -e 'const s=require("./package.json").scripts;console.log(Object.keys(s).filter(k=>/^test:rules(:|$)/.test(k)).length)')"
n_ci="$(ci_rules_scripts | grep -c .)"
[[ "$n_pkg" == "$n_ci" && "$n_ci" -gt 0 ]] || fail "rules scripts: package.json=$n_pkg ci=$n_ci"

# 2b. TAS-1044: the rules shards in ci.yml are disjoint and cover every suite.
n_shards="$(sed -n 's/^ *RULES_SHARDS: *\([0-9][0-9]*\).*/\1/p' .github/workflows/ci.yml | head -1)"
[[ -n "$n_shards" && "$n_shards" -gt 1 ]] || fail "ci.yml has no RULES_SHARDS"
grep -q "shard: \[$(seq 1 "$n_shards" | paste -sd, - | sed 's/,/, /g')\]" .github/workflows/ci.yml \
  || fail "ci.yml matrix shard list does not match RULES_SHARDS=$n_shards"
all="$(ci_rules_all_scripts | sort)"
joined="$(for i in $(seq 1 "$n_shards"); do ci_rules_shard_scripts "$i" "$n_shards"; done | sort)"
[[ "$all" == "$joined" ]] || fail "rules shards do not cover every suite exactly once"
[[ -z "$(printf '%s\n' "$joined" | uniq -d)" ]] || fail "a rules suite is in two shards"
for i in $(seq 1 "$n_shards"); do
  [[ -n "$(ci_rules_shard_scripts "$i" "$n_shards")" ]] || fail "rules shard $i is empty"
done

# 3. Change-based selection.
got="$(printf 'firestore.rules\n' | ci_jobs_for_paths)"
[[ "$got" == "ios-guards android-guards rules" ]] || fail "rules-only change -> '$got'"
got="$(printf 'lib/main.dart\n' | ci_jobs_for_paths)"
[[ "$got" == "analyze test build-web ios-guards android-guards" ]] || fail "lib change -> '$got'"
got="$(printf '.github/workflows/ci.yml\n' | ci_jobs_for_paths)"
[[ "$got" == "$CI_JOBS_GITHUB" ]] || fail "workflow change -> '$got'"
got="$(printf 'test/rules/x.test.js\n' | ci_jobs_for_paths)"
[[ "$got" == "ios-guards android-guards rules" ]] || fail "rules test change ran Flutter jobs -> '$got'"
got="$(printf 'docs/x.md\n' | ci_jobs_for_paths)"
[[ "$got" == "ios-guards android-guards" ]] || fail "docs change -> '$got'"
# ci_changes.sh --all is every GitHub job.
[[ "$(bash scripts/ci/ci_changes.sh --all)" == " $CI_JOBS_GITHUB " ]] || fail "ci_changes --all is not every GitHub job"

# 4. Leases: distinct slots, full pool fails fast, dead owner is reaped.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export CI_LEASE_ROOT="$tmp/leases"
# shellcheck source=../../scripts/ci/lease.sh
source scripts/ci/lease.sh
a="$(CI_LEASE_PID=$$ ci_lease_acquire slot 2 0 t1)"
b="$(CI_LEASE_PID=$$ ci_lease_acquire slot 2 0 t2)"
[[ "$a" != "$b" ]] || fail "two leases got the same slot $a"
if CI_LEASE_PID=$$ ci_lease_acquire slot 2 0 t3 2>/dev/null; then fail "third lease on a pool of 2 succeeded"; fi
# Fake a dead owner on slot $b.
printf '%s %s %s %s\n' 999999 test "$(date +%s)" dead >"$CI_LEASE_ROOT/slot/$b/owner"
c="$(CI_LEASE_PID=$$ ci_lease_acquire slot 2 0 t4)"
[[ "$c" == "$b" ]] || fail "stale lease not reaped (got '$c', want '$b')"
# Release only by owner.
CI_LEASE_PID=1 ci_lease_release slot "$a"
[[ -d "$CI_LEASE_ROOT/slot/$a" ]] || fail "lease released by a non-owner"
CI_LEASE_PID=$$ ci_lease_release slot "$a"
[[ ! -d "$CI_LEASE_ROOT/slot/$a" ]] || fail "owner could not release lease"

# TAS-200: CDN warm-up script used after web deploys.
bash test/scripts/warm_web_cdn.test.sh

# TAS-342: local CI takes the Flutter version from the tested commit's .fvmrc.
# shellcheck source=../../scripts/ci/flutter_sdk.sh
source scripts/ci/flutter_sdk.sh
fv_repo="$(mktemp -d)"
(
  cd "$fv_repo"
  git init -q . && git config user.email t@t && git config user.name t
  printf '{\n  "flutter": "3.44.5"\n}\n' > .fvmrc && git add .fvmrc && git commit -qm a
  printf '{\n  "flutter": "3.50.1"\n}\n' > .fvmrc && git commit -qam b
  echo x > other && git add other && git rm -q .fvmrc && git commit -qm c
) >/dev/null
fv_a="$(git -C "$fv_repo" rev-parse HEAD~2)"; fv_b="$(git -C "$fv_repo" rev-parse HEAD~1)"; fv_c="$(git -C "$fv_repo" rev-parse HEAD)"
fv_got() { (cd "$fv_repo" && env -u LOCAL_CI_FLUTTER_SDK LOCAL_CI_TOOLCHAINS=/tc bash -c 'source "$0"; flutter_sdk_for_sha "$1"' "$ROOT/scripts/ci/flutter_sdk.sh" "$1" 2>/dev/null); }
[[ "$(cd "$fv_repo" && flutter_pinned_version "$fv_a")" == "3.44.5" ]] || fail "pinned version of old commit"
[[ "$(fv_got "$fv_b")" == "/tc/flutter-3.50.1" ]] || fail "SDK path follows .fvmrc of the tested commit"
[[ "$(fv_got "$fv_a")" == "/tc/flutter-3.44.5" ]] || fail "SDK path for an older commit"
fv_got "$fv_c" >/dev/null && fail "a commit without .fvmrc must stop with an error"
[[ "$(cd "$fv_repo" && LOCAL_CI_FLUTTER_SDK=/x bash -c 'source "$0"; flutter_sdk_for_sha "$1"' "$ROOT/scripts/ci/flutter_sdk.sh" "$fv_b")" == "/x" ]] \
  || fail "LOCAL_CI_FLUTTER_SDK overrides .fvmrc"
grep -q 'flutter-3\.[0-9]' scripts/local_ci.sh && fail "scripts/local_ci.sh hard-codes a Flutter version again"
rm -rf "$fv_repo"

# TAS-1072: only ci.yml changes what CI runs; another workflow is guards only.
[[ "$(printf '.github/workflows/deploy-ios.yml\n' | ci_jobs_for_paths)" == "ios-guards android-guards" ]] \
  || fail "deploy-ios.yml should need the guards only (got $(printf '.github/workflows/deploy-ios.yml\n' | ci_jobs_for_paths))"
[[ "$(printf '.github/dependabot.yml\n' | ci_jobs_for_paths)" == "ios-guards android-guards" ]] || fail ".github/ files other than ci.yml should need the guards only"
[[ "$(printf '.github/workflows/ci.yml\n' | ci_jobs_for_paths)" == "$CI_JOBS_GITHUB" ]] || fail "ci.yml should need every job"
# ...and ci.yml skips by the same mapping: every job but the guards waits for
# the "Changes" job and checks its own id in its output.
for j in analyze test p0-scripts build-web functions rules-shard; do
  id="$j"; [[ "$j" == rules-shard ]] && id=rules
  awk -v j="  $j:" '$0==j{f=1;next} f&&/^  [a-z]/{exit} f' .github/workflows/ci.yml \
    | grep -q "contains(needs.changes.outputs.jobs, ' $id ')" || fail "ci.yml job $j does not skip by the Changes job"
done
grep -q "^    name: Changes$" .github/workflows/ci.yml || fail "ci.yml has no Changes job (merge_guard.sh looks for it)"

# TAS-1084: dart format check on the changed Dart files only (needs dart;
# skipped where it is missing, e.g. the GitHub guards runner).
if command -v dart >/dev/null 2>&1; then
  df="$(mktemp -d)"
  (
    cd "$df" && git init -q && git config user.email t@t && git config user.name t
    mkdir -p lib/l10n && printf 'void   old( ){}\n' > lib/old.dart
    git add -A && git commit -qm base && git branch -q base
    printf 'void ok() {}\n' > lib/ok.dart
    printf 'void   gen( ){}\n' > lib/x.g.dart
    printf 'void   l( ){}\n' > lib/l10n/app_localizations_ar.dart
    git add -A && git commit -qm formatted
    bash "$ROOT/scripts/ci/dart_format_changed.sh" base >/dev/null 2>&1 \
      || { echo "dart_format_changed refused formatted files, generated files or an old unformatted file"; exit 1; }
    printf 'void   bad( ){}\n' > lib/bad.dart && git add -A && git commit -qm bad
    bash "$ROOT/scripts/ci/dart_format_changed.sh" base >/dev/null 2>&1 \
      && { echo "dart_format_changed passed an unformatted changed file"; exit 1; }
    bash "$ROOT/scripts/ci/dart_format_changed.sh" nosuchbase >/dev/null 2>&1 \
      && { echo "dart_format_changed passed with a base it cannot diff"; exit 1; }
    exit 0
  ) || fail "dart_format_changed.sh (see above)"
  rm -rf "$df"
fi

# TAS-988 / TAS-965: merge_guard refuses a PR while its base gained changes
# that need the same CI jobs and the head does not have them. A fake `gh` on PATH answers from env vars and logs
# a merge call instead of merging.
mg_dir="$(mktemp -d)"
cat > "$mg_dir/gh" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
  "pr view"*) echo "abc123 dev OPEN false" ;;
  *"/check-runs"*"details_url"*)
    # TAS-1064: which run each check run came from.
    for n in "Analyze" "Test" "iOS dev config (static)" "Android dev config (static)" \
      "P0 scripts (emulators)" "Functions lint & test" \
      "Firestore rules & delegate login e2e (emulators)" "Build web (release)"; do
      run="${MG_RUN:-77}"; [[ "$n" == "Test" && -n "${MG_TEST_RUN:-}" ]] && run="$MG_TEST_RUN"
      echo "$n|https://github.com/o/r/actions/runs/$run/job/1"
    done ;;
  *"/status"*"tested-base"*) printf '%b' "${MG_TB:-}" ;;
  *"/commits/hfail/check-runs"*) printf 'success\nfailure\n' ;;
  *"/check-runs"*)
    echo "Changes|completed|success"
    for n in "Analyze" "Test" "iOS dev config (static)" "Android dev config (static)" \
      "P0 scripts (emulators)" "Functions lint & test" \
      "Firestore rules & delegate login e2e (emulators)" "Build web (release)"; do
      echo "$n|completed|success"
    done ;;
  *"/status"*) : ;;
  *"/pulls/42/files"*) printf '%b' "$MG_PR_FILES" ;;
  # TAS-1079: the merge queue (other PRs' files, label events, holder checks).
  *"/pulls/"*"/files"*) a="$*"; n="${a#*pulls/}"; n="${n%%/*}"; v="MG_FILES_$n"; printf '%b' "${!v:-lib/core/x.dart\n}" ;;
  *"/issues/"*"/events"*) a="$*"; n="${a#*issues/}"; n="${n%%/*}"; v="MG_QT_$n"; echo "${!v:-}" ;;
  "pr list"*) [[ -n "${MG_QLIST_FAIL:-}" ]] && exit 1; printf '%b' "${MG_QLIST:-}" ;;
  "label create"* | "pr edit"*) echo "$*" >> "$MG_EDIT_LOG" ;;
  *"/compare/"*)
    [[ -n "${MG_CMP_FAIL:-}" ]] && exit 1
    echo "$*" >> "$MG_CMP_LOG"
    printf '%b' "$MG_CMP" ;;
  "pr merge"*) echo "$*" >> "$MG_LOG" ;;
  *) echo "fake gh: unexpected $*" >&2; exit 2 ;;
esac
FAKE
chmod +x "$mg_dir/gh"
mg_run() { # <pr files> <compare answer> [fail]
  : > "$mg_dir/log"; : > "$mg_dir/cmp"; : > "$mg_dir/edit"
  PATH="$mg_dir:$PATH" MERGE_QUEUE_NOW=100000 MG_EDIT_LOG="$mg_dir/edit" MG_LOG="$mg_dir/log" MG_CMP_LOG="$mg_dir/cmp" MG_PR_FILES="$1" MG_CMP="$2" MG_CMP_FAIL="${3:-}" \
    bash scripts/ci/merge_guard.sh 42 --merge >/dev/null 2>&1
}
# (a) rules PR + base changed the rules -> refused, no merge call.
mg_run 'firestore.rules\n' '2\nlib/x.dart\nfirestore.deploy.rules\n' && fail "merge_guard merged a rules PR behind rules changes"
[[ -s "$mg_dir/log" ]] && fail "merge_guard called gh pr merge after refusing"
# (b) rules PR + base did not change the rules -> merged, pinned to the head.
mg_run 'firestore.rules\n' '1\nlib/x.dart\n' || fail "merge_guard refused a rules PR with no newer rules changes"
grep -q -- "--match-head-commit abc123" "$mg_dir/log" || fail "merge_guard merge is not pinned to the checked head"
# (c) non-rules PR + base changed the rules -> merged.
mg_run 'lib/a.dart\n' '1\nfirestore.rules\n' || fail "merge_guard refused a PR that does not touch the rules"
# (d) compare failed, or returned 300 files -> refused.
mg_run 'firestore.rules\n' '' fail && fail "merge_guard merged when the compare failed"
[[ -s "$mg_dir/log" ]] && fail "merge_guard called gh pr merge after a failed compare"
mg_run 'firestore.rules\n' '300\nlib/x.dart\n' && fail "merge_guard merged on a truncated compare"
[[ -s "$mg_dir/log" ]] && fail "merge_guard called gh pr merge after a truncated compare"
# (e) one file of the list alone is enough.
mg_run 'scripts/build_firestore_rules.js\n' '1\ntest/rules/deploy-rules-budget.json\n' \
  && fail "merge_guard missed build_firestore_rules.js / deploy-rules-budget.json"
# TAS-965: any CI job the PR and the newer base changes share refuses, not
# only the rules. (f) the TAS-964 case: two Dart PRs, the second one behind.
mg_run 'lib/hr/day.dart\n' '1\nlib/hr/other.dart\n' && fail "merge_guard merged a Dart PR behind Dart changes (TAS-964)"
[[ -s "$mg_dir/log" ]] && fail "merge_guard called gh pr merge on a stale Dart PR"
# (g) non-Dart files that break the Dart build count too.
for f in pubspec.yaml lib/l10n/app_ar.arb analysis_options.yaml; do
  mg_run 'lib/a.dart\n' "1\n$f\n" && fail "merge_guard merged a Dart PR behind a $f change"
done
mg_run 'functions/src/a.ts\n' '1\nfunctions/src/b.ts\n' && fail "merge_guard merged a functions PR behind functions changes"
# (h) docs-only on either side, or unrelated jobs -> merged.
mg_run 'lib/a.dart\n' '2\ndocs/x.md\nREADME.md\n' || fail "merge_guard refused a Dart PR behind docs-only changes"
mg_run 'docs/x.md\n' '1\nlib/x.dart\n' || fail "merge_guard refused a docs-only PR"
mg_run 'functions/src/a.ts\n' '1\nlib/x.dart\n' || fail "merge_guard refused a functions PR behind a Dart-only change"
# (i) a workflow change needs every job, so a functions PR behind it refuses;
# a Dart PR does not (TAS-1064: Dart counts by area, and ci.yml is none).
mg_run 'functions/src/a.ts\n' '1\n.github/workflows/ci.yml\n' && fail "merge_guard merged a functions PR behind a ci.yml change"
mg_run 'lib/a.dart\n' '1\n.github/workflows/ci.yml\n' || fail "merge_guard refused a Dart PR behind a ci.yml-only change"
# TAS-1072: a PR that changes another workflow only is never held back.
mg_run '.github/workflows/deploy-ios.yml\n' '' fail || fail "merge_guard compared a deploy-ios.yml-only PR"
mg_run 'functions/src/a.ts\n' '1\n.github/workflows/deploy-ios.yml\n' || fail "merge_guard refused a functions PR behind a deploy-ios.yml change"
# TAS-1064: Dart by area. Two features apart -> merged; the same feature, or
# shared code on either side -> refused; l10n only against l10n or shared.
mg_run 'lib/features/hr/a.dart\n' '1\nlib/features/wallet/b.dart\n' || fail "merge_guard refused a Dart PR behind another feature"
mg_run 'lib/features/hr/a.dart\n' '1\ntest/features/hr/b_test.dart\n' && fail "merge_guard merged a Dart PR behind the same feature"
mg_run 'lib/features/hr/a.dart\n' '1\nlib/core/x.dart\n' && fail "merge_guard merged a feature PR behind a lib/core change"
mg_run 'lib/core/x.dart\n' '1\nlib/features/hr/a.dart\n' && fail "merge_guard merged a lib/core PR behind a feature change"
mg_run 'lib/features/hr/a.dart\n' '1\nlib/web/hr_system/x.dart\n' || fail "merge_guard refused a feature PR behind a web-only change"
mg_run 'lib/web/hr_system/x.dart\n' '1\ntest/web/x_test.dart\n' && fail "merge_guard merged a web PR behind web changes"
mg_run 'lib/features/hr/a.dart\n' '1\ntest/design/menus_test.dart\n' && fail "merge_guard merged a feature PR behind a test/design change"
mg_run 'lib/features/hr/a.dart\n' '1\nlib/l10n/app_ar.arb\n' || fail "merge_guard refused a feature PR behind an l10n-only change"
mg_run 'lib/l10n/app_ar.arb\nlib/features/hr/a.dart\n' '1\nlib/l10n/app_en.arb\n' && fail "merge_guard merged an l10n PR behind l10n changes"
mg_run 'lib/features/hr/a.dart\nfunctions/src/a.ts\n' '1\nlib/features/wallet/b.dart\nfunctions/src/b.ts\n' \
  && fail "merge_guard merged a functions change behind functions changes in a mixed PR"
# (j) a docs-only PR is not compared at all (a failing compare does not refuse it).
mg_run 'docs/x.md\n' '' fail || fail "merge_guard compared a docs-only PR"
# TAS-1064: compare from the base the PR's GitHub CI tested (status
# "tested-base"), when every needed job is green from that run.
TB="$(printf 'b%.0s' $(seq 40))"
cmp_from() { sed -n 's#.*/compare/\([^.]*\)\.\.\..*#\1#p' "$mg_dir/cmp" | head -1; }
# (k) status from the same run -> compared from the tested base; dev gained
# nothing since then -> merged.
MG_TB="$TB run 77\n" mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "merge_guard refused with a tested base and no newer changes"
[[ "$(cmp_from)" == "$TB" ]] || fail "merge_guard did not compare from the tested base (got $(cmp_from))"
# (l) dev gained Dart changes after the tested base -> refused.
MG_TB="$TB run 77\n" mg_run 'lib/a.dart\n' '1\nlib/x.dart\n' && fail "merge_guard merged a Dart PR behind Dart changes newer than its tested base"
# (m) no status, a malformed one, or one job from another run (re-run of a
# new run after dev moved) -> compared from the head.
mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' >/dev/null; [[ "$(cmp_from)" == "abc123" ]] || fail "no tested-base status: not compared from the head"
MG_TB="nonsense\n" mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' >/dev/null; [[ "$(cmp_from)" == "abc123" ]] || fail "malformed tested-base: not compared from the head"
MG_TB="$TB run 77\n" MG_TEST_RUN=78 mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' >/dev/null
[[ "$(cmp_from)" == "abc123" ]] || fail "jobs from two runs: not compared from the head"
# (n) a needed job green only from local-ci -> compared from the head.
mg_dir_gh="$mg_dir/gh"; cp "$mg_dir_gh" "$mg_dir/gh.orig"
sed -i.bak 's/^    for n in "Analyze" "Test" "iOS/    for n in "Analyze" "iOS/' "$mg_dir_gh"
sed -i.bak 's#^  \*"/status"\*) : ;;#  *"/status"*) echo "local-ci/test|success" ;;#' "$mg_dir_gh"
MG_TB="$TB run 77\n" mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "merge_guard refused a PR whose Test passed in local-ci"
[[ "$(cmp_from)" == "abc123" ]] || fail "a job green from local-ci only: not compared from the head"
mv "$mg_dir/gh.orig" "$mg_dir_gh"
# TAS-1079: the merge queue. Now = 100000, TTL 120 min; PR 51 holds the label
# (shared files by default), labeled 10 min ago unless said otherwise.
Q51="51 false h1\n"
# (o) a Dart PR behind a valid holder waits, even when up to date.
MG_QLIST="$Q51" MG_QT_51=99400 mg_run 'lib/features/hr/a.dart\n' '1\ndocs/x.md\n' \
  && fail "merge_guard merged a Dart PR while another PR holds the merge queue"
[[ -s "$mg_dir/log" ]] && fail "merge_guard called gh pr merge while the queue is held"
grep -q -- "--add-label" "$mg_dir/edit" && fail "a feature-only PR joined the merge queue"
# (p) PRs without Dart files never wait.
MG_QLIST="$Q51" MG_QT_51=99400 mg_run 'docs/x.md\n' '' || fail "merge_guard held back a docs-only PR"
MG_QLIST="$Q51" MG_QT_51=99400 mg_run 'functions/src/a.ts\n' '1\nlib/x.dart\n' || fail "merge_guard held back a functions-only PR"
MG_QLIST="$Q51" MG_QT_51=99400 mg_run 'firestore.rules\n' '1\nlib/x.dart\n' || fail "merge_guard held back a rules-only PR"
# (q) the holder itself merges; of two holders the older turn goes first, no deadlock.
MG_QLIST="42 false abc123\n" MG_QT_42=99400 mg_run 'pubspec.lock\n' '1\ndocs/x.md\n' || fail "merge_guard refused the queue holder"
MG_QLIST="42 false abc123\n$Q51" MG_QT_42=99400 MG_QT_51=99700 mg_run 'pubspec.lock\n' '1\ndocs/x.md\n' \
  || fail "merge_guard refused the older of two queue holders"
MG_QLIST="42 false abc123\n$Q51" MG_QT_42=99700 MG_QT_51=99400 mg_run 'pubspec.lock\n' '1\ndocs/x.md\n' \
  && fail "merge_guard merged the newer of two queue holders first"
grep -q -- "--add-label" "$mg_dir/edit" && fail "a PR with a valid turn took the label again"
MG_QLIST="42 false abc123\n$Q51" MG_QT_42=99400 MG_QT_51=99400 mg_run 'pubspec.lock\n' '1\ndocs/x.md\n' \
  || fail "merge_guard: same turn time, the lower PR number goes first"
# (r) the lock frees: turn expired, draft, failed check, holder not shared, or the queue unreadable.
MG_QLIST="$Q51" MG_QT_51=90000 mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "an expired turn still holds the queue"
MG_QLIST="51 true h1\n" MG_QT_51=99400 mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "a draft holds the queue"
MG_QLIST="51 false hfail\n" MG_QT_51=99400 mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "a holder with a failed check holds the queue"
MG_QLIST="$Q51" MG_QT_51=99400 MG_FILES_51='lib/features/x/a.dart\n' mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' \
  || fail "a holder without shared Dart code holds the queue"
MG_QLIST="$Q51" MG_QT_51='' mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "a holder with no label event holds the queue"
MG_QLIST_FAIL=1 mg_run 'lib/a.dart\n' '1\ndocs/x.md\n' || fail "an unreadable queue blocked the merge (the queue is not the safety check)"
# (s) a shared PR refused for newer Dart changes takes a turn by itself; an
# expired turn is renewed (label off, then on); a feature PR does not join.
mg_run 'pubspec.lock\n' '1\nlib/features/hr/x.dart\n' && fail "merge_guard merged a shared PR behind Dart changes"
grep -q -- "pr edit 42 .*--add-label merge-queue: waiting" "$mg_dir/edit" || fail "a refused shared PR did not join the merge queue"
MG_QLIST="42 false abc123\n" MG_QT_42=90000 mg_run 'pubspec.lock\n' '1\nlib/x.dart\n' || true
grep -q -- "--remove-label" "$mg_dir/edit" || fail "an expired turn was not renewed"
mg_run 'lib/features/hr/a.dart\n' '1\nlib/core/x.dart\n' || true
[[ -s "$mg_dir/edit" ]] && fail "a feature PR joined the merge queue"
rm -rf "$mg_dir"

# TAS-1142: the Mac agent moves its own clean detached checkout to origin/dev and
# runs the new version; a branch or local changes stay; a red gate is recorded.
ma="$tmp/mac-agent"; mkdir -p "$ma/state"
ma_git() { git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false -C "$@"; }
git init -q -b dev "$ma/origin"
mkdir -p "$ma/origin/scripts/ci"
cp scripts/ci/mac_agent.sh "$ma/origin/scripts/ci/"
printf 'echo "old $*" >>"$MA_OUT"\n' >"$ma/origin/scripts/local_ci.sh"
ma_git "$ma/origin" add -A; ma_git "$ma/origin" commit -qm one
git clone -q "$ma/origin" "$ma/repo"
git -C "$ma/repo" checkout -q --detach origin/dev
printf 'echo "new" >>"$MA_OUT"; exit "${MA_RC:-0}"\n' >"$ma/origin/scripts/local_ci.sh"
ma_git "$ma/origin" commit -qam two
ma_run() { MA_OUT="$ma/out" TASHIL_CI_REPO="$ma/repo" TASHIL_CI_STATE="$ma/state" MAC_AGENT_ONLY=gate \
  bash "$ma/repo/scripts/ci/mac_agent.sh" >/dev/null 2>&1; }
MA_RC=1 ma_run
[[ "$(cat "$ma/out")" == new ]] || fail "mac_agent ran the old checkout: $(cat "$ma/out")"
ma_two="$(git -C "$ma/origin" rev-parse HEAD)"
[[ "$(git -C "$ma/repo" rev-parse HEAD)" == "$ma_two" ]] || fail "mac_agent did not update itself"
[[ "$(cut -d' ' -f1,2,4 "$ma/state/mac-gate-red")" == "1 $ma_two $ma_two" ]] || fail "a red mac-gate was not recorded"
ma_git "$ma/origin" commit -q --allow-empty -m three
MA_RC=1 ma_run
[[ "$(cut -d' ' -f1,2 "$ma/state/mac-gate-red")" == "2 $ma_two" ]] || fail "red mac-gate count is wrong"
ma_git "$ma/origin" commit -q --allow-empty -m four
ma_run
[[ ! -e "$ma/state/mac-gate-red" ]] || fail "a green mac-gate did not clear the notice"
ma_git "$ma/origin" commit -q --allow-empty -m five
echo '# local' >>"$ma/repo/scripts/local_ci.sh"
ma_before="$(git -C "$ma/repo" rev-parse HEAD)"
ma_run
[[ "$(git -C "$ma/repo" rev-parse HEAD)" == "$ma_before" ]] || fail "mac_agent moved a checkout with local changes"
grep -q '^# local' "$ma/repo/scripts/local_ci.sh" || fail "mac_agent dropped local changes"

echo "OK test/scripts/ci_tooling_test.sh"
