-- 011: the owner's story idea (a short summary the AI builds the season around),
-- and limits for genre and setting now that both can be typed freely in the app.
-- Run once in the Supabase SQL Editor. Safe to run again.

alter table public.series add column if not exists premise text;

do $$ begin
  alter table public.series
    add constraint series_premise_len check (premise is null or char_length(premise) <= 500);
exception when duplicate_object then null; end $$;

-- The old 4-argument version is replaced by one with an optional story idea,
-- so app versions that do not send p_premise keep working.
drop function if exists public.create_series(text, text, text, jsonb);

create or replace function public.create_series(
  p_title text, p_genre text, p_setting text, p_characters jsonb,
  p_premise text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  sid uuid;
  n   int := jsonb_array_length(coalesce(p_characters, '[]'::jsonb));
  g   text := trim(coalesce(p_genre, ''));
  s   text := trim(coalesce(p_setting, ''));
  pr  text := nullif(trim(coalesce(p_premise, '')), '');
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if coalesce(trim(p_title), '') = '' then
    raise exception 'A series title is required';
  end if;
  if g = '' or char_length(g) > 40 then
    raise exception 'The genre must be 1 to 40 characters';
  end if;
  if s = '' or char_length(s) > 120 then
    raise exception 'The setting must be 1 to 120 characters';
  end if;
  if pr is not null and char_length(pr) > 500 then
    raise exception 'The story idea can be at most 500 characters';
  end if;
  if n < 2 or n > 4 then
    raise exception 'A series needs 2 to 4 characters';
  end if;

  insert into public.series (owner_id, title, genre, setting, premise)
  values (auth.uid(), trim(p_title), g, s, pr)
  returning id into sid;

  insert into public.characters (series_id, name, role)
  select sid, trim(c ->> 'name'), c ->> 'role'
    from jsonb_array_elements(p_characters) c;

  -- The worker picks this up and writes the season plan.
  insert into public.jobs (series_id, type) values (sid, 'season_plan');

  return sid;
end $$;
revoke all on function public.create_series(text, text, text, jsonb, text) from public, anon;
grant execute on function public.create_series(text, text, text, jsonb, text) to authenticated;
