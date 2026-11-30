#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Tests for scripts/restore.sh against a fake docker (backup/docker): the dump
# goes into the database, the files archive from the same backup is extracted,
# a different sign-in secrets key is kept aside, archives with unexpected paths
# are refused, and --no-files / missing archives restore the database only.
# Runs a copy of the script in a throwaway checkout; nothing real is touched.
#
#   scripts/tests/restore-test.sh
# ---------------------------------------------------------------------------
set -uo pipefail
SRC="$(cd "$(dirname "$0")/../.." && pwd)"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
PROJ="$WORK/grey warden"
BK="$WORK/NAS share/backups"
mkdir -p "$PROJ/scripts" "$PROJ/storage/keys" "$BK"
cp "$SRC/scripts/restore.sh" "$PROJ/scripts/"
printf 'DB_NAME=greywarden\n' >"$PROJ/.env"
export PATH="$SRC/scripts/tests/backup:$PATH" FAKE_DOCKER_LOG="$WORK/calls"

PASSED=0; FAILED=0
pass() { PASSED=$((PASSED + 1)); }
failed() { FAILED=$((FAILED + 1)); echo "FAIL: $*"; }
run() { : >"$WORK/calls"; (cd "$WORK" && "$PROJ/scripts/restore.sh" "$@" </dev/null) >"$WORK/out" 2>&1; STATUS=$?; }
check() { if eval "$2"; then pass; else failed "$1"; sed 's/^/    /' "$WORK/out"; fi; }

# A backup as backup.sh writes it: dump + files archive with the same timestamp
STAMP=20261130-120000
DUMP="$BK/greywarden-$STAMP.sql.gz"
echo "RESTORE ME" | gzip >"$DUMP"
mkdir -p "$WORK/src/storage/attachments/ab" "$WORK/src/storage/branding" "$WORK/src/storage/keys"
echo evidence >"$WORK/src/storage/attachments/ab/file.pdf"
echo logo >"$WORK/src/storage/branding/logo.png"
echo backup-key >"$WORK/src/storage/keys/mfa.key"
(cd "$WORK/src" && tar -czf "$BK/attachments-$STAMP.tar.gz" storage/attachments storage/branding storage/keys)

# Database and files, with a different key in place
echo current-key >"$PROJ/storage/keys/mfa.key"
run "$DUMP"
check "full restore exits 0" '[ "$STATUS" = 0 ]'
check "dump piped into mariadb" 'grep -q "^QUERY RESTORE ME$" "$WORK/calls"'
check "attachment restored" '[ "$(cat "$PROJ/storage/attachments/ab/file.pdf" 2>/dev/null)" = evidence ]'
check "logo restored" '[ -f "$PROJ/storage/branding/logo.png" ]'
check "backup key restored" '[ "$(cat "$PROJ/storage/keys/mfa.key")" = backup-key ]'
check "old key kept aside" 'grep -qx current-key "$PROJ"/storage/keys/mfa.key.before-restore-* 2>/dev/null'
check "cache cleared" 'grep -q "rm -rf runtime/cache" "$WORK/calls"'
check "output names the archive" 'grep -qF "Files restored from $BK/attachments-$STAMP.tar.gz" "$WORK/out"'

# Same key: nothing kept aside
rm -f "$PROJ"/storage/keys/mfa.key.before-restore-*
run "$DUMP"
check "same key exits 0" '[ "$STATUS" = 0 ]'
check "same key not kept aside" '! ls "$PROJ"/storage/keys/mfa.key.before-restore-* >/dev/null 2>&1'

# --no-files: database only
rm -rf "$PROJ/storage/attachments"
run --no-files "$DUMP"
check "--no-files exits 0" '[ "$STATUS" = 0 ]'
check "--no-files restores the database" 'grep -q "^QUERY RESTORE ME$" "$WORK/calls"'
check "--no-files leaves files alone" '[ ! -e "$PROJ/storage/attachments" ]'

# No archive from the same backup: database only, and says so
OTHER="$BK/greywarden-20261130-130000.sql.gz"
echo "OTHER" | gzip >"$OTHER"
run "$OTHER"
check "no archive exits 0" '[ "$STATUS" = 0 ]'
check "no archive says database only" 'grep -q "only the database is restored" "$WORK/out"'
check "no archive restores the database" 'grep -q "^QUERY OTHER$" "$WORK/calls"'

# An archive with a path outside storage/ is refused before anything changes
EVIL_STAMP=20261130-140000
echo "EVIL" | gzip >"$BK/greywarden-$EVIL_STAMP.sql.gz"
mkdir -p "$WORK/evil/storage/attachments"
echo x >"$WORK/evil/storage/attachments/a"; echo x >"$WORK/evil/.env"
(cd "$WORK/evil" && tar -czf "$BK/attachments-$EVIL_STAMP.tar.gz" storage .env)
run "$BK/greywarden-$EVIL_STAMP.sql.gz"
check "unexpected path refused" '[ "$STATUS" != 0 ] && grep -q "unexpected entry" "$WORK/out"'
check "refused archive restores nothing" '! grep -q "^QUERY" "$WORK/calls"'

# Bad input
run
check "no file is a usage error" '[ "$STATUS" != 0 ] && grep -q Usage "$WORK/out"'
run "$BK/missing.sql.gz"
check "missing file refused" '[ "$STATUS" != 0 ] && grep -q "No such file" "$WORK/out"'
echo "not gzip" >"$BK/greywarden-20261130-150000.sql.gz"
run "$BK/greywarden-20261130-150000.sql.gz"
check "truncated dump refused" '[ "$STATUS" != 0 ] && ! grep -q "^QUERY" "$WORK/calls"'
run --bogus "$DUMP"
check "unknown option refused" '[ "$STATUS" != 0 ]'

echo "restore.sh: $PASSED passed, $FAILED failed"
[ "$FAILED" = 0 ]
