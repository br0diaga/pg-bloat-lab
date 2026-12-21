BEGIN;

CREATE EXTENSION IF NOT EXISTS pgstattuple;

CREATE ROLE lab LOGIN;
GRANT CREATE ON DATABASE bloat_lab TO lab;
GRANT CREATE ON SCHEMA public TO lab;
GRANT EXECUTE ON FUNCTION pgstattuple(regclass), pgstatindex(regclass) TO lab;

SET LOCAL ROLE lab;
CREATE TABLE public.experiment_runs (
    schema_id oid PRIMARY KEY,
    schema_name name UNIQUE NOT NULL
);
CREATE TABLE public.events (
    event_key bigint NOT NULL,
    payload text NOT NULL
);

INSERT INTO public.events (event_key, payload)
SELECT i * 2, repeat(md5(i::text), 10)
FROM generate_series(1, 100000) AS g(i);

CREATE UNIQUE INDEX events_event_key_idx
    ON public.events USING btree (event_key);

ANALYZE public.events;

COMMIT;
