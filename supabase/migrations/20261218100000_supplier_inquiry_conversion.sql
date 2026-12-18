-- Link supplier inquiries to permanent supplier records and retain the source bucket for documents.
alter table public.supplier_inquiries
  add column if not exists supplier_id uuid references public.suppliers(id);

alter table public.supplier_documents
  add column if not exists storage_bucket text not null default 'ibc-supplier-catalogs';

alter table public.supplier_documents
  drop constraint if exists supplier_documents_storage_bucket_check;
alter table public.supplier_documents
  add constraint supplier_documents_storage_bucket_check
  check (storage_bucket in ('ibc-supplier-catalogs','supplier-submissions'));

create or replace function public.convert_supplier_inquiry(p_inquiry_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_inquiry public.supplier_inquiries%rowtype;
  v_supplier_id uuid;
  v_path text;
  v_file_name text;
  v_supplier_type text;
begin
  if auth.uid() is null or not exists (
    select 1 from public.team_members tm
    where tm.user_id = auth.uid() and tm.active = true
  ) then
    raise exception 'Active IBC team membership required';
  end if;

  select * into v_inquiry
  from public.supplier_inquiries
  where id = p_inquiry_id
  for update;

  if not found then raise exception 'Supplier inquiry not found'; end if;
  if v_inquiry.supplier_id is not null then return v_inquiry.supplier_id; end if;

  if exists (
    select 1 from public.suppliers s
    where lower(trim(s.company_name)) = lower(trim(v_inquiry.company_name))
  ) then
    raise exception 'A supplier with this company name already exists. Review the supplier directory before converting.';
  end if;

  v_supplier_type := case
    when v_inquiry.supplier_type in ('brewery','beverage_producer','distributor','equipment','other')
      then v_inquiry.supplier_type
    else 'brewery'
  end;

  insert into public.suppliers
    (company_name, supplier_type, website, country, regions_served, status)
  values
    (v_inquiry.company_name, v_supplier_type, v_inquiry.website,
     v_inquiry.country, v_inquiry.regions_served, 'Active')
  returning id into v_supplier_id;

  insert into public.supplier_contacts
    (supplier_id, full_name, email, whatsapp, is_primary)
  values
    (v_supplier_id, v_inquiry.contact_name, v_inquiry.email, v_inquiry.whatsapp, true);

  foreach v_path in array coalesce(v_inquiry.file_paths, array[]::text[])
  loop
    v_file_name := regexp_replace(v_path, '^.*/', '');
    insert into public.supplier_documents
      (supplier_id, document_type, file_name, storage_path, storage_bucket, content_type, received_at)
    values
      (v_supplier_id, 'catalog', v_file_name, v_path, 'supplier-submissions',
       case when lower(v_path) like '%.pdf' then 'application/pdf'
            when lower(v_path) like '%.xlsx' then 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            when lower(v_path) like '%.png' then 'image/png'
            when lower(v_path) like '%.jpg' or lower(v_path) like '%.jpeg' then 'image/jpeg'
            else null end,
       v_inquiry.created_at);
  end loop;

  update public.supplier_inquiries
  set status = 'converted', supplier_id = v_supplier_id
  where id = p_inquiry_id;

  return v_supplier_id;
end;
$$;

revoke all on function public.convert_supplier_inquiry(uuid) from public;
revoke all on function public.convert_supplier_inquiry(uuid) from anon;
grant execute on function public.convert_supplier_inquiry(uuid) to authenticated;
