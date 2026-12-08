#!/usr/bin/env bash
set -euo pipefail

base="${1:-http://localhost:1135}"
cookie="$(mktemp)"
trap 'rm -f "$cookie"' EXIT
user="ci_$(date +%s)_$RANDOM"
password="test-password-$RANDOM"
message="unique-message-$user"

status() {
    local expected="$1"
    shift
    local actual
    actual="$(curl -sS -o /dev/null -w '%{http_code}' "$@")"
    if [ "$actual" != "$expected" ]; then
        echo "Expected HTTP $expected, got $actual" >&2
        exit 1
    fi
}

status 200 "$base/"
status 200 "$base/login"
status 200 "$base/create_account"
status 200 "$base/search"
status 302 "$base/create_message"

status 400 --data-urlencode "login_name=$user" \
    --data-urlencode "password=$password" \
    --data-urlencode "password_confirm=different" \
    "$base/create_account"

status 302 -c "$cookie" \
    --data-urlencode "login_name=$user" \
    --data-urlencode "password=$password" \
    --data-urlencode "password_confirm=$password" \
    "$base/create_account"

status 409 --data-urlencode "login_name=$user" \
    --data-urlencode "password=$password" \
    --data-urlencode "password_confirm=$password" \
    "$base/create_account"

status 401 --data-urlencode "login_name=$user" \
    --data-urlencode "password=incorrect" "$base/login"

status 302 -b "$cookie" \
    --data-urlencode "body=$message" "$base/create_message"

curl -fsS "$base/" | grep -Fq "$message"
curl -fsS -G --data-urlencode "q=$message" "$base/search" |
    grep -Fq '<mark>'

status 302 -b "$cookie" -c "$cookie" "$base/logout"
echo "Route smoke test passed."
