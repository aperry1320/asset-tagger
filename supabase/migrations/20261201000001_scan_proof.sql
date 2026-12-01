-- v2.1.0: QR-scan proof for maintenance sign-off.
-- The app stores proof inside assets.data (inspections[].scanVerified/scanAt/scanBy/scanById/scanMethod and
-- parts[].replacedProof{...}); these columns are the query-friendly copies kept by the existing trigger.
-- RLS: no policy changes; the reporting tables keep their existing site-scoped policies.
alter table public.inspections
  add column if not exists scan_verified boolean not null default false,
  add column if not exists scan_at timestamptz,
  add column if not exists scan_by text,
  add column if not exists scan_by_id uuid,
  add column if not exists scan_method text;
alter table public.parts
  add column if not exists last_scan_verified boolean not null default false,
  add column if not exists last_scan_at timestamptz,
  add column if not exists last_scan_by text,
  add column if not exists last_scan_by_id uuid;

create or replace function private.safe_ts(t text) returns timestamptz
language plpgsql immutable set search_path = '' as $$
begin
  if t ~ '^\d{4}-\d{2}-\d{2}' then return t::timestamptz; end if; return null;
exception when others then return null; end $$;

create or replace function private.safe_uuid(t text) returns uuid
language plpgsql immutable set search_path = '' as $$
begin
  if t ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return t::uuid; end if; return null;
exception when others then return null; end $$;

create or replace function private.sync_asset_children() returns trigger
language plpgsql security definer set search_path = '' as $$
declare p jsonb; i jsonb; it jsonb; n int; pr jsonb;
begin
  delete from public.parts where asset_id = new.id;
  delete from public.inspections where asset_id = new.id;
  for p in select * from jsonb_array_elements(case when jsonb_typeof(new.data->'parts') = 'array' then new.data->'parts' else '[]' end) loop
    pr := case when jsonb_typeof(p->'replacedProof') = 'object' then p->'replacedProof' else '{}'::jsonb end;
    insert into public.parts (id, asset_id, site_id, kind, size, qty, freq_months, last_replaced, due_manual, notes,
                              last_scan_verified, last_scan_at, last_scan_by, last_scan_by_id)
    values (coalesce(p->>'id', gen_random_uuid()::text), new.id, new.site_id, p->>'kind', p->>'size',
            case when (p->>'qty') ~ '^\d+$' then (p->>'qty')::int end,
            case when (p->>'freq') ~ '^\d+$' then (p->>'freq')::int end,
            private.safe_date(p->>'lastReplaced'), private.safe_date(p->>'dueManual'), p->>'notes',
            coalesce(pr->>'scanVerified' = 'true', false), private.safe_ts(pr->>'scanAt'), nullif(pr->>'scanBy', ''), private.safe_uuid(pr->>'scanById'))
    on conflict do nothing;
  end loop;
  for i in select * from jsonb_array_elements(case when jsonb_typeof(new.data->'inspections') = 'array' then new.data->'inspections' else '[]' end) loop
    insert into public.inspections (id, asset_id, site_id, date, inspector, status, notes, completed_at, data,
                                    scan_verified, scan_at, scan_by, scan_by_id, scan_method)
    values (coalesce(i->>'id', gen_random_uuid()::text), new.id, new.site_id, private.safe_date(i->>'date'), i->>'inspector', i->>'status', i->>'notes',
            case when (i->>'completedAt') ~ '^\d{4}-' then (i->>'completedAt')::timestamptz end, i - 'items',
            coalesce(i->>'scanVerified' = 'true', false), private.safe_ts(i->>'scanAt'), nullif(i->>'scanBy', ''), private.safe_uuid(i->>'scanById'), nullif(i->>'scanMethod', ''))
    on conflict do nothing;
    n := 0;
    for it in select * from jsonb_array_elements(case when jsonb_typeof(i->'items') = 'array' then i->'items' else '[]' end) loop
      n := n + 1;
      insert into public.inspection_items (asset_id, inspection_id, id, site_id, position, text, required, unit, result, value, note, resolved_at)
      values (new.id, i->>'id', coalesce(it->>'id', n::text), new.site_id, n, it->>'text', coalesce((it->>'required')::boolean, true), it->>'unit',
              it->>'result', it->>'value', it->>'note', it->>'resolvedAt')
      on conflict do nothing;
    end loop;
  end loop;
  return new;
end $$;

grant execute on function private.safe_ts(text), private.safe_uuid(text) to authenticated;
