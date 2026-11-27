#!/usr/bin/env bash
# Run all four mission shards with at most two concurrent workers.
set -euo pipefail
cd "$(dirname "$0")/.."
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
workers=${BALANCE_WORKERS:-2}
if [[ ! "$workers" =~ ^[12]$ ]]; then
  echo 'BALANCE_WORKERS must be 1 or 2' >&2
  exit 2
fi
status=0
for ((first=0; first<4; first+=workers)); do
  pids=()
  for ((shard=first; shard<first+workers && shard<4; shard++)); do
    SHARD="$shard/4" node tests/balance.test.js > "$logs/$shard.log" 2>&1 &
    pids+=("$!")
  done
  for offset in "${!pids[@]}"; do
    if ! wait "${pids[$offset]}"; then status=1; fi
    cat "$logs/$((first+offset)).log"
  done
done
exit "$status"
