#!/usr/bin/env bash
# TAS-339 / TAS-542: how long Google takes to compile a rules file (read-only).
#
# The Firebase Rules API refuses a ruleset whose compile takes more than
# about 6 s with `503 UNAVAILABLE` (on :test, rulesets.create and the release
# update alike), so a deploy fails even though the file is valid. This posts
# the file to projects/<project>:test, which only compiles it and changes
# nothing (no ruleset is created, nothing is released).
#
# One file:
#   bash scripts/rules_compile_probe.sh [rules file] [runs] [project]
#   defaults: firestore.rules, 5 runs, tashil-dev
#   Prints the HTTP code and the time of each run.
#
# Before / after (TAS-542), the way to measure a rules change:
#   bash scripts/rules_compile_probe.sh --compare <base file> <candidate file> [runs] [project]
#   e.g. --compare origin/dev:firestore.deploy.rules firestore.deploy.rules 10
#   Each round posts a tiny ruleset, then the base and the candidate file
#   (their order swaps every round), so Google's load (which moves the time
#   by +-1.5 s within an hour) hits the three alike. Then prints p50 / p90 /
#   max per file and candidate - base. A run that is not HTTP 200 (503 = the
#   compile went over the limit) or has compile errors counts as "fail", an
#   infinite time, so it raises the percentiles instead of being dropped.
#   A file argument may be <git ref>:<path> (read with git show; run
#   `git fetch` first, the resolved commit is printed).
#
# Needs `gcloud auth login` (an account that can read the project's rules).
# The access token stays in a variable and is never printed.
set -euo pipefail

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Copy a file argument (a path, or <git ref>:<path>) to $2.
fetch() {
  if [[ -f "$1" ]]; then
    cp "$1" "$2"
  elif git cat-file -e "$1" 2>/dev/null; then
    git show "$1" > "$2"
    echo "  ($1 = $(git rev-parse --short "${1%%:*}"))"
  else
    echo "no such file or git object: $1" >&2
    exit 2
  fi
}

# Write the :test request body for rules file $1 to $2.
body() {
  node -e '
const fs = require("fs");
const content = fs.readFileSync(process.argv[1], "utf8");
const name = /service\s+firebase\.storage/.test(content) ? "storage.rules" : "firestore.rules";
fs.writeFileSync(process.argv[2], JSON.stringify({source: {files: [{name, content}]}}));
' "$1" "$2"
}

# Post body $1 once; prints "<http code> <seconds> <ok|N_compile_errors|->".
post() {
  local r errors="-"
  # --max-time: a request Google leaves hanging ends as http 000 (= fail)
  # instead of stopping the probe. The token goes in on stdin (-H @-, curl
  # 7.55+), so it is not in curl's argv where `ps` would show it.
  r="$(printf 'Authorization: Bearer %s\n' "$TOKEN" | curl -s --max-time 30 \
    -o "$TMP/out" -w '%{http_code} %{time_total}' -X POST \
    "https://firebaserules.googleapis.com/v1/projects/${PROJECT}:test" \
    -H @- \
    -H "x-goog-user-project: ${PROJECT}" \
    -H 'Content-Type: application/json' \
    --data-binary @"$1")"
  if [[ "${r%% *}" == "200" ]]; then
    errors="$(node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
const n = (d.issues || []).filter((i) => i.severity === "ERROR").length;
process.stdout.write(n ? `${n}_compile_errors` : "ok");
' "$TMP/out")"
  fi
  echo "$r $errors"
}

if [[ "${1:-}" != "--compare" ]]; then
  FILE="${1:-firestore.rules}"
  RUNS="${2:-5}"
  PROJECT="${3:-tashil-dev}"
  TOKEN="$(gcloud auth print-access-token)"
  body "$FILE" "$TMP/body"
  echo "file: $FILE ($(wc -c < "$FILE" | tr -d ' ') bytes), project: $PROJECT"
  for i in $(seq 1 "$RUNS"); do
    read -r code secs errors <<< "$(post "$TMP/body")"
    [[ "$errors" == "-" ]] && errors=""
    echo "run $i: http $code, $secs s $errors"
  done
  exit 0
