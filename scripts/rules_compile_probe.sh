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
#   Each round posts a tiny ruleset, the base file and the candidate file one
#   after the other, so Google's load (which moves the time by +-1.5 s within
#   an hour) hits the three alike. Then prints p50 / p90 / max of the 200
#   runs of each file, the non-200 count, and candidate - base. A file
#   argument may be <git ref>:<path> (read with git show).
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
  r="$(curl -s -o "$TMP/out" -w '%{http_code} %{time_total}' -X POST \
    "https://firebaserules.googleapis.com/v1/projects/${PROJECT}:test" \
    -H "Authorization: Bearer ${TOKEN}" \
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
fetch "$BASE" "$TMP/base.rules"
fetch "$CAND" "$TMP/cand.rules"
for f in tiny base cand; do body "$TMP/$f.rules" "$TMP/$f.json"; done

echo "project: $PROJECT, $RUNS rounds of tiny -> base -> candidate"
echo "base:      $BASE ($(wc -c < "$TMP/base.rules" | tr -d ' ') bytes)"
echo "candidate: $CAND ($(wc -c < "$TMP/cand.rules" | tr -d ' ') bytes)"
: > "$TMP/results"
for i in $(seq 1 "$RUNS"); do
  line="round $i:"
  for f in tiny base cand; do
    read -r code secs errors <<< "$(post "$TMP/$f.json")"
    echo "$f $code $secs $errors" >> "$TMP/results"
    line+=" $f $code ${secs}s"
    if [[ "$errors" != "ok" && "$errors" != "-" ]]; then line+=" ($errors)"; fi
  done
  echo "$line"
done

node -e '
const rows = require("fs").readFileSync(process.argv[1], "utf8").trim().split("\n").map((l) => l.split(" "));
// Nearest-rank percentile over the HTTP 200 runs.
const pct = (a, p) => a.length ? a[Math.max(0, Math.ceil(p * a.length) - 1)] : NaN;
const s = {};
for (const f of ["tiny", "base", "cand"]) {
  const ok = rows.filter((r) => r[0] === f && r[1] === "200").map((r) => +r[2]).sort((x, y) => x - y);
  s[f] = {
    n: ok.length,
    other: rows.filter((r) => r[0] === f && r[1] !== "200").length,
    errs: rows.filter((r) => r[0] === f && r[1] === "200" && r[3] !== "ok").length,
    p50: pct(ok, 0.5), p90: pct(ok, 0.9), max: ok.length ? ok[ok.length - 1] : NaN,
  };
}
const fx = (x) => Number.isNaN(x) ? "  n/a" : x.toFixed(2).padStart(5);
const name = {tiny: "tiny     ", base: "base     ", cand: "candidate"};
console.log("\nfile        200s  non-200  p50    p90    max");
for (const f of ["tiny", "base", "cand"]) {
  const x = s[f];
  console.log(`${name[f]}   ${String(x.n).padStart(3)}  ${String(x.other).padStart(6)}  ${fx(x.p50)}  ${fx(x.p90)}  ${fx(x.max)}` +
    (x.errs ? `  (${x.errs} runs with compile errors)` : ""));
}
const d = (k) => fx(s.cand[k] - s.base[k]);
console.log(`\ncandidate - base: p50 ${d("p50")} s, p90 ${d("p90")} s, max ${d("max")} s`);
console.log(`over tiny:        base p50 ${fx(s.base.p50 - s.tiny.p50)} s, candidate p50 ${fx(s.cand.p50 - s.tiny.p50)} s`);
' "$TMP/results"
