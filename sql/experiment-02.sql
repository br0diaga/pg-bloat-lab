\set ON_ERROR_STOP on

SELECT to_char(clock_timestamp(), '"btree_"YYYYMMDD_HH24MISS_US') AS run_schema
\gset

BEGIN ISOLATION LEVEL REPEATABLE READ;

DO $$
BEGIN
    IF (SELECT count(*) FROM public.events) <> 100000 OR EXISTS (
        SELECT FROM public.events
        WHERE event_key NOT BETWEEN 2 AND 200000 OR event_key % 2 <> 0
    ) THEN
        RAISE EXCEPTION 'Expected the original events dataset with 100000 even keys';
    END IF;
END
$$;

CREATE SCHEMA :"run_schema";
INSERT INTO public.experiment_runs
SELECT oid, nspname FROM pg_namespace WHERE nspname = :'run_schema';
CREATE TABLE :"run_schema".events (LIKE public.events)
    WITH (autovacuum_enabled = false);

INSERT INTO :"run_schema".events (event_key, payload)
SELECT event_key, payload FROM public.events ORDER BY event_key;

CREATE UNIQUE INDEX events_event_key_idx
    ON :"run_schema".events USING btree (event_key);

COMMIT;

CREATE TEMP VIEW btree_snapshot AS
SELECT
    statement_timestamp() AS measured_at,
    current_setting('server_version') AS pg_version,
    :'run_schema'::text AS run_schema,
    (SELECT count(*) FROM :"run_schema".events) AS live_rows,
    pg_relation_size(format('%I.events', :'run_schema')::regclass) AS heap_bytes,
    idx.index_size AS index_bytes,
    idx.tree_level,
    idx.leaf_pages,
    idx.avg_leaf_density,
    idx.leaf_fragmentation
FROM pgstatindex(format('%I.events_event_key_idx', :'run_schema')::regclass) AS idx;

CREATE TEMP TABLE experiment_results AS
SELECT 1 AS phase_order, 'baseline'::text AS phase, s.*, NULL::numeric AS reindex_ms
FROM btree_snapshot AS s;

-- Insert odd keys throughout the existing range in a repeatable, scattered order.
INSERT INTO :"run_schema".events (event_key, payload)
SELECT 2 * i - 1, repeat(md5((2 * i - 1)::text), 10)
FROM generate_series(1, 100000) AS g(i)
WHERE i % 10 BETWEEN 0 AND 2
ORDER BY (i * 7919) % 100000;

INSERT INTO experiment_results
SELECT 2, 'after_insert', s.*, NULL::numeric FROM btree_snapshot AS s;

SELECT clock_timestamp()::text AS started_at
\gset

REINDEX INDEX CONCURRENTLY :"run_schema".events_event_key_idx;

SELECT round(1000 * extract(epoch FROM clock_timestamp() - :'started_at'::timestamptz), 3) AS reindex_ms
\gset

INSERT INTO experiment_results
SELECT 3, 'after_reindex', s.*, :reindex_ms::numeric FROM btree_snapshot AS s;

COPY (
    SELECT measured_at, pg_version, run_schema, phase, live_rows, heap_bytes,
           index_bytes, tree_level, leaf_pages, avg_leaf_density, leaf_fragmentation, reindex_ms
    FROM experiment_results
    ORDER BY phase_order
) TO STDOUT WITH (FORMAT csv, HEADER true);
