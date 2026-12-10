#!/usr/bin/env bash
# Odtwarza kopie do osobnej bazy i zachowuje poprzednia baze do rollbacku.
set -euo pipefail
umask 077

db_name=${DB_NAME:-d01i_tweakz}
key_file=${BACKUP_KEY_FILE:-/etc/d01i-tweakz/backup.key}
if [[ $(id -u) != 0 || $# != 1 ]]; then
  echo "Uzycie: sudo $0 BACKUP.sql[.gz[.enc]]" >&2
  exit 1
fi
dump=$1
[[ -r "$dump" && -f "$dump" ]] || { echo "Nie mozna odczytac kopii: $dump" >&2; exit 1; }
[[ "$db_name" =~ ^[a-z][a-z0-9_]{0,30}$ && "$db_name" != postgres && "$db_name" != template* ]] ||
  { echo "Nieprawidlowa nazwa bazy aplikacji" >&2; exit 1; }

if [[ -f "$dump.sha256" ]]; then
  read -r expected _ < "$dump.sha256"
  actual=$(sha256sum < "$dump")
  [[ "$expected" == "${actual%% *}" ]] || { echo "Kopia ma niepoprawna sume SHA-256" >&2; exit 1; }
fi

read_dump() {
  case "$dump" in
    *.gz.enc) openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass "file:$key_file" -in "$dump" | gzip -dc ;;
    *.gz) gzip -dc -- "$dump" ;;
    *) cat -- "$dump" ;;
  esac
}

psql_admin() {
  sudo -u postgres psql -X -v ON_ERROR_STOP=1 "$@"
}

exec 9>/run/lock/d01i-database-restore.lock
flock -n 9
stamp=$(date +%Y%m%d%H%M%S)
candidate="${db_name}_restore_${stamp}_$$"
previous="${db_name}_prev_${stamp}_$$"
switched=false
stopped=false
had_previous=false
candidate_created=false
cleanup() {
  if [[ "$switched" == false && "$candidate_created" == true ]]; then
    sudo -u postgres dropdb --if-exists "$candidate" || true
  fi
  if [[ "$stopped" == true ]]; then systemctl start d01i-backend || true; fi
}
trap cleanup EXIT

sudo -u postgres createdb --owner=d01i_app "$candidate"
candidate_created=true
read_dump | psql_admin -d "$candidate" --single-transaction --quiet --file=-
psql_admin -d "$candidate" -c 'SELECT id FROM licenses LIMIT 0; SELECT id FROM admins LIMIT 0;' >/dev/null

if [[ $(psql_admin -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname = '$db_name'") == 1 ]]; then
  had_previous=true
fi
systemctl stop d01i-backend
stopped=true
{
  if [[ "$had_previous" == true ]]; then
    printf 'ALTER DATABASE "%s" RENAME TO "%s";\n' "$db_name" "$previous"
  fi
  printf 'ALTER DATABASE "%s" RENAME TO "%s";\n' "$candidate" "$db_name"
} | psql_admin -d postgres --single-transaction --file=-
switched=true
stopped=false

if ! systemctl start d01i-backend; then
  echo "Blad startu backendu po przelaczeniu bazy." >&2
  if [[ "$had_previous" == true ]]; then
    echo "Poprzednia baza jest dostepna jako $previous." >&2
  fi
  exit 1
fi
echo "Backend uruchomiony na odtworzonej bazie $db_name."
if [[ "$had_previous" == true ]]; then echo "Zachowano poprzednia baze jako $previous."; fi
