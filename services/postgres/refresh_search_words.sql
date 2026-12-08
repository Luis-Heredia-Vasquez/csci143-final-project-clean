\set ON_ERROR_STOP on

BEGIN;
TRUNCATE search_words;

INSERT INTO search_words (word, document_count)
SELECT word, ndoc
FROM ts_stat(
    'SELECT to_tsvector(''english'', coalesce(text, '''')) FROM tweets'
)
WHERE length(word) >= 3;

COMMIT;
