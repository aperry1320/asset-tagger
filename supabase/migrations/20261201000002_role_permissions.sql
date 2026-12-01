-- v2.2.0 role permissions (DB role value 'user' is kept; the app shows it as "Tech").
--   God   : everything, every site.
--   Admin : on sites they administer – team (assign/remove Techs), maintenance procedures
--           (per-asset checklist/interval + per-site type templates in sites.data.inspTpl), plus everything a Tech can do.
--   Tech  : on assigned sites – maintenance (inspections, sign-off, filters/belts replaced) and an append-only notes log.
-- Asset rows still sync as one JSON record (offline queue unchanged). A BEFORE UPDATE trigger merges the incoming
-- record into the stored one and keeps only the fields the writer's level may change, so it can't be bypassed via the API.

create or replace function private.site_level(sid text) returns int
language sql stable security definer set search_path = '' as
$$ select case when private.is_god() then 2
              when private.can_admin_site(sid) then 1
              when exists (select 1 from public.site_members sm where sm.site_id = sid and sm.user_id = (select auth.uid())) then 0
              else -1 end $$;

create or replace function private.jarr(j jsonb) returns jsonb
language sql immutable set search_path = '' as
$$ select case when jsonb_typeof(j) = 'array' then j else '[]'::jsonb end $$;

/* Merge a client's asset JSON (n) into the stored one (o) for a writer at level lvl (0 tech, 1 admin, 2 god).
   - inspections[] and noteLog[] are merged by id for everyone (concurrent work from several phones is kept);
     deletions travel as ids in deletedIds[] and only count when the writer may delete that entry.
   - Tech: may add/edit inspections that aren't complete; on a completed one only deficiency "resolved" dates change.
   - Notes: anyone on the site adds (author forced to the writer); only the author or God edits/deletes.
   - Below God: everything else comes from the stored record, except filters/belts maintenance fields
     (lastReplaced/dueManual/replacedProof per existing part id) and, for Admins, the per-asset procedure
     (inspExtra, inspFreq, inspOwn). */
create or replace function private.merge_asset_data(o jsonb, n jsonb, lvl int, uid uuid, uname text) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  oi jsonb; ni jsonb; onl jsonb; nnl jsonb; t text[]; k text; x jsonb; y jsonb;
  insp jsonb := '[]'::jsonb; notes jsonb := '[]'::jsonb; parts jsonb; res jsonb;
begin
  o := coalesce(o, '{}'::jsonb); n := coalesce(n, '{}'::jsonb);
  oi := private.jarr(o->'inspections'); ni := private.jarr(n->'inspections');
  onl := private.jarr(o->'noteLog'); nnl := private.jarr(n->'noteLog');
  select coalesce(array_agg(v), '{}') into t from jsonb_array_elements_text(private.jarr(o->'deletedIds')) v;
  for k in select jsonb_array_elements_text(private.jarr(n->'deletedIds')) loop
    if k = any(t) then continue; end if;
    x := (select e from jsonb_array_elements(oi) e where e->>'id' = k limit 1);
    y := (select e from jsonb_array_elements(onl) e where e->>'id' = k limit 1);
    if lvl >= 2
       or (x is not null and (lvl >= 1 or coalesce(x->>'status', '') <> 'complete'))
       or (y is not null and y->>'byId' = uid::text)
       or (x is null and y is null) then
      t := t || k;
    end if;
  end loop;

  -- inspections
  for x in select e from jsonb_array_elements(oi) e loop
    k := x->>'id'; if k = any(t) then continue; end if;
    y := (select e from jsonb_array_elements(ni) e where e->>'id' = k limit 1);
    if y is not null then
      if lvl = 0 and x->>'status' = 'complete' then
        x := jsonb_set(x, '{items}', (select coalesce(jsonb_agg(case when yi is null then oit else oit || jsonb_build_object('resolvedAt', coalesce(yi->'resolvedAt', '""'::jsonb)) end order by ord), '[]'::jsonb)
          from jsonb_array_elements(private.jarr(x->'items')) with ordinality as q(oit, ord)
          left join lateral (select e2 as yi from jsonb_array_elements(private.jarr(y->'items')) e2 where e2->>'id' = oit->>'id' limit 1) z on true));
      elsif coalesce(y->>'updatedAt', '') >= coalesce(x->>'updatedAt', '') then
        x := y;
      end if;
    end if;
    insp := insp || jsonb_build_array(x);
  end loop;
  for y in select e from jsonb_array_elements(ni) e loop
    k := y->>'id';
    if k is null or k = any(t) or exists (select 1 from jsonb_array_elements(oi) e where e->>'id' = k) then continue; end if;
    insp := insp || jsonb_build_array(y);
  end loop;

  -- notes log
  for x in select e from jsonb_array_elements(onl) e loop
    k := x->>'id'; if k = any(t) then continue; end if;
    y := (select e from jsonb_array_elements(nnl) e where e->>'id' = k limit 1);
    if y is not null and (lvl >= 2 or x->>'byId' = uid::text) then
      x := y || jsonb_build_object('byId', x->'byId', 'by', x->'by', 'at', x->'at');
    end if;
    notes := notes || jsonb_build_array(x);
  end loop;
  for y in select e from jsonb_array_elements(nnl) e loop
    k := y->>'id';
    if k is null or k = any(t) or exists (select 1 from jsonb_array_elements(onl) e where e->>'id' = k) then continue; end if;
    if lvl < 2 or coalesce(y->>'byId', '') = '' then
      y := y || jsonb_build_object('byId', uid::text, 'by', coalesce(uname, ''));
    end if;
    notes := notes || jsonb_build_array(y);
  end loop;

  if lvl >= 2 then
    res := n;
  else
    select coalesce(jsonb_agg(case when np is not null and coalesce(np->>'lastReplaced', '') >= coalesce(op->>'lastReplaced', '')
             then op || jsonb_build_object('lastReplaced', coalesce(np->'lastReplaced', '""'::jsonb), 'dueManual', coalesce(np->'dueManual', '""'::jsonb),
                                           'replacedProof', coalesce(np->'replacedProof', 'null'::jsonb))
             else op end order by ord), '[]'::jsonb)
      into parts
      from jsonb_array_elements(private.jarr(o->'parts')) with ordinality as q(op, ord)
      left join lateral (select e as np from jsonb_array_elements(private.jarr(n->'parts')) e where e->>'id' = op->>'id' limit 1) z on true;
    res := o || jsonb_build_object('parts', parts, 'updatedAt', coalesce(n->'updatedAt', o->'updatedAt', 'null'::jsonb));
    if lvl >= 1 then
      foreach k in array array['inspExtra', 'inspFreq', 'inspOwn'] loop
        if n ? k then res := res || jsonb_build_object(k, n->k); else res := res - k; end if;
      end loop;
    end if;
  end if;
  return res || jsonb_build_object('inspections', insp, 'noteLog', notes, 'deletedIds', to_jsonb(t));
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
  new.updated_by := uid;
  return new;
