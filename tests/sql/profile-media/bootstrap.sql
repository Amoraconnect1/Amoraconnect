\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

-- Minimal Supabase Storage catalog fixture for this isolated migration test.
CREATE SCHEMA IF NOT EXISTS storage;
CREATE TABLE IF NOT EXISTS storage.buckets (
  id text PRIMARY KEY,
  name text NOT NULL,
  public boolean NOT NULL DEFAULT false,
  file_size_limit bigint,
  allowed_mime_types text[]
);
CREATE TABLE IF NOT EXISTS storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text REFERENCES storage.buckets(id),
  name text NOT NULL
);
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA storage TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO authenticated;
CREATE OR REPLACE FUNCTION storage.foldername(p_name text)
RETURNS text[]
LANGUAGE sql IMMUTABLE
AS $fn$
  SELECT CASE WHEN position('/' in p_name) > 0
    THEN ARRAY[split_part(p_name,'/',1)]
    ELSE ARRAY[]::text[]
  END
$fn$;

UPDATE public.profiles SET visibility='private',is_discoverable=false WHERE id='00000000-0000-0000-0000-000000000001';
UPDATE public.profiles SET visibility='members',is_discoverable=true WHERE id='00000000-0000-0000-0000-000000000002';
