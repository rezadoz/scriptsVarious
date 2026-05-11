#!/usr/bin/env bash
#
# firefox-export.sh
# Export all Firefox user data (profiles, bookmarks, history, passwords,
# extensions, preferences, etc.) into a single compressed archive.
#
# Usage:
#   ./firefox-export.sh [output_file]
#
# If no output file is given, a timestamped archive is created in the
# current directory.

set -euo pipefail

# ---- config ----------------------------------------------------------------

FIREFOX_DIR="${HOME}/.mozilla/firefox"
SNAP_FIREFOX_DIR="${HOME}/snap/firefox/common/.mozilla/firefox"
FLATPAK_FIREFOX_DIR="${HOME}/.var/app/org.mozilla.firefox/.mozilla/firefox"

TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
OUTPUT="${1:-firefox-backup-${TIMESTAMP}.tar.gz}"

# ---- helpers ---------------------------------------------------------------

log()  { printf '[*] %s\n' "$*"; }
warn() { printf '[!] %s\n' "$*" >&2; }
die()  { printf '[x] %s\n' "$*" >&2; exit 1; }

# Detect which Firefox installation(s) have data.
detect_firefox_dirs() {
    local found=()
    [[ -d "$FIREFOX_DIR"         ]] && found+=("$FIREFOX_DIR")
    [[ -d "$SNAP_FIREFOX_DIR"    ]] && found+=("$SNAP_FIREFOX_DIR")
    [[ -d "$FLATPAK_FIREFOX_DIR" ]] && found+=("$FLATPAK_FIREFOX_DIR")
    printf '%s\n' "${found[@]}"
}

# Warn (but don't fail) if Firefox appears to be running. Open profiles
# can have locked SQLite databases that produce inconsistent backups.
check_firefox_running() {
    if pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-bin >/dev/null 2>&1; then
        warn "Firefox appears to be running."
        warn "For a consistent backup, close Firefox before continuing."
        read -rp "    Continue anyway? [y/N] " reply
        [[ "$reply" =~ ^[Yy]$ ]] || die "Aborted by user."
    fi
}

# ---- main ------------------------------------------------------------------

mapfile -t firefox_dirs < <(detect_firefox_dirs)
[[ ${#firefox_dirs[@]} -gt 0 ]] || die "No Firefox data directories found."

check_firefox_running

log "Found Firefox data in:"
for d in "${firefox_dirs[@]}"; do
    log "    $d"
done

# Build the archive. We store each directory under a path that records
# its install type, so the import script can put it back in the right
# place even on a different machine.
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

STAGING="${TMPDIR}/firefox-backup"
mkdir -p "$STAGING"

for d in "${firefox_dirs[@]}"; do
    case "$d" in
        "$FIREFOX_DIR")         label="standard" ;;
        "$SNAP_FIREFOX_DIR")    label="snap" ;;
        "$FLATPAK_FIREFOX_DIR") label="flatpak" ;;
        *)                      label="other" ;;
    esac

    log "Staging $label profile data..."
    mkdir -p "${STAGING}/${label}"
    # -a preserves timestamps, perms, symlinks, etc.
    # Trailing /. copies contents (not the parent dir name).
    cp -a "${d}/." "${STAGING}/${label}/"
done

# Record some metadata so import can sanity-check the archive.
cat > "${STAGING}/manifest.txt" <<EOF
firefox-backup
created: $(date -Iseconds)
host: $(hostname)
user: $(id -un)
sources:
$(printf '  %s\n' "${firefox_dirs[@]}")
EOF

log "Creating archive: $OUTPUT"
tar -czf "$OUTPUT" -C "$TMPDIR" firefox-backup

SIZE="$(du -h "$OUTPUT" | cut -f1)"
log "Done. Archive size: $SIZE"
log "File: $(readlink -f "$OUTPUT")"
