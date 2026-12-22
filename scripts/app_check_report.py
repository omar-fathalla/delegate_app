#!/usr/bin/env python3
"""App Check readiness report (TAS-1120): read-only, counts only.

Reads the verification line firebase-functions writes for every callable
(VALID / INVALID / MISSING) and prints the split per day, per callable and per
Cairo hour. No uid, phone or token is read. The logs hold no platform or app
version, so the report cannot split by them.

  python3 scripts/app_check_report.py --project tashil-dev --days 1

A high INVALID share that ends at 10:00 Cairo (midnight Pacific) means the
Play Integrity daily quota ran out, not bad clients.
"""
import argparse
import collections
import csv
import datetime as dt
import io
import subprocess
from zoneinfo import ZoneInfo

CAIRO = ZoneInfo("Africa/Cairo")
STATUSES = ("VALID", "INVALID", "MISSING")
FIELDS = "timestamp,resource.labels.function_name,jsonPayload.verifications.app"


def parse_rows(text):
    """CSV text -> (Cairo datetime, function, status); other rows are skipped."""
    rows = []
    for row in csv.reader(io.StringIO(text)):
        if len(row) != 3 or row[2] not in STATUSES:
            continue
        at = dt.datetime.fromisoformat(row[0][:19]).replace(tzinfo=dt.timezone.utc)
        rows.append((at.astimezone(CAIRO), row[1], row[2]))
    return rows


def split(rows, key):
    out = collections.defaultdict(collections.Counter)
    for row in rows:
        out[key(row)][row[2]] += 1
    return dict(out)


def table(title, groups):
    lines = [f"{title:<44}{'VALID':>8}{'INVALID':>9}{'MISSING':>9}{'not valid':>11}"]
    for name in sorted(groups):
        count = groups[name]
        total = sum(count.values())
        bad = 100 * (total - count["VALID"]) / total
        lines.append(f"{name:<44}{count['VALID']:>8}{count['INVALID']:>9}{count['MISSING']:>9}{bad:>10.1f}%")
    return "\n".join(lines)


def fetch(project, start, end, limit):
    query = (
        'resource.type="cloud_function" AND jsonPayload.verifications.app:* '
        f'AND timestamp>="{start:%Y-%m-%dT%H:%M:%SZ}" AND timestamp<"{end:%Y-%m-%dT%H:%M:%SZ}"'
    )
    text = subprocess.run(
        ["gcloud", "logging", "read", query, "--project", project, f"--limit={limit}",
         f"--format=csv[no-heading]({FIELDS})"],
        check=True, capture_output=True, text=True,
    ).stdout
    if len(text.splitlines()) >= limit:
        raise SystemExit(f"Reached the limit of {limit} rows for {start:%Y-%m-%d}: raise --limit")
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--project", required=True)
    parser.add_argument("--days", type=int, default=1)
    parser.add_argument("--limit", type=int, default=30000, help="max rows per day")
    args = parser.parse_args()
    now = dt.datetime.now(dt.timezone.utc)
    rows = []
    for back in range(args.days, 0, -1):
        start = now - dt.timedelta(days=back)
        rows += parse_rows(fetch(args.project, start, start + dt.timedelta(days=1), args.limit))
    if not rows:
        print("No callable calls in this period.")
        return
    print(table("day (Cairo)", split(rows, lambda r: f"{r[0]:%Y-%m-%d}")), end="\n\n")
    print(table("callable", split(rows, lambda r: r[1])), end="\n\n")
    print(table("hour (Cairo)", split(rows, lambda r: f"{r[0]:%H}:00")))


if __name__ == "__main__":
    main()
