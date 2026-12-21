-- Refuse unknown objects or dependencies. Never use CASCADE.
BEGIN;
SET LOCAL lock_timeout = '3s';
DO $$
DECLARE
    item record;
BEGIN
    FOR item IN SELECT r.schema_id, r.schema_name
        FROM public.experiment_runs r JOIN pg_namespace n
          ON n.oid = r.schema_id AND n.nspname = r.schema_name
        WHERE n.nspowner = current_user::regrole
          AND n.nspname ~ '^(heap|btree)_[0-9]{8}_[0-9]{6}_[0-9]{6}$'
    LOOP
        IF item.schema_name LIKE 'heap%' THEN
            EXECUTE format('DROP TABLE %I.control, %I.vacuum, %I.vacuum_full RESTRICT',
                           item.schema_name, item.schema_name, item.schema_name);
        ELSE
            EXECUTE format('DROP TABLE %I.events RESTRICT', item.schema_name);
        END IF;
        EXECUTE format('DROP SCHEMA %I RESTRICT', item.schema_name);
        DELETE FROM public.experiment_runs WHERE schema_id = item.schema_id;
    END LOOP;
END
$$;
COMMIT;
