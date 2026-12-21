\getenv metrics_password METRICS_PASSWORD
CREATE ROLE bloat_metrics LOGIN PASSWORD :'metrics_password';
GRANT CONNECT ON DATABASE bloat_lab TO bloat_metrics;
