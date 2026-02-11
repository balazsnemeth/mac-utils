#!/usr/bin/env bash
set -euo pipefail

# clean-downloads-dupes.sh
# On your Mac, in the Downloads folder, there are probably many file.pdf, file (1).pdf, file (2).pdf because accidently or some time later you download the same resource again.
# The purpose of this script is to move the dupes into the Bin, and I mean only the dupes which are the same as the original downloaded file was. First run of this script removed 179 files for me... 

# So, how it works?
# Moves macOS " (1)", " (2)"... duplicates to Trash if:
#  1) Name ends with " (n)" right before the extension
#  2) Original exists (same name without " (n)")
#  3) Duplicate size == original size

MODE="dry-run"
TARGET_DIR="${HOME}/Downloads"

usage() {
  cat <<'USAGE'
Usage:
  ./clean-downloads-dupes.sh [--dry-run|--run] [--path <folder>]

Options:
  --dry-run     List files that would be moved to Trash (default)
  --run         Move matched duplicates to Trash
  --path DIR    Folder to scan (default: ~/Downloads)
  -h, --help    Show help
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) MODE="dry-run"; shift ;;
    --run) MODE="run"; shift ;;
    --path)
      [[ $# -ge 2 ]] || { echo "Missing value for --path"; exit 2; }
      TARGET_DIR="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Unknown argument: $1"
      usage
      exit 2
      ;;
  esac
done

if [[ ! -d "$TARGET_DIR" ]]; then
  echo "Target folder does not exist: $TARGET_DIR"
  exit 1
fi

file_size_bytes() {
  # macOS stat
  stat -f%z -- "$1"
}

trash_file() {
  local file="$1"
  # Finder Trash (safe, reversible)
  osascript >/dev/null <<OSA
tell application "Finder"
  delete POSIX file "$(printf "%s" "$file" | sed 's/"/\\"/g')"
end tell
OSA
}

bytes_to_kb() {
  local bytes="$1"
  echo $(( bytes / 1024 ))
}

echo "Mode: $MODE"
echo "Scanning: $TARGET_DIR"
echo

removed_count=0
freed_bytes=0

# Regex:
#   ^(.+)\ \(([0-9]+)\)(\.[^./]+)$
# Examples:
#   "file (1).pdf" => base="file" ext=".pdf"
#   "balance sheet 2023_2024 (2).ods" => base="balance sheet 2023_2024" ext=".ods"
while IFS= read -r -d '' path; do
  name="$(basename "$path")"

  if [[ "$name" =~ ^(.+)\ \(([0-9]+)\)(\.[^./]+)$ ]]; then
    base="${BASH_REMATCH[1]}"
    ext="${BASH_REMATCH[3]}"

    original="${TARGET_DIR%/}/${base}${ext}"
    duplicate="$path"

    [[ -f "$original" ]] || continue

    orig_size="$(file_size_bytes "$original")"
    dup_size="$(file_size_bytes "$duplicate")"

    [[ "$orig_size" -eq "$dup_size" ]] || continue

    if [[ "$MODE" == "dry-run" ]]; then
      echo "Would trash: $duplicate"
      echo "  Original: $original"
      echo "  Size: ${dup_size} bytes"
      echo
    else
      echo "Trashing: $duplicate"
      trash_file "$duplicate"
    fi

    removed_count=$(( removed_count + 1 ))
    freed_bytes=$(( freed_bytes + dup_size ))
  fi
done < <(find "$TARGET_DIR" -maxdepth 1 -type f -print0)

freed_kb="$(bytes_to_kb "$freed_bytes")"

echo "Done."
echo "Files matched: $removed_count"
echo "Freed (approx): ${freed_kb} KB"
if [[ "$MODE" == "dry-run" ]]; then
  echo "Nothing was deleted. Run with --run to move them to Trash."
fi
