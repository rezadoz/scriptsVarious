#!/usr/bin/env bash
#
# firefox-import.sh
# Restore Firefox user data from an archive created by firefox-export.sh.
#
# Usage:
#   ./firefox-import.sh <backup.tar.gz>
#
# By default, the import refuses to overwrite an existing Firefox profile
# directory. Use --force to replace it (the existing directory is moved
# aside to <dir>.bak-<timestamp> first).

set -euo pipefail

# ---- config ----------------------------------------------------------------

FIREFOX_DIR="${HOME}/.mozilla/firefox"
SNAP_FIREFOX_DIR="${HOME}/snap/firefox/common/.mozilla/firefox"
FLATPAK_FIREFOX_DIR="${HOME}/.var/app/org.mozilla.firefox/.mozilla/firefox"

FORCE=0
ARCHIVE=""

# ---- helpers ---------------------------------------------------------------

log()  { printf '[*] %s\n' "$*"; }
warn() { printf '[!] %s\n' "$*" >&2; }
die()  { printf '[x] %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<EOF
Usage: $0 [--force] <backup.tar.gz>

  --force   Replace existing Firefox profile directories. The previous
            contents are renamed to <dir>.bak-<timestamp> instead of
            being deleted.
EOF
    exit 1
}

# Parse arguments.
while [[ $# -gt 0 ]]; do
    case "$1" in
        --force) FORCE=1; shift ;;
        -h|--help) usage ;;
        -*)      die "Unknown option: $1" ;;
        *)
            [[ -z "$ARCHIVE" ]] || die "Multiple archives specified."
            ARCHIVE="$1"
            shift
            ;;
    esac
done

[[ -n "$ARCHIVE" ]] || usage
[[ -f "$ARCHIVE" ]] || die "Archive not found: $ARCHIVE"

# Don't restore on top of a running Firefox: it will overwrite live
# databases and likely corrupt the profile.
check_firefox_running() {
    if pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-bin >/dev/null 2>&1; then
        die "Firefox is running. Close it before importing."
    fi
}

# ---- main ------------------------------------------------------------------

check_firefox_running

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

log "Extracting archive..."
tar -xzf "$ARCHIVE" -C "$TMPDIR"

STAGING="${TMPDIR}/firefox-backup"
[[ -d "$STAGING" ]] || die "Archive doesn't look like a firefox-backup (missing firefox-backup/ root)."

if [[ -f "${STAGING}/manifest.txt" ]]; then
    log "Manifest:"
    sed 's/^/    /' "${STAGING}/manifest.txt"
fi

# For each install type present in the archive, restore to the matching
# directory on this machine.
restore_one() {
    local label="$1" dest="$2"
    local src="${STAGING}/${label}"

    [[ -d "$src" ]] || return 0  # archive didn't include this install type

    log "Restoring '$label' profile to: $dest"

    if [[ -e "$dest" ]]; then
        if [[ "$FORCE" -ne 1 ]]; then
            die "Destination already exists: $dest (use --force to replace)"
        fi
        local bak="${dest}.bak-$(date +%Y%m%d-%H%M%S)"
        log "    Moving existing data aside to: $bak"
        mv "$dest" "$bak"
    fi

    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
}

restore_one standard "$FIREFOX_DIR"
restore_one snap     "$SNAP_FIREFOX_DIR"
restore_one flatpak  "$FLATPAK_FIREFOX_DIR"

log "Done. Launch Firefox to verify the restored profile."
log "If you moved between machines, you may be prompted to re-enter your"
log "primary password or re-authorise Firefox Sync."
