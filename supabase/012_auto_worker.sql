-- 012: the worker starts by itself.
--
-- When the app puts work in the queue (a new series, the next episode after a vote),
-- the database itself asks GitHub to start the "Run worker" workflow. A check every
-- minute also starts it for votes whose time is up and for jobs a stopped worker left
-- behind. Nobody presses "Run workflow"; the worker stops when the queue is empty.
--
-- Set up once per Supabase project (SQL Editor):
--   1. A GitHub fine-grained token for the repository that runs the worker, with
--      the permission "Actions: Read and write", stored in Vault (never in code):
--        select vault.create_secret('<token>', 'github_dispatch_token');
--   2. Which repository runs the worker:
--        insert into public.worker_settings (key, value)
--        values ('github_repo', '<owner>/Soap-Opera-Studio')
--        on conflict (key) do update set value = excluded.value;
-- Optional settings: workflow (worker.yml), ref (main), quality (full|test),
-- images (cloudflare|auto), motion_scenes (2), poll_minutes (empty = 24 hours).
-- Safe to run again.

create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron;

create table if not exists public.worker_settings (
  key   text primary key,
  value text not null
);
alter table public.worker_settings enable row level security;  -- server side only

-- Every start request, so we can see when and why the worker was started.
create table if not exists public.worker_kicks (
  id         bigserial primary key,
  at         timestamptz not null default now(),
  reason     text,
  request_id bigint
);
alter table public.worker_kicks enable row level security;      -- server side only

create or replace function public.kick_worker(p_reason text default 'check')
returns text language plpgsql security definer
set search_path = public, extensions as $$
declare
  tok   text;
  repo  text;
  conf  jsonb;
  ins   jsonb;
  rid   bigint;
begin
  -- Is there anything to do?
  if not exists (select 1 from jobs where status = 'queued')
     and not exists (select 1 from polls p
                      where p.winner_option_id is null and p.closes_at <= now()
                        and exists (select 1 from poll_options o where o.poll_id = p.id))
     and not exists (select 1 from jobs where status = 'running'
                                         and updated_at < now() - interval '6 minutes') then
    return 'nothing to do';
  end if;
  -- A worker is busy right now: it takes the new work when it is done.
  if exists (select 1 from jobs where status = 'running'
                                  and updated_at > now() - interval '3 minutes') then
    return 'worker busy';
  end if;
  -- Started a moment ago and still starting up: do not ask twice.
  if exists (select 1 from worker_kicks where at > now() - interval '4 minutes') then
    return 'already starting';
  end if;

  select decrypted_secret into tok from vault.decrypted_secrets
   where name = 'github_dispatch_token';
  select value into repo from worker_settings where key = 'github_repo';
  if tok is null or repo is null then
    return 'not set up: github_dispatch_token in Vault and github_repo in worker_settings';
  end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into conf from worker_settings;

  ins := jsonb_build_object(
    'minutes',       '45',
    'idle_exit',     '3',      -- stop 3 minutes after the queue is empty
    'task',          'work',
    'quality',       coalesce(conf ->> 'quality', 'full'),
    'images',        coalesce(conf ->> 'images', 'cloudflare'),
    'motion_scenes', coalesce(conf ->> 'motion_scenes', '2'));
  if coalesce(conf ->> 'poll_minutes', '') <> '' then
    ins := ins || jsonb_build_object('poll_minutes', conf ->> 'poll_minutes');
  end if;

  select net.http_post(
    url     := format('https://api.github.com/repos/%s/actions/workflows/%s/dispatches',
                      repo, coalesce(conf ->> 'workflow', 'worker.yml')),
    body    := jsonb_build_object('ref', coalesce(conf ->> 'ref', 'main'), 'inputs', ins),
    headers := jsonb_build_object(
                 'Authorization', 'Bearer ' || tok,
                 'Accept', 'application/vnd.github+json',
                 'X-GitHub-Api-Version', '2022-11-28',
                 'User-Agent', 'soap-opera-studio',
                 'Content-Type', 'application/json'))
    into rid;
  insert into worker_kicks (reason, request_id) values (p_reason, rid);
  return 'started';
end $$;
revoke all on function public.kick_worker(text) from public, anon, authenticated;

-- New work in the queue starts the worker at once. A failed start never blocks
-- the app: the minute check tries again.
create or replace function public.jobs_kick_worker()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform public.kick_worker('new ' || new.type || ' job');
  exception when others then
    raise warning 'kick_worker: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.jobs_kick_worker() from public, anon, authenticated;

drop trigger if exists jobs_kick_worker on public.jobs;
create trigger jobs_kick_worker
  after insert on public.jobs
  for each row when (new.status = 'queued')
  execute function public.jobs_kick_worker();

-- Every minute: votes whose time is up, jobs left by a stopped worker, failed starts.
do $$ begin
  perform cron.unschedule('kick-worker');
exception when others then null; end $$;
select cron.schedule('kick-worker', '* * * * *', $$select public.kick_worker('minute check')$$);
