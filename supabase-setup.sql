-- Last Hearth Zivilization: live leaderboard (run once in Supabase -> SQL Editor)
create table if not exists public.necboard (
  id uuid primary key,
  secret uuid not null,
  name text not null,
  best_time int not null default 0,
  best_kills int not null default 0,
  best_level int not null default 0,
  runs int not null default 0,
  total_kills int not null default 0,
  total_time int not null default 0,
  bosses int not null default 0,
  updated timestamptz not null default now()
);
alter table public.necboard enable row level security;   -- no policies: the public can't touch the table directly
revoke all on public.necboard from anon, authenticated;

-- public, read-only view WITHOUT the secret
create or replace view public.necboard_public as
  select id, name, best_time as "bestTime", best_kills as "bestKills", best_level as "bestLevel",
         runs, total_kills as "totalKills", total_time as "totalTime", bosses, updated
  from public.necboard;
grant select on public.necboard_public to anon, authenticated;

-- the only way to write: validated, owner-checked, can only ever improve a score
create or replace function public.submit_score(
  p_id uuid, p_secret uuid, p_name text, p_time int, p_kills int, p_level int,
  p_runs int, p_total_kills int, p_total_time int, p_bosses int
) returns void language plpgsql security definer set search_path = public as $$
declare nm text; r public.necboard;
begin
  nm := left(btrim(regexp_replace(coalesce(p_name,''), '[<>&"''`]', '', 'g')), 16);
  if nm = '' then nm := 'Necromancer'; end if;
  if p_time < 0 or p_time > 43200 or p_kills < 0 or p_kills > 500000 or p_level < 0 or p_level > 300
     or p_kills > p_time * 40 + 100 then
    raise exception 'implausible score';
  end if;
  select * into r from public.necboard where id = p_id;
  if not found then
    insert into public.necboard(id, secret, name, best_time, best_kills, best_level, runs, total_kills, total_time, bosses)
    values (p_id, p_secret, nm, p_time, p_kills, p_level, greatest(p_runs,0), greatest(p_total_kills,0), greatest(p_total_time,0), greatest(p_bosses,0));
  else
    if r.secret <> p_secret then raise exception 'not your entry'; end if;
    update public.necboard set name = nm,
      best_time = greatest(best_time, p_time), best_kills = greatest(best_kills, p_kills),
      best_level = greatest(best_level, p_level), runs = greatest(runs, p_runs),
      total_kills = greatest(total_kills, p_total_kills), total_time = greatest(total_time, p_total_time),
      bosses = greatest(bosses, p_bosses), updated = now()
    where id = p_id;
  end if;
end $$;
revoke all on function public.submit_score from public;
grant execute on function public.submit_score to anon, authenticated;
