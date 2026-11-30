-- Public booking source and private receipt visibility for appointment managers.
-- Additive only: existing appointments and finance documents remain intact.

alter table public.appointments
  add column if not exists source text not null default 'admin';

alter table public.appointments
  drop constraint if exists appointments_source_check;
alter table public.appointments
  add constraint appointments_source_check
  check (source in ('admin', 'public_web')) not valid;
alter table public.appointments
  validate constraint appointments_source_check;

-- Include the source marker in the existing appointment list RPC payload.
do $$
declare
  v_definition text;
  v_updated text;
  v_old text;
  v_new text;
begin
  v_definition := pg_get_functiondef(
    'public.list_appointments(uuid,text,text,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,integer,integer,boolean)'::regprocedure
  );
  v_old := $old$'created_by',a.created_by,
      'created_at',a.created_at,$old$;
  v_new := $new$'created_by',a.created_by,
      'source',a.source,
      'created_at',a.created_at,$new$;
  v_updated := replace(v_definition, v_old, v_new);
  if v_updated = v_definition then
    raise exception 'Could not expose appointment source in list_appointments';
  end if;
  execute v_updated;
end;
$$;

-- Public uploads are created by a trusted Edge Function (service_role), not
-- by an authenticated staff member. Keep staff-created documents unchanged.
alter table public.business_finance_documents
  alter column created_by drop not null;

alter table public.business_finance_documents
  add column if not exists uploaded_via text not null default 'staff'
  check (uploaded_via in ('staff', 'public_customer'));

-- Managers who can review all appointments must also be able to read their
-- linked payment proofs; access remains business-scoped and never public.
drop policy if exists business_finance_documents_read on public.business_finance_documents;
create policy business_finance_documents_read
  on public.business_finance_documents
  for select to authenticated
  using (
    private.has_business_permission(business_id, 'finance.view')
    or (
      private.has_business_permission(business_id, 'appointments.view_all')
      and document_type = 'payment_proof'
      and appointment_id is not null
    )
  );

drop policy if exists business_finance_documents_storage_read on storage.objects;
create policy business_finance_documents_storage_read
  on storage.objects
  for select to authenticated
  using (
    bucket_id = 'business-finance-documents'
    and (storage.foldername(name))[1] is not null
    and (
      private.has_business_permission(((storage.foldername(name))[1])::uuid, 'finance.view')
      or private.has_business_permission(((storage.foldername(name))[1])::uuid, 'finance.manage')
      or (
        private.has_business_permission(((storage.foldername(name))[1])::uuid, 'appointments.view_all')
        and exists (
          select 1
          from public.business_finance_documents access_doc
          where access_doc.business_id = ((storage.foldername(name))[1])::uuid
            and access_doc.storage_path = name
            and access_doc.document_type = 'payment_proof'
            and access_doc.appointment_id is not null
        )
      )
    )
    and exists (
      select 1
      from public.business_finance_documents d
      where d.business_id = ((storage.foldername(name))[1])::uuid
        and d.storage_path = name
        and (
          d.status = 'active'
          or private.has_business_permission(d.business_id, 'finance.manage')
        )
    )
  );
