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
# REMOTE_HOST is the server's ssh destination (user@host). When unset, it comes
# from infra/lib/remote-host.sh in the workspace.
set -euo pipefail

seconds_between_checks="${1:-60}"
workspace_root="$(cd "$(dirname "$0")/../../.." && pwd)"
if [[ -z "${REMOTE_HOST:-}" ]]; then
  resolve_remote_host="$workspace_root/infra/lib/remote-host.sh"
  [[ -f "$resolve_remote_host" ]] || {
    echo "Set REMOTE_HOST to the server's ssh destination (user@host)." >&2
    exit 1
  }
  # Without pipefail, a missing HOME_SERVER reaches that file's own error
  # message instead of ending this script silently.
  set +o pipefail
  # shellcheck source=/dev/null
  source "$resolve_remote_host"
  set -o pipefail
fi

open_workouts() {
  /usr/bin/ssh -o ConnectTimeout=10 "$REMOTE_HOST" \
    "docker compose -p infra exec -T postgres psql -q -At -v ON_ERROR_STOP=1 -U workouts -d workouts" <<'SQL'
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
