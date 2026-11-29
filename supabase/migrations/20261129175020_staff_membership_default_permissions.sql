-- New personnel memberships receive exactly the approved self-service permissions:
-- view assigned appointments, confirm/reject those appointments, and view own wallet.
alter table public.business_memberships
  alter column permissions set default
    '{"appointments.view_self": true,
      "appointments.confirm": true,
      "appointments.reject": true,
      "finance.wallet.view_self": true}'::jsonb;

-- Personnel always have the two approved sections. Additional privileges are
-- impossible; deactivate the membership to suspend access.
alter table public.business_memberships
  drop constraint if exists business_memberships_staff_permission_allowlist_check;

alter table public.business_memberships
  add constraint business_memberships_staff_permission_allowlist_check
  check (
    role <> 'staff'
    or permissions = '{
      "appointments.view_self": true,
      "appointments.confirm": true,
      "appointments.reject": true,
      "finance.wallet.view_self": true
    }'::jsonb
  );
