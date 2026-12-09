-- v2.3.1 security hardening (security review, Dec 8 2026)
-- 1. People directory: an Admin now only sees people who share one of their sites (was: every non-God account in the
--    system, which would show one customer's staff to another customer's Admin). God still sees everyone; Techs keep
--    seeing their own team. New people are still added by email through the manage-users function.
-- 2. Table privileges: drop TRUNCATE / TRIGGER / REFERENCES for the API roles (TRUNCATE ignores row security), and the
--    INSERT/UPDATE grants that have no matching policy (profiles insert, site_admins / site_members update).
-- 3. Helper functions in the private schema: no EXECUTE for PUBLIC / anon (only signed-in users need them, for policies).
-- 4. QR sign-off proof: below God, a newly written or changed scan proof (inspections[] and parts[].replacedProof)
--    is always stamped with the writer's own account, so nobody can sign off in someone else's name via the API.

create or replace function private.can_see_profile(pid uuid, prole text) returns boolean
language sql stable security definer set search_path = '' as
$$ select pid = (select auth.uid()) or private.is_god()
     or exists (
       select 1
       from (select site_id from public.site_admins where user_id = (select auth.uid())
             union select site_id from public.site_members where user_id = (select auth.uid())) mine
       join (select site_id from public.site_admins where user_id = pid
             union select site_id from public.site_members where user_id = pid) theirs on theirs.site_id = mine.site_id) $$;

revoke truncate, trigger, references on all tables in schema public from anon, authenticated;
revoke insert on public.profiles from authenticated;
revoke update on public.site_admins, public.site_members from authenticated;
alter default privileges for role postgres in schema public revoke truncate, trigger, references on tables from anon, authenticated;

create or replace function private.stamp_scan_proof(o jsonb, n jsonb, uid uuid, uname text) returns jsonb
language plpgsql stable set search_path = '' as $$
declare x jsonb; ox jsonb; rp jsonb; orp jsonb; insp jsonb := '[]'::jsonb; parts jsonb := '[]'::jsonb;
begin
  for x in select e from jsonb_array_elements(private.jarr(n->'inspections')) e loop
    if coalesce(x->>'scanVerified', '') = 'true' and coalesce(x->>'scanById', '') <> uid::text then
      ox := (select e from jsonb_array_elements(private.jarr(o->'inspections')) e where e->>'id' = x->>'id' limit 1);
      if ox is null or ox->>'scanVerified' is distinct from x->>'scanVerified' or ox->>'scanAt' is distinct from x->>'scanAt'
         or ox->>'scanById' is distinct from x->>'scanById' then
        x := x || jsonb_build_object('scanById', uid::text, 'scanBy', coalesce(uname, ''));
      end if;
    end if;
    insp := insp || jsonb_build_array(x);
  end loop;
  for x in select e from jsonb_array_elements(private.jarr(n->'parts')) e loop
    rp := case when jsonb_typeof(x->'replacedProof') = 'object' then x->'replacedProof' end;
    if rp is not null and coalesce(rp->>'scanVerified', '') = 'true' and coalesce(rp->>'scanById', '') <> uid::text then
      orp := (select e->'replacedProof' from jsonb_array_elements(private.jarr(o->'parts')) e where e->>'id' = x->>'id' limit 1);
      if orp is null or jsonb_typeof(orp) <> 'object' or orp->>'scanAt' is distinct from rp->>'scanAt'
         or orp->>'scanById' is distinct from rp->>'scanById' or orp->>'date' is distinct from rp->>'date' then
        x := jsonb_set(x, '{replacedProof}', rp || jsonb_build_object('scanById', uid::text, 'scanBy', coalesce(uname, '')));
      end if;
    end if;
    parts := parts || jsonb_build_array(x);
  end loop;
  if n ? 'inspections' then n := n || jsonb_build_object('inspections', insp); end if;
  if n ? 'parts' then n := n || jsonb_build_object('parts', parts); end if;
  return n;
end $$;

create or replace function private.guard_asset_write() returns trigger
language plpgsql security definer set search_path = '' as $$
declare lvl int; uid uuid := (select auth.uid()); uname text;
begin
  if uid is null then return new; end if;           -- service role / SQL editor
  lvl := private.site_level(old.site_id);
  if lvl < 0 then raise exception 'You don''t have access to this site' using errcode = '42501'; end if;
  select coalesce(nullif(p.full_name, ''), p.email) into uname from public.profiles p where p.id = uid;
  if lvl < 2 then
    new.id := old.id; new.site_id := old.site_id; new.tag := old.tag; new.type := old.type; new.created_at := old.created_at;
  end if;
  new.data := private.merge_asset_data(old.data, new.data, lvl, uid, uname);
  if lvl < 2 then new.data := private.stamp_scan_proof(old.data, new.data, uid, uname); end if;
  new.updated_by := uid;
  return new;
end $$;

revoke execute on all functions in schema private from public, anon;
grant execute on all functions in schema private to authenticated;
grant execute on function private.handle_new_user() to supabase_auth_admin;
alter default privileges for role postgres in schema private revoke execute on functions from public;
