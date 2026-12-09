\set ON_ERROR_STOP on

BEGIN;
TRUNCATE search_words, suggestion_words;

INSERT INTO search_words (word, document_count)
SELECT word, ndoc
FROM ts_stat(
    'SELECT to_tsvector(''english'', coalesce(text, '''')) FROM tweets'
)
WHERE length(word) >= 3;

INSERT INTO suggestion_words (word, document_count)
SELECT word, document_count
FROM search_words
WHERE document_count >= 1000;

COMMIT;
