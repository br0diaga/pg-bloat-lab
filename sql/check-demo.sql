DO $$
BEGIN
    IF (SELECT count(*) FROM public.events) <> 100000 OR EXISTS (
        SELECT FROM public.events
        WHERE event_key NOT BETWEEN 2 AND 200000 OR event_key % 2 <> 0
           OR payload <> repeat(md5((event_key / 2)::text), 10)
    ) OR (SELECT reloptions IS NOT NULL FROM pg_class WHERE oid='public.events'::regclass)
    THEN
        RAISE EXCEPTION 'Expected the original lab dataset and default table settings';
    END IF;
END
$$;
