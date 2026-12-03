#!/usr/bin/env bash
# Copy scheduled-refresh pipeline data from /tmp/gt-update into
# data/gt-update/ so it can be committed with the GitHub Pages site.
#
# Idempotent: re-running mirrors the current source snapshot.
# Does not invent /tmp/archive.json; the real archive is
# /tmp/gt-update/archive.json (override with GT_UPDATE_SRC).
set -euo pipefail

SRC="${GT_UPDATE_SRC:-/tmp/gt-update}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${GT_UPDATE_DEST:-$ROOT/data/gt-update}"

if [[ ! -d "$SRC" ]]; then
  echo "sync-pipeline-data: source directory not found: $SRC" >&2
  exit 1
fi

mkdir -p "$DEST"

should_skip() {
  local name="$1"
  case "$name" in
    __pycache__|*.err|*.py|*.py.*|email-*)
      return 0
      ;;
  esac
  return 1
}

# Copy current top-level json/txt data products, then drop leftovers
# so DEST stays a mirror of this run's included files.
copied=0
shopt -s nullglob
for path in "$SRC"/*.json "$SRC"/*.txt; do
  name="$(basename "$path")"
  if should_skip "$name"; then
    continue
  fi
  # Skip empty error-log leftovers that somehow used a .json/.txt suffix.
  if [[ ! -s "$path" && "$name" == *.err ]]; then
    continue
  fi
  cp -a "$path" "$DEST/$name"
  copied=$((copied + 1))
done

# Remove dest files that are no longer in the include set, or that match
# the exclusion list (scripts, email drafts, empty/error logs, caches).
shopt -s nullglob
for path in "$DEST"/*; do
  [[ -f "$path" ]] || continue
  name="$(basename "$path")"
  if should_skip "$name"; then
    rm -f "$path"
    continue
  fi
  case "$name" in
    *.json|*.txt) ;;
    *) rm -f "$path"; continue ;;
  esac
  if [[ ! -e "$SRC/$name" ]]; then
    rm -f "$path"
  fi
done

# Never leave working directories in the committed snapshot.
rm -rf "$DEST/__pycache__" "$DEST/articles"
rm -rf "$DEST"/articles-*

echo "sync-pipeline-data: $SRC -> $DEST"
echo "copied: $copied"

file_count=0
total_bytes=0
while IFS= read -r -d '' path; do
  file_count=$((file_count + 1))
  size=$(wc -c < "$path" | tr -d ' ')
  total_bytes=$((total_bytes + size))
  rel="${path#"$DEST"/}"
  printf '%s\t%s\n' "$size" "$rel"
done < <(find "$DEST" -type f -print0 | sort -z)

echo "files: $file_count"
echo "bytes: $total_bytes"
