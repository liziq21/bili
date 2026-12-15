#!/usr/bin/env bash
# Runs a command and retries it only when the failure looks like a transient
# network problem (HTTP 429/5xx, connection reset, timeout). Compile errors
# fail on the first attempt so real build breakage is never masked by retries.
# The policy and call sites live in .github/workflows/ci-build.yml (issue #1098).
#
# Usage: retry_transient_command.sh MAX_ATTEMPTS INITIAL_DELAY_SECONDS COMMAND [ARG...]
#
# Optional environment:
#   RETRY_LOG_PATH  keep the combined output in this file instead of a temp file
set -uo pipefail

usage() {
  echo "usage: $0 MAX_ATTEMPTS INITIAL_DELAY_SECONDS COMMAND [ARG...]" >&2
  exit 2
}

[ "$#" -ge 3 ] || usage

max_attempts=$1
initial_delay=$2
shift 2

case $max_attempts in '' | *[!0-9]*) usage ;; esac
case $initial_delay in '' | *[!0-9]*) usage ;; esac
[ "$max_attempts" -ge 1 ] || usage

transient_pattern='Received status code (429|5[0-9][0-9])|Too Many Requests|Connection reset|Connection refused|Connect timed out|Read timed out|NoHttpResponseException|Temporary failure in name resolution|SSLHandshakeException'

if [ -n "${RETRY_LOG_PATH:-}" ]; then
  combined_log=$RETRY_LOG_PATH
else
  combined_log=$(mktemp)
fi
# Each attempt is classified from its own output. Classifying the combined log
# would retry a later compile error just because an earlier attempt hit a 429.
attempt_log=$(mktemp)
cleanup() {
  rm -f "$attempt_log"
  if [ -z "${RETRY_LOG_PATH:-}" ]; then
    rm -f "$combined_log"
  fi
}
trap cleanup EXIT
: >"$combined_log"

delay=$initial_delay
attempt=1
while :; do
  echo "::group::Attempt $attempt/$max_attempts: $*"
  : >"$attempt_log"
  "$@" 2>&1 | tee "$attempt_log" | tee -a "$combined_log"
  status=${PIPESTATUS[0]}
  echo "::endgroup::"

  [ "$status" -eq 0 ] && exit 0

  if ! grep -Eq "$transient_pattern" "$attempt_log"; then
    echo "::error::Command failed with a non-transient error (exit $status); not retrying."
    exit "$status"
  fi
  if [ "$attempt" -ge "$max_attempts" ]; then
    echo "::error::Command still failing after $attempt attempts (exit $status); giving up."
    exit "$status"
  fi

  echo "::warning::Transient network failure (exit $status); retrying in ${delay}s (attempt $((attempt + 1))/$max_attempts)."
  sleep "$delay"
  delay=$((delay * 2))
  attempt=$((attempt + 1))
done
