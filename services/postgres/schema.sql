CREATE EXTENSION IF NOT EXISTS postgis;
CREATE EXTENSION rum;
CREATE EXTENSION pg_trgm;

\set ON_ERROR_STOP on

BEGIN;

/*
 * Users may be partially hydrated with only a name/screen_name 
 * if they are first encountered during a quote/reply/mention 
 * inside of a tweet someone else's tweet.
 */
CREATE TABLE users (
    id_users BIGINT,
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

/*
 * Tweets may be entered in hydrated or unhydrated form.
 */
CREATE TABLE tweets (
    id_tweets BIGINT,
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

CREATE TABLE tweet_urls (
    id_tweets BIGINT,
    urls TEXT
);


CREATE TABLE tweet_mentions (
    id_tweets BIGINT,
    id_users BIGINT
);

CREATE TABLE tweet_tags (
    id_tweets BIGINT,
    tag TEXT
);
COMMENT ON TABLE tweet_tags IS 'This table links both hashtags and cashtags';


CREATE TABLE tweet_media (
    id_tweets BIGINT,
    urls TEXT,
    type TEXT
);

/*
 * Precomputes the total number of occurrences for each hashtag
 */
CREATE MATERIALIZED VIEW tweet_tags_total AS (
    SELECT 
        row_number() over (order by count(*) desc) AS row,
        tag, 
        count(*) AS total
    FROM tweet_tags
    GROUP BY tag
    ORDER BY total DESC
);

/*
 * Precomputes the number of hashtags that co-occur with each other
 */
CREATE MATERIALIZED VIEW tweet_tags_cooccurrence AS (
    SELECT 
        t1.tag AS tag1,
        t2.tag AS tag2,
        count(*) AS total
    FROM tweet_tags t1
    INNER JOIN tweet_tags t2 ON t1.id_tweets = t2.id_tweets
    GROUP BY t1.tag, t2.tag
    ORDER BY total DESC
);

CREATE SEQUENCE final_user_id_seq AS BIGINT;
CREATE SEQUENCE final_tweet_id_seq AS BIGINT;

CREATE TABLE credentials (
    id_users BIGINT PRIMARY KEY,
    login_name TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL
);
CREATE INDEX users_id_users_updated_idx ON users (id_users, updated_at DESC NULLS LAST);
CREATE INDEX tweets_newest_idx ON tweets (created_at DESC NULLS LAST, id_tweets DESC);

CREATE INDEX tweets_text_english_rum_idx ON tweets USING rum (to_tsvector('english', coalesce(text, '')) rum_tsvector_ops);

CREATE TABLE search_words (
    word TEXT PRIMARY KEY,
    document_count INTEGER NOT NULL CHECK (document_count >= 0)
);
CREATE INDEX search_words_trgm_idx ON search_words USING gin (word gin_trgm_ops);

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
CREATE INDEX load_runs_archive_idx ON load_runs (archive_name);

COMMIT;
