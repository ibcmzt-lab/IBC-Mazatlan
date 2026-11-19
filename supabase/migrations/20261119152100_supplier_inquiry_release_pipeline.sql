alter table public.release_calendar
  add column if not exists inquiry_id uuid,
  add column if not exists beer_name text,
  add column if not exists style text,
  add column if not exists abv numeric,
  add column if not exists ibu numeric,
  add column if not exists target_release_date date,
  add column if not exists package_format text,
  add column if not exists batch_allocation text,
  add column if not exists wholesale_price_mxn numeric,
  add column if not exists distribution_scope text,
  add column if not exists notes text;

alter table public.release_calendar
  alter column supplier_id drop not null;

alter table public.release_calendar
  drop constraint if exists release_calendar_inquiry_id_fkey;

alter table public.release_calendar
  add constraint release_calendar_inquiry_id_fkey
  foreign key (inquiry_id) references public.supplier_inquiries(id) on delete cascade;

alter table public.release_calendar
  add constraint release_calendar_abv_check
  check (abv is null or (abv >= 0 and abv <= 100));

alter table public.release_calendar
  add constraint release_calendar_ibu_check
  check (ibu is null or ibu >= 0);

alter table public.release_calendar
  add constraint release_calendar_wholesale_price_mxn_check
  check (wholesale_price_mxn is null or wholesale_price_mxn >= 0);

create index if not exists release_calendar_inquiry_id_idx on public.release_calendar(inquiry_id);
create index if not exists release_calendar_target_release_date_idx on public.release_calendar(target_release_date);
