INSERT INTO public.events (event_key, payload)
SELECT i * 2, rpad('alert_control_', 320, 'x')
FROM generate_series(100001, 120000) AS g(i);
ANALYZE public.events;
