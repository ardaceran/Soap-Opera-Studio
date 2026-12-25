-- 013: membership. Every account opens its first episodes free (2 by default, counted
-- over all series together); after that, a new episode needs a membership. Episodes that
-- were already opened stay open.
-- Run once in the Supabase SQL Editor (schema.sql already contains it for new projects).
--
-- To give 3 free episodes instead of 2:
--   update public.membership_settings set free_episodes = 3;
--
-- CLASS DEMO: start_membership() takes no payment, so any signed-in user can call it.
-- With a real payment provider, remove its grant and let the provider's webhook
-- (service role) write the memberships table.

create table if not exists public.membership_settings (
  id            boolean primary key default true check (id),
  free_episodes int not null default 2 check (free_episodes between 0 and 50)
);
insert into public.membership_settings (id) values (true) on conflict do nothing;

create table if not exists public.memberships (
  user_id    uuid primary key references public.profiles (id) on delete cascade,
  plan       text not null check (plan in ('monthly', 'yearly')),
  started_at timestamptz not null default now(),
  ends_at    timestamptz not null,
  cancelled  boolean not null default false
);

create table if not exists public.episode_views (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  episode_id uuid not null references public.episodes (id) on delete cascade,
  opened_at  timestamptz not null default now(),
  primary key (user_id, episode_id)
);
create index if not exists episode_views_episode_idx on public.episode_views (episode_id);

-- Users read their own rows; only the functions below write.
alter table public.membership_settings enable row level security;
alter table public.memberships         enable row level security;
alter table public.episode_views       enable row level security;
revoke insert, update, delete, truncate on
  public.membership_settings, public.memberships, public.episode_views from anon, authenticated;

drop policy if exists membership_settings_read on public.membership_settings;
create policy membership_settings_read on public.membership_settings for select using (true);
drop policy if exists memberships_select_own on public.memberships;
create policy memberships_select_own on public.memberships for select
  using (user_id = (select auth.uid()));
drop policy if exists episode_views_select_own on public.episode_views;
create policy episode_views_select_own on public.episode_views for select
  using (user_id = (select auth.uid()));

-- What the signed-in user may watch. Guests (no session or an anonymous one) get account = false.
create or replace function public.my_access()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'account',    auth.uid() is not null
                  and not coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false),
    'free_total', (select free_episodes from public.membership_settings),
    'opened',     coalesce((select jsonb_agg(v.episode_id) from public.episode_views v
                             where v.user_id = auth.uid()), '[]'::jsonb),
    'member',     exists (select 1 from public.memberships m
                           where m.user_id = auth.uid() and m.ends_at > now()),
    'plan',       (select m.plan      from public.memberships m where m.user_id = auth.uid()),
    'ends_at',    (select m.ends_at   from public.memberships m where m.user_id = auth.uid()),
    'cancelled',  coalesce((select m.cancelled from public.memberships m
                             where m.user_id = auth.uid()), false));
$$;

-- Asks to open an episode. Uses up a free one when needed. Returns my_access() plus
-- "allowed" and "first_time".
create or replace function public.open_episode(p_episode_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  a     jsonb := public.my_access();
  seen  boolean;
  ok    boolean;
begin
  if not (a ->> 'account')::boolean then
    return a || '{"allowed": false, "first_time": false}';
  end if;
  if not exists (select 1 from public.episodes e
                  where e.id = p_episode_id and e.status = 'published') then
    raise exception 'This episode is not published yet';
  end if;
  -- One request at a time per user, so two quick taps cannot share one free episode.
  perform pg_advisory_xact_lock(hashtext('open_episode'), hashtext(auth.uid()::text));
  a    := public.my_access();
  seen := (a -> 'opened') ? p_episode_id::text;
  ok   := seen or (a ->> 'member')::boolean
          or jsonb_array_length(a -> 'opened') < (a ->> 'free_total')::int;
  if ok and not seen then
    insert into public.episode_views (user_id, episode_id)
    values (auth.uid(), p_episode_id) on conflict do nothing;
    a := public.my_access();
  end if;
  return a || jsonb_build_object('allowed', ok, 'first_time', ok and not seen);
end $$;

create or replace function public.start_membership(p_plan text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not (public.my_access() ->> 'account')::boolean then
    raise exception 'Create an account first';
  end if;
  if p_plan is null or p_plan not in ('monthly', 'yearly') then
    raise exception 'Unknown plan';
  end if;
  insert into public.memberships as m (user_id, plan, ends_at)
  values (auth.uid(), p_plan,
          now() + case p_plan when 'yearly' then interval '1 year' else interval '1 month' end)
  on conflict (user_id) do update
     set plan = excluded.plan, started_at = now(), ends_at = excluded.ends_at, cancelled = false;
  return public.my_access();
end $$;

-- The member keeps watching until the paid period ends.
create or replace function public.cancel_membership()
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  update public.memberships set cancelled = true where user_id = auth.uid();
  return public.my_access();
end $$;

revoke all on function public.my_access(), public.open_episode(uuid),
  public.start_membership(text), public.cancel_membership() from public, anon;
grant execute on function public.my_access(), public.open_episode(uuid) to anon, authenticated;
grant execute on function public.start_membership(text), public.cancel_membership() to authenticated;
