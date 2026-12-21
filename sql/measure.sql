SELECT
    statement_timestamp() AS measured_at,
    current_setting('server_version') AS pg_version,
    heap.tuple_count AS live_rows,
    heap.table_len AS heap_bytes,
    heap.dead_tuple_count AS dead_rows,
    heap.dead_tuple_percent AS dead_percent,
    heap.free_percent,
    stats.n_dead_tup AS estimated_dead_rows,
    stats.last_autovacuum,
    idx.index_size AS index_bytes,
    idx.leaf_pages,
    idx.avg_leaf_density,
    idx.leaf_fragmentation
FROM pgstattuple('public.events'::regclass) AS heap
CROSS JOIN pgstatindex('public.events_event_key_idx'::regclass) AS idx
JOIN pg_stat_user_tables AS stats ON stats.relid = 'public.events'::regclass;
