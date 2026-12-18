-- Deny-by-default privileges for new tables, routines, and sequences in public.
revoke all on schema public from public;
grant usage on schema public to anon, authenticated, service_role;

alter default privileges in schema public revoke all on tables from public, anon, authenticated;
alter default privileges in schema public revoke all on functions from public, anon, authenticated;
alter default privileges in schema public revoke all on sequences from public, anon, authenticated;

-- Internal schema for SECURITY DEFINER helpers and RLS utility functions.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
