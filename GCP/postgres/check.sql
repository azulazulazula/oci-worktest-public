BEGIN;

DO $check$
BEGIN
  IF current_setting('server_version_num')::integer < 160000 THEN
    RAISE EXCEPTION 'Drupal 11 requires PostgreSQL 16 or later';
  END IF;
  IF current_setting('listen_addresses') <> 'localhost' THEN
    RAISE EXCEPTION 'PostgreSQL must listen on localhost';
  END IF;
END
$check$;

CREATE EXTENSION IF NOT EXISTS pg_trgm;
SELECT current_setting('server_version') AS postgresql_version,
       similarity('drupal', 'drupal') AS pg_trgm_check;

ROLLBACK;
