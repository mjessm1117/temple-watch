#!/usr/bin/env bash
# Direct W48 Web export and 844x390 touch boot proof.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
godot_bin=${GODOT_BIN:-/home/jess/projects/.tools/godot/godot}
out=/tmp/w48-web
mkdir -p "$out" "$repo/docs/w48/web"
if [[ ${1:-} != --boot-only ]]; then
  timeout 600 "$godot_bin" --headless --path "$repo/godot" --import > "$out/import.log" 2>&1
  if rg -n 'SCRIPT ERROR' "$out/import.log"; then
    echo 'Import has SCRIPT ERROR lines' >&2
    exit 1
  fi
  if compgen -G "$out/index.*" > /dev/null; then
    prior="$out/previous-$(date +%s)"
    mkdir -p "$prior"
    mv "$out"/index.* "$prior/"
  fi
  set +e
  timeout 900 "$godot_bin" --headless --path "$repo/godot" --export-release Web "$out/index.html" > "$out/export.log" 2>&1
  export_status=$?
  set -e
  if [[ $export_status -ne 0 ]]; then
    if [[ $export_status -ne 134 || ! -s "$out/index.html" || ! -s "$out/index.pck" || ! -s "$out/index.wasm" ]] ||
      ! rg -q '\[ DONE \] savepack' "$out/export.log"; then
      echo "Web export failed with exit $export_status; see $out/export.log" >&2
      exit 1
    fi
    echo 'Godot aborted after completed savepack; exported files are present.'
  fi
  if rg -n 'SCRIPT ERROR|ERROR:|Storing File: res://addons/(terrain_3d|effekseer)' "$out/export.log"; then
    echo 'Web export logged an error or packed a blocked addon' >&2
    exit 1
  fi
fi
xvfb-run -a node "$repo/tools/w48_web_check.cjs" "$out" "$repo/docs/w48/web"
