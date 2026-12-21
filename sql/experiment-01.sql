\set ON_ERROR_STOP on

SELECT to_char(clock_timestamp(), '"heap_"YYYYMMDD_HH24MISS_US') AS run_schema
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

CREATE TEMP TABLE scenarios (table_name text PRIMARY KEY);
INSERT INTO scenarios VALUES ('control'), ('vacuum'), ('vacuum_full');

SELECT format(
    'CREATE TABLE %I.%I (LIKE public.events) WITH (autovacuum_enabled = false)',
    :'run_schema', table_name
)
FROM scenarios ORDER BY table_name
\gexec

SELECT format(
    'INSERT INTO %I.%I (event_key, payload) SELECT event_key, payload FROM public.events ORDER BY event_key',
    :'run_schema', table_name
)
FROM scenarios ORDER BY table_name
\gexec

SELECT format('CREATE UNIQUE INDEX ON %I.%I (event_key)', :'run_schema', table_name)
FROM scenarios ORDER BY table_name
\gexec

COMMIT;

CREATE TEMP VIEW heap_snapshot AS
SELECT
    statement_timestamp() AS measured_at,
    current_setting('server_version') AS pg_version,
    :'run_schema'::text AS run_schema,
    s.table_name AS scenario,
    heap.tuple_count AS live_rows,
    heap.table_len AS heap_bytes,
    heap.dead_tuple_count AS dead_rows,
    heap.dead_tuple_percent AS dead_percent,
    heap.free_percent,
    pg_indexes_size(relation.oid) AS index_bytes
FROM scenarios AS s
CROSS JOIN LATERAL (
    SELECT format('%I.%I', :'run_schema', s.table_name)::regclass AS oid
) AS relation
CROSS JOIN LATERAL pgstattuple(relation.oid) AS heap;

CREATE TEMP TABLE experiment_results AS
SELECT 1 AS phase_order, 'baseline'::text AS phase, s.*, NULL::numeric AS maintenance_ms
FROM heap_snapshot AS s;

BEGIN;

-- Update 60% of the rows without changing the length of payload.
SELECT format(
    'UPDATE %I.%I SET payload = repeat(md5((event_key + 1)::text), 10) WHERE (event_key / 2) %% 10 BETWEEN 0 AND 5',
    :'run_schema', table_name
)
FROM scenarios ORDER BY table_name
\gexec

-- Delete a different 20%, spread throughout the original key range.
SELECT format(
    'DELETE FROM %I.%I WHERE (event_key / 2) %% 10 BETWEEN 6 AND 7',
    :'run_schema', table_name
)
FROM scenarios ORDER BY table_name
\gexec

COMMIT;

INSERT INTO experiment_results
SELECT 2, 'after_workload', s.*, NULL::numeric FROM heap_snapshot AS s;

SELECT clock_timestamp()::text AS started_at
\gset
VACUUM (TRUNCATE FALSE) :"run_schema"."vacuum";
SELECT round(1000 * extract(epoch FROM clock_timestamp() - :'started_at'::timestamptz), 3) AS vacuum_ms
\gset

SELECT clock_timestamp()::text AS started_at
\gset
VACUUM FULL :"run_schema".vacuum_full;
SELECT round(1000 * extract(epoch FROM clock_timestamp() - :'started_at'::timestamptz), 3) AS vacuum_full_ms
\gset

INSERT INTO experiment_results
SELECT 3, 'after_maintenance', s.*,
       CASE s.scenario
           WHEN 'vacuum' THEN :vacuum_ms::numeric
           WHEN 'vacuum_full' THEN :vacuum_full_ms::numeric
       END
FROM heap_snapshot AS s;

COPY (
    SELECT measured_at, pg_version, run_schema, scenario, phase,
           live_rows, heap_bytes, dead_rows, dead_percent, free_percent,
           index_bytes, maintenance_ms
    FROM experiment_results
    ORDER BY phase_order, scenario
) TO STDOUT WITH (FORMAT csv, HEADER true);
