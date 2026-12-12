# CSCI143 Final Project

[![CI](https://github.com/Luis-Heredia-Vasquez/csci143-final-project-clean/actions/workflows/build.yml/badge.svg)](https://github.com/Luis-Heredia-Vasquez/csci143-final-project-clean/actions/workflows/build.yml)

A Flask application for browsing, posting, and searching tweets. It uses PostgreSQL for accounts and messages, RUM for ranked full-text search, and `pg_trgm` for spelling suggestions.

## Development

Configure `.env.dev` locally. The development database uses the existing `pg_normalized_batch` data directory from the Twitter indexes assignment.

    docker compose up -d --build
    curl -I http://localhost:1135/
    ./test.sh

The application runs on port **1135**. The development database already contains the large `users` and `tweets` tables; do not initialize its schema again.

## Fresh database and production

A new database automatically loads `services/postgres/schema.sql` on its first startup. The tweet archives and database data are not stored in GitHub. Use `load_data.sh` to import tweet ZIP files into the database selected by the Compose configuration. Populate `search_words` with `services/postgres/refresh_search_words.sql` to enable spelling suggestions.

Production uses `docker-compose.prod.yml` with PostgreSQL, Gunicorn, and Nginx. Configure `.env.prod` and `.env.prod.db` locally before starting it. Development and production both use port 1135, so stop the development web service before starting production:

    docker compose stop web
    docker compose -f docker-compose.prod.yml up -d --build

Do not use `down -v`: removing volumes can delete the database.
