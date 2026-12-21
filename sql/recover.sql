-- Only restore the exact synthetic fixture, including the optional control batch.
BEGIN;
LOCK TABLE public.events IN SHARE ROW EXCLUSIVE MODE NOWAIT;
DO $$
BEGIN
    IF (SELECT count(*) FROM public.events WHERE event_key BETWEEN 2 AND 200000
        AND event_key % 2 = 0 AND payload = repeat(md5((event_key / 2)::text), 10)) <> 100000
       OR (SELECT count(*) FROM public.events) NOT IN (100000,120000)
       OR EXISTS (SELECT FROM public.events WHERE event_key NOT BETWEEN 2 AND 200000
           AND NOT (event_key BETWEEN 200002 AND 240000 AND event_key % 2 = 0
                    AND payload = rpad('alert_control_', 320, 'x')))
       OR EXISTS (SELECT FROM pg_class WHERE oid = 'public.events'::regclass
           AND reloptions IS NOT NULL AND reloptions <> ARRAY['autovacuum_enabled=false'])
    THEN
        RAISE EXCEPTION 'Unexpected dataset or storage options, recovery cancelled';
    END IF;
END
$$;
DELETE FROM public.events WHERE event_key BETWEEN 200002 AND 240000
    AND event_key % 2 = 0 AND payload = rpad('alert_control_', 320, 'x');
ALTER TABLE public.events RESET (autovacuum_enabled);
COMMIT;
VACUUM (ANALYZE) public.events;