fi

shift
if [[ $# -lt 2 ]]; then
  echo "usage: $0 --compare <base file> <candidate file> [runs] [project]" >&2
  exit 2
fi
BASE="$1"
CAND="$2"
RUNS="${3:-10}"
PROJECT="${4:-tashil-dev}"
# A working-tree firestore.deploy.rules is only as new as the last build.
if [[ "$BASE" == "firestore.deploy.rules" || "$CAND" == "firestore.deploy.rules" ]] &&
   ! node scripts/build_firestore_rules.js --check >/dev/null 2>&1; then
  echo "warning: firestore.deploy.rules is stale; run \`node scripts/build_firestore_rules.js\` first" >&2
fi
TOKEN="$(gcloud auth print-access-token)"

cat > "$TMP/tiny.rules" <<'EOF'
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
EOF
echo "project: $PROJECT, $RUNS rounds of tiny, base and candidate"
fetch "$BASE" "$TMP/base.rules"
fetch "$CAND" "$TMP/cand.rules"
for f in tiny base cand; do body "$TMP/$f.rules" "$TMP/$f.json"; done

echo "base:      $BASE ($(wc -c < "$TMP/base.rules" | tr -d ' ') bytes)"
echo "candidate: $CAND ($(wc -c < "$TMP/cand.rules" | tr -d ' ') bytes)"
: > "$TMP/results"
for i in $(seq 1 "$RUNS"); do
  line="round $i:"
  order="tiny base cand"
  (( i % 2 == 0 )) && order="tiny cand base"
  for f in $order; do
    read -r code secs errors <<< "$(post "$TMP/$f.json")"
    echo "$f $code $secs $errors" >> "$TMP/results"
    line+=" $f $code ${secs}s"
    if [[ "$errors" != "ok" && "$errors" != "-" ]]; then line+=" ($errors)"; fi
  done
  echo "$line"
done

node -e '
const rows = require("fs").readFileSync(process.argv[1], "utf8").trim().split("\n").map((l) => l.split(" "));
// Nearest-rank percentile; a run that is not 200 + "ok" is a fail (Infinity).
const pct = (a, p) => a[Math.max(0, Math.ceil(p * a.length) - 1)];
const s = {};
for (const f of ["tiny", "base", "cand"]) {
  const mine = rows.filter((r) => r[0] === f);
  const t = mine.map((r) => (r[1] === "200" && r[3] === "ok" ? +r[2] : Infinity)).sort((x, y) => x - y);
  s[f] = {ok: t.filter(Number.isFinite).length, fail: t.filter((x) => !Number.isFinite(x)).length,
    p50: pct(t, 0.5), p90: pct(t, 0.9), max: t[t.length - 1]};
}
const fx = (x) => (Number.isFinite(x) ? x.toFixed(2) : "fail").padStart(5);
const name = {tiny: "tiny     ", base: "base     ", cand: "candidate"};
console.log("\nfile         ok  fail    p50    p90    max");
for (const f of ["tiny", "base", "cand"]) {
  const x = s[f];
  console.log(`${name[f]}  ${String(x.ok).padStart(3)}  ${String(x.fail).padStart(4)}  ${fx(x.p50)}  ${fx(x.p90)}  ${fx(x.max)}`);
}
const d = (k) => (Number.isFinite(s.cand[k]) && Number.isFinite(s.base[k]) ? fx(s.cand[k] - s.base[k]) : "  n/a");
console.log(`\ncandidate - base: p50 ${d("p50")} s, p90 ${d("p90")} s, max ${d("max")} s`);
console.log(`over tiny:        base p50 ${fx(s.base.p50 - s.tiny.p50)} s, candidate p50 ${fx(s.cand.p50 - s.tiny.p50)} s`);
if (s.cand.fail) console.log(`candidate had ${s.cand.fail} failed runs (non-200 or compile errors): do not raise the budget on these numbers`);
' "$TMP/results"
