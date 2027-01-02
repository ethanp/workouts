#!/usr/bin/env bash
# Returns once no workout is open, so that an automatic iPhone install does not
# replace the Watch app while it records one: that stops the recording, and can
# leave the Watch app stuck installing.
#
# A paused workout counts as open. One left unchanged for 2 hours does not.
# Exits 1 when the home server cannot say. Installs the person starts
# themselves do not go through this.
#
#   bash scripts/wait_for_open_workout.sh [seconds between checks]
#
# Needs the workspace's infra repo, whose query command finds the server.
set -euo pipefail

seconds_between_checks="${1:-60}"
workspace_root="$(cd "$(dirname "$0")/../../.." && pwd)"

open_workouts() {
  "$workspace_root/infra/tools/query_app_database.sh" workouts <<'SQL'
SELECT count(*) FROM sessions
WHERE completed_at IS NULL
  AND coalesce(updated_at, started_at) > now() - interval '2 hours';
SQL
}

while true; do
  if ! open_count="$(open_workouts)" || [[ ! "$open_count" =~ ^[0-9]+$ ]]; then
    echo "Could not ask the home server whether a workout is open" >&2
    exit 1
  fi
  if [[ "$open_count" == 0 ]]; then
    echo "No workout is open"
    exit 0
  fi
  echo "$(date +%H:%M:%S) A workout is open, checking again in ${seconds_between_checks}s"
  sleep "$seconds_between_checks"
done
