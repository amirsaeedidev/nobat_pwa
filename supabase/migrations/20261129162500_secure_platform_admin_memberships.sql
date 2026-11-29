-- Enforce the single platform-admin + personnel model at the database boundary.
-- Existing platform-admin identity remains in private.platform_admins.

create or replace function private.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
      from private.platform_admins a
     where a.user_id = (select auth.uid())
       and a.is_active
  );
$function$;

revoke all on function private.is_platform_admin() from public, anon;
grant execute on function private.is_platform_admin() to authenticated;

-- There may be only one active platform administrator globally.
create unique index if not exists platform_admins_single_active_idx
  on private.platform_admins (is_active)
  where is_active;

-- The owner label on a business membership is not an authorization grant.
-- Global authority comes only from private.platform_admins.
create or replace function private.has_business_permission(
  p_business_id uuid,
  p_permission text
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select
    private.is_platform_admin()
    or exists (
      select 1
        from public.business_memberships m
       where m.business_id = p_business_id
         and m.user_id = (select auth.uid())
         and m.is_active
         and (m.permissions ->> p_permission) = 'true'
    );
$function$;

revoke all on function private.has_business_permission(uuid, text) from public, anon;
grant execute on function private.has_business_permission(uuid, text) to authenticated;

-- Remove self-service paths that let a normal account create or retain owner authority.
drop policy if exists memberships_create_owner_self on public.business_memberships;
drop policy if exists businesses_create_self on public.businesses;
drop policy if exists businesses_delete_owner on public.businesses;
drop policy if exists businesses_update_owner on public.businesses;

-- Only the platform administrator can create/update/remove personnel memberships.
-- Memberships can only be created with the non-privileged staff role.
create policy memberships_insert_platform_admin_staff
  on public.business_memberships
  for insert to authenticated
  with check (
    private.is_platform_admin()
    and role = 'staff'
  );

create policy memberships_update_platform_admin_staff
  on public.business_memberships
  for update to authenticated
  using (
    private.is_platform_admin()
    and role = 'staff'
  )
  with check (
    private.is_platform_admin()
    and role = 'staff'
  );

create policy memberships_delete_platform_admin_staff
  on public.business_memberships
  for delete to authenticated
  using (
    private.is_platform_admin()
    and role = 'staff'
  );

-- Business creation is also restricted to the platform administrator.
-- The trusted RPC creates the business and its administrator membership atomically.
create or replace function public.create_business_for_platform_admin(p_name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_id uuid := (select auth.uid());
  v_business_id uuid;
  v_name text := btrim(coalesce(p_name, ''));
begin
  if v_actor_id is null or not private.is_platform_admin() then
    raise exception 'PLATFORM_ADMIN_REQUIRED'
      using errcode = '42501';
  end if;

  if length(v_name) not between 1 and 160 then
    raise exception 'BUSINESS_NAME_INVALID'
      using errcode = '22023';
  end if;

  insert into public.businesses (name, created_by)
  values (v_name, v_actor_id)
  returning id into v_business_id;

  insert into public.business_memberships (
    business_id, user_id, role, permissions, is_active
  )
  values (
    v_business_id, v_actor_id, 'owner', '{}'::jsonb, true
  );

  return v_business_id;
end;
$function$;

revoke all on function public.create_business_for_platform_admin(text) from public, anon;
grant execute on function public.create_business_for_platform_admin(text) to authenticated;
