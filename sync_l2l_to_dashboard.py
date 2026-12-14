"""
Pulls OEE/Downtime (per line) and Code Red/Code Yellow (counts) from L2L
and saves them in Supabase (table l2l_data). The DDS Dashboard reads them
from there, behind the login. Nothing is written to the public website.

"Downtime" is L2L's downtime_minutes minus nonproduction_minutes (planned
non-production time), so a line that's simply not scheduled to run doesn't
count the same as one that's actually down during scheduled time.

Needs these settings (the GitHub Action provides them from repo secrets):
    SUPABASE_URL          e.g. https://abcdxyz.supabase.co
    SUPABASE_SECRET_KEY   Supabase > Settings > API Keys > Secret key
and config.py (the Action writes it from the L2L_API_KEY secret).

Usage:
    python sync_l2l_to_dashboard.py                          # last 7 days through today
    python sync_l2l_to_dashboard.py 2026-09-05               # one date
    python sync_l2l_to_dashboard.py 2026-09-02 2026-09-07    # a range (inclusive)

Each run re-sends every day in its range. A day that's already saved is
simply overwritten, so a missed run is caught up by the next one.
"""

import json
import os
import sys
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta, timezone

import config
from l2l_client import get_daily_oee, get_dispatches

SUPABASE_URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
SUPABASE_KEY = os.environ.get("SUPABASE_SECRET_KEY", "")


def to_number(value):
    # L2L sends numbers as text (e.g. "1415.09"); blank/None -> None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def save_rows(rows):
    """Upsert rows into Supabase table l2l_data (same id = overwrite)."""
    url = SUPABASE_URL + "/rest/v1/l2l_data?on_conflict=id"
    body = json.dumps(rows).encode("utf-8")
    headers = {
        "apikey": SUPABASE_KEY,   # new Supabase secret keys go in this header only
        "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates,return=minimal",
    }
    if not SUPABASE_KEY.startswith("sb_"):
        # an older service_role key (starts with "eyJ") also needs this header
        headers["Authorization"] = "Bearer " + SUPABASE_KEY
    request = urllib.request.Request(url, data=body, method="POST", headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.status
    except urllib.error.HTTPError as exc:
        raise RuntimeError(f"Supabase refused the save ({exc.code}): {exc.read().decode('utf-8', 'replace')[:300]}")


def sync(target_date):
    day = target_date.strftime("%Y-%m-%d")
    start = day + " 00:00"
    end = (target_date + timedelta(days=1)).strftime("%Y-%m-%d") + " 00:00"
    now = datetime.now(timezone.utc).isoformat()
    print(f"Pulling L2L data for {day} ...")

    rows = []

    # One row per line: OEE and unplanned downtime
    for record in get_daily_oee(config.SITE_NUMBER, start, end, config.LINE_CODES) or []:
        line = config.LINECODE_DICT.get(record.get("line"))
        if not line:
            continue
        oee = to_number(record.get("overall_equipment_effectiveness"))
        downtime_minutes = to_number(record.get("downtime_minutes"))
        planned_minutes = to_number(record.get("nonproduction_minutes")) or 0
        downtime = None
        if downtime_minutes is not None:
            # never below zero: planned time can be logged larger than total downtime
            downtime = round(max(downtime_minutes - planned_minutes, 0), 2)
        rows.append({"id": day + "|" + line, "entry_date": day, "line": line,
                     "oee": oee, "downtime": downtime, "synced_at": now})
        print(f"  {line}: OEE={oee}  Downtime={downtime}")

    # One row for the day (line ''): Code Red / Code Yellow counts
    dispatches = get_dispatches(config.SITE_NUMBER, start, end, config.LINE_CODES) or []
    code_red = sum(1 for d in dispatches if d.get("dispatchtype") == config.CODE_RED_ID)
    code_yellow = sum(1 for d in dispatches if d.get("dispatchtype") == config.CODE_YELLOW_ID)
    rows.append({"id": day + "|", "entry_date": day, "line": "",
                 "code_red": code_red, "code_yellow": code_yellow, "synced_at": now})
    print(f"  Code Red={code_red}  Code Yellow={code_yellow}")

    # Every row in one request must have the same columns
    columns = ["id", "entry_date", "line", "oee", "downtime", "code_red", "code_yellow", "synced_at"]
    rows = [{c: row.get(c) for c in columns} for row in rows]
    save_rows(rows)
    print(f"  saved {len(rows)} rows")


if __name__ == "__main__":
    if not SUPABASE_URL or not SUPABASE_KEY:
        sys.exit("Set SUPABASE_URL and SUPABASE_SECRET_KEY first (GitHub: repo Settings > Secrets > Actions).")

    if len(sys.argv) >= 3:
        d = datetime.strptime(sys.argv[1], "%Y-%m-%d").date()
        last = datetime.strptime(sys.argv[2], "%Y-%m-%d").date()
        while d <= last:
            sync(d)
            d += timedelta(days=1)
    elif len(sys.argv) == 2:
        sync(datetime.strptime(sys.argv[1], "%Y-%m-%d").date())
    else:
        today = date.today()
        for offset in range(6, -1, -1):   # oldest first: 6 days ago ... today
            sync(today - timedelta(days=offset))
