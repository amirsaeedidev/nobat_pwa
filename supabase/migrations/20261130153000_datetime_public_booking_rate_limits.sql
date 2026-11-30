-- Public read-only booking API rate limiting.
-- The Edge Function is the only caller; no browser role can inspect or mutate this table.

create table if not exists public.public_booking_rate_limits (
  key_hash text primary key
    check (key_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz not null,
  request_count integer not null check (request_count > 0),
  updated_at timestamptz not null default now()
);

alter table public.public_booking_rate_limits enable row level security;
revoke all on public.public_booking_rate_limits from public, anon, authenticated;
grant select, insert, update, delete on public.public_booking_rate_limits to service_role;

create or replace function public.consume_public_booking_rate_limit(
  p_key_hash text,
  p_limit integer default 120,
  p_window_seconds integer default 300
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if p_key_hash is null or p_key_hash !~ '^[0-9a-f]{64}$'
     or p_limit is null or p_limit < 1 or p_limit > 1000
     or p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 3600 then
    raise exception 'INVALID_PUBLIC_BOOKING_RATE_LIMIT_ARGUMENTS'
      using errcode = '22023';
  end if;

  insert into public.public_booking_rate_limits as current_window (
    key_hash, window_started_at, request_count, updated_at
  ) values (
    p_key_hash, now(), 1, now()
  )
  on conflict (key_hash) do update
    set window_started_at = case
          when current_window.window_started_at <= now() - make_interval(secs => p_window_seconds)
            then now()
          else current_window.window_started_at
        end,
        request_count = case
          when current_window.window_started_at <= now() - make_interval(secs => p_window_seconds)
            then 1
          else current_window.request_count + 1
        end,
        updated_at = now()
  returning request_count into v_count;

  return v_count <= p_limit;
end;
$function$;

revoke all on function public.consume_public_booking_rate_limit(text, integer, integer)
  from public, anon, authenticated;
grant execute on function public.consume_public_booking_rate_limit(text, integer, integer)
  to service_role;
