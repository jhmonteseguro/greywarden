#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Restore a backup made by scripts/backup.sh: the database dump and, from the
# same timestamp, the uploaded files (attachments, logo, sign-in secrets key).
#
#   scripts/restore.sh <dir>/greywarden-YYYYMMDD-HHMMSS.sql.gz   (make restore FILE=...)
#   scripts/restore.sh --no-files <dump>    the database only
#   scripts/restore.sh --yes <dump>         do not ask first
#
# The files come from <dir>/attachments-YYYYMMDD-HHMMSS.tar.gz next to the dump
# and are extracted over storage/ (files not in the backup are left alone). A
# different storage/keys/mfa.key is kept as mfa.key.before-restore-<time>.
# ---------------------------------------------------------------------------
set -euo pipefail
cd "$(dirname "$0")/.."

FILES_TOO=1
YES=0
FILE=""
for arg in "$@"; do
    case "$arg" in
        -h|--help) sed -n '3,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --no-files) FILES_TOO=0 ;;
        --yes|-y) YES=1 ;;
        -*) echo "Unknown option: $arg (try --help)" >&2; exit 1 ;;
        *) [ -z "$FILE" ] || { echo "Only one dump can be restored at a time" >&2; exit 1; }; FILE="$arg" ;;
    esac
done
[ -n "$FILE" ] || { echo "Usage: scripts/restore.sh <dir>/greywarden-YYYYMMDD-HHMMSS.sql.gz (try --help)" >&2; exit 1; }
[ -f "$FILE" ] || { echo "No such file: $FILE" >&2; exit 1; }
gzip -t -- "$FILE" 2>/dev/null || { echo "Not a complete gzip file: $FILE" >&2; exit 1; }

command -v docker >/dev/null || { echo "docker is not installed" >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "Docker daemon is not running (sudo systemctl start docker)" >&2; exit 1; }
[ -f .env ] || { echo "No .env found (run scripts/up.sh first)" >&2; exit 1; }
set -a; source .env; set +a
DB="${DB_NAME:-greywarden}"

# The files archive written with this dump: same directory, same timestamp
ARCHIVE=""
if [ "$FILES_TOO" = 1 ]; then
    if [[ "$(basename -- "$FILE")" =~ -([0-9]{8}-[0-9]{6})\.sql\.gz$ ]]; then
        CANDIDATE="$(dirname -- "$FILE")/attachments-${BASH_REMATCH[1]}.tar.gz"
        [ -f "$CANDIDATE" ] && ARCHIVE="$CANDIDATE"
    fi
    if [ -n "$ARCHIVE" ]; then
        # Only the directories backup.sh writes, and no path that climbs out of them
        ENTRIES=$(tar -tzf "$ARCHIVE") || { echo "Cannot read $ARCHIVE" >&2; exit 1; }
        while IFS= read -r entry; do
            [ -z "$entry" ] && continue
            if [[ ! "$entry" =~ ^storage/(attachments|branding|keys)(/|$) ]] || [[ "$entry" == *..* ]]; then
                echo "Refusing $ARCHIVE: unexpected entry '$entry'" >&2
                exit 1
            fi
        done <<<"$ENTRIES"
    fi
fi

echo "This replaces the database '$DB' with $FILE"
if [ -n "$ARCHIVE" ]; then
    echo "and restores the uploaded files and the sign-in secrets key from $ARCHIVE."
elif [ "$FILES_TOO" = 1 ]; then
    echo "No files archive from the same backup was found: only the database is restored."
fi
if [ "$YES" = 0 ] && [ -t 0 ]; then
    read -r -p "Type 'yes' to continue: " answer
    [ "$answer" = yes ] || { echo "Nothing restored."; exit 1; }
fi

DC="docker compose"
if [ -z "$($DC ps --status running -q db)" ]; then
    echo "Starting the db container..."
    $DC up -d --wait db
fi

# Runs inside the db container with its own MARIADB_* env (no secrets on the host command line)
gunzip -c -- "$FILE" | $DC exec -T db sh -c 'mariadb -uroot -p"$MARIADB_ROOT_PASSWORD" "$MARIADB_DATABASE"'
echo "Database restored from $FILE"

if [ -n "$ARCHIVE" ]; then
    KEY=storage/keys/mfa.key
    if [ -f "$KEY" ] && tar -tzf "$ARCHIVE" | grep -qx "$KEY"; then
        if ! tar -xzOf "$ARCHIVE" "$KEY" | cmp -s - "$KEY"; then
            KEPT="$KEY.before-restore-$(date +%Y%m%d-%H%M%S)"
            cp -p -- "$KEY" "$KEPT"
            echo "The current sign-in secrets key differs from the backup's: kept as $KEPT"
        fi
    fi
    umask 077
    tar -xzf "$ARCHIVE" --no-same-owner
    echo "Files restored from $ARCHIVE"
fi

# Cached settings and counts belong to the old database
if [ -n "$($DC ps --status running -q php)" ]; then
    $DC exec -T php sh -c 'rm -rf runtime/cache/*'
fi
echo "Restore finished."
