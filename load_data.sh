#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -eq 0 ]; then
    echo "Usage: ./load_data.sh /path/to/geoTwitter*.zip [...]" >&2
    exit 2
fi

compose_file="${COMPOSE_FILE:-docker-compose.yml}"
db_service="${DB_SERVICE:-pg_normalized_batch}"
compose=(docker compose -f "$compose_file")

for archive in "$@"; do
    if [ ! -f "$archive" ]; then
        echo "Missing ZIP: $archive" >&2
        exit 2
    fi

    archive_dir="$(cd "$(dirname "$archive")" && pwd)"
    archive_name="$(basename "$archive")"

    "${compose[@]}" run --rm --no-deps \
        -v "$archive_dir:/tweet-input:ro" \
        web sh -c \
        'python -u load_tweets_batch.py --db "$DATABASE_URL" --inputs "/tweet-input/$1"' \
        sh "$archive_name"
done

"${compose[@]}" exec -T "$db_service" sh -c \
    'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "${POSTGRES_DB:-$POSTGRES_USER}" \
      -c "SELECT setval('\''final_user_id_seq'\'', (SELECT max(id_users) FROM users));" \
      -c "SELECT setval('\''final_tweet_id_seq'\'', (SELECT max(id_tweets) FROM tweets));"'