end $$;
drop trigger if exists guard_asset on public.assets;
create trigger guard_asset before update on public.assets for each row execute function private.guard_asset_write();

-- Photo objects: nameplate photos (photos row without insp_id) can only be replaced/removed by God.
create or replace function private.photo_obj_editable(obj text) returns boolean
language sql stable security definer set search_path = '' as
$$ select private.is_god()
       or not exists (select 1 from public.photos p where p.storage_path = obj and p.insp_id is null) $$;

grant execute on all functions in schema private to authenticated;

-- ---------- policies ----------
drop policy if exists assets_insert on public.assets;
create policy assets_insert on public.assets for insert to authenticated with check (private.is_god());
drop policy if exists assets_delete on public.assets;
create policy assets_delete on public.assets for delete to authenticated using (private.is_god());

drop policy if exists sites_delete on public.sites;
create policy sites_delete on public.sites for delete to authenticated using (private.is_god());

drop policy if exists tpl_insert on public.checklist_templates;
drop policy if exists tpl_update on public.checklist_templates;
drop policy if exists tpl_delete on public.checklist_templates;
create policy tpl_insert on public.checklist_templates for insert to authenticated with check (private.is_god());
create policy tpl_update on public.checklist_templates for update to authenticated using (private.is_god()) with check (private.is_god());
create policy tpl_delete on public.checklist_templates for delete to authenticated using (private.is_god());

drop policy if exists photos_insert on public.photos;
drop policy if exists photos_update on public.photos;
drop policy if exists photos_delete on public.photos;
create policy photos_insert on public.photos for insert to authenticated
  with check (private.can_access_site(site_id) and (insp_id is not null or private.is_god()));
create policy photos_update on public.photos for update to authenticated
  using (private.can_access_site(site_id) and (insp_id is not null or private.is_god()))
  with check (private.can_access_site(site_id) and (insp_id is not null or private.is_god()));
create policy photos_delete on public.photos for delete to authenticated
  using (private.can_access_site(site_id) and (insp_id is not null or private.is_god()));

drop policy if exists photos_obj_update on storage.objects;
drop policy if exists photos_obj_delete on storage.objects;
create policy photos_obj_update on storage.objects for update to authenticated
  using (bucket_id = 'photos' and private.can_access_site((storage.foldername(name))[1]) and private.photo_obj_editable(name))
  with check (bucket_id = 'photos' and private.can_access_site((storage.foldername(name))[1]) and private.photo_obj_editable(name));
create policy photos_obj_delete on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and private.can_access_site((storage.foldername(name))[1]) and private.photo_obj_editable(name));
