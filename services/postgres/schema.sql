CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION IF NOT EXISTS rum;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

\set ON_ERROR_STOP on

BEGIN;

CREATE TABLE users (
    id_users BIGINT PRIMARY KEY,
    created_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ,
    urls TEXT,
    friends_count INTEGER,
    listed_count INTEGER,
    favourites_count INTEGER,
    statuses_count INTEGER,
    protected BOOLEAN,
    verified BOOLEAN,
    screen_name TEXT,
    name TEXT,
    location TEXT,
    description TEXT,
    withheld_in_countries VARCHAR(2)[]
);

CREATE TABLE tweets (
    id_tweets BIGINT PRIMARY KEY,
    id_users BIGINT,
    created_at TIMESTAMPTZ,
    in_reply_to_status_id BIGINT,
    in_reply_to_user_id BIGINT,
    quoted_status_id BIGINT,
    retweet_count SMALLINT,
    favorite_count SMALLINT,
    quote_count SMALLINT,
    withheld_copyright BOOLEAN,
    withheld_in_countries VARCHAR(2)[],
    source TEXT,
    text TEXT,
    country_code VARCHAR(2),
    state_code VARCHAR(2),
    lang TEXT,
    place_name TEXT,
    geo geometry
);

CREATE TABLE credentials (
    id_users BIGINT PRIMARY KEY,
    login_name TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL
);

CREATE SEQUENCE final_user_id_seq AS BIGINT;
CREATE SEQUENCE final_tweet_id_seq AS BIGINT;

-- route /: newest 20 messages
CREATE INDEX tweets_newest_idx ON tweets (created_at DESC NULLS LAST, id_tweets DESC);

-- route /search: ranked full text search
CREATE INDEX tweets_text_english_rum_idx ON tweets
    USING rum (to_tsvector('english', coalesce(text, '')) rum_tsvector_ops);

-- route /search: spelling suggestions
CREATE TABLE search_words (
    word TEXT PRIMARY KEY,
    document_count INTEGER NOT NULL CHECK (document_count >= 0)
);

CREATE TABLE suggestion_words (
    word TEXT PRIMARY KEY,
    document_count INTEGER NOT NULL CHECK (document_count >= 1000)
);
CREATE INDEX suggestion_words_trgm_idx
    ON suggestion_words USING gin (word gin_trgm_ops);

CREATE TABLE load_runs (
    id_load_runs BIGSERIAL PRIMARY KEY,
    archive_name TEXT NOT NULL,
    completed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    tweets_loaded INTEGER NOT NULL CHECK (tweets_loaded >= 0)
);

COMMIT;
