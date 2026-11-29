-- Constrain tenant memberships to the two supported membership types.
-- Platform-admin authority is held only in private.platform_admins; owner is
-- retained solely for the platform administrator's own business membership.

alter table public.business_memberships
  alter column role set default 'staff';

alter table public.business_memberships
  add constraint business_memberships_supported_role_check
  check (role in ('owner', 'staff'));

alter table public.business_memberships
  add constraint business_memberships_staff_permission_allowlist_check
  check (
    role <> 'staff'
    or permissions - array[
      'appointments.view_self',
      'appointments.confirm',
      'appointments.reject',
      'finance.wallet.view_self'
    ]::text[] = '{}'::jsonb
  );
