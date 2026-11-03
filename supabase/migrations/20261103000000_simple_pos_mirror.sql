-- =============================================================================
-- Simple POS — Optional Cloud Mirror for Read-Only Owner Phone View
-- =============================================================================
-- Architecture:
--   1. The shop tablet (SQLite) is ALWAYS the single source of truth.
--   2. One-way idempotent push from tablet -> Supabase via SECURITY DEFINER RPC
--      `push_batch(shop_id, secret, payload)` validating the device secret hash.
--   3. Read-only phone dashboard reads via SECURITY DEFINER RPC
--      `owner_summary(shop_code, owner_pin)` validating the owner PIN hash.
--   4. Direct table reads and writes are completely blocked for `anon` and
--      `authenticated` roles via REVOKE + forced Row Level Security (RLS).
-- =============================================================================
  
create extension if not exists pgcrypto with schema extensions;

-- -----------------------------------------------------------------------------
-- 1. Mirror Tables (all scoped by shop_id)
-- -----------------------------------------------------------------------------

create table if not exists public.shops (
  shop_id text primary key,
  shop_name text not null default 'Simple POS',
  secret_hash text not null,
  owner_pin_hash text not null,
  last_synced_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.mirror_items (
  shop_id text not null references public.shops(shop_id) on delete cascade,
  id text not null,
  name text not null,
  category text,
  unit_type text not null check (unit_type in ('kg', 'pc')),
  price_cents bigint not null,
  stock_milli bigint not null default 0,
  low_stock_milli bigint not null default 5000,
  image_base64 text,
  is_low boolean not null default false,
  active boolean not null default true,
  updated_at text not null,
  primary key (shop_id, id)
);

alter table public.mirror_items
  add column if not exists image_base64 text;

create table if not exists public.mirror_sales (
  shop_id text not null references public.shops(shop_id) on delete cascade,
  id text not null,
  receipt_no text not null,
  business_date text not null,
  total_cents bigint not null,
  paid_cents bigint not null,
  change_cents bigint not null,
  payment_method text not null default 'cash',
  status text not null default 'completed',
  void_reason text,
  created_at text not null,
  voided_at text,
  primary key (shop_id, id)
);

create index if not exists idx_mirror_sales_shop_date
  on public.mirror_sales(shop_id, business_date desc);

create index if not exists idx_mirror_sales_shop_created
  on public.mirror_sales(shop_id, created_at desc);

create table if not exists public.mirror_sale_items (
  shop_id text not null references public.shops(shop_id) on delete cascade,
  id text not null,
  sale_id text not null,
  item_id text not null,
  name_snapshot text not null,
  unit_type text not null,
  unit_price_cents bigint not null,
  qty_milli bigint not null,
  line_total_cents bigint not null,
  primary key (shop_id, id)
);

create index if not exists idx_mirror_sale_items_sale
  on public.mirror_sale_items(shop_id, sale_id);

create table if not exists public.mirror_stock_movements (
  shop_id text not null references public.shops(shop_id) on delete cascade,
  id text not null,
  item_id text not null,
  delta_milli bigint not null,
  type text not null,
  ref_id text,
  note text,
  created_at text not null,
  primary key (shop_id, id)
);

create table if not exists public.mirror_day_closures (
  shop_id text not null references public.shops(shop_id) on delete cascade,
  business_date text not null,
  total_sales_cents bigint not null,
  completed_sales_count integer not null,
  voided_sales_count integer not null,
  cash_cents bigint not null default 0,
  gcash_cents bigint not null default 0,
  other_cents bigint not null default 0,
  total_kg_milli bigint not null default 0,
  total_pcs_milli bigint not null default 0,
  note text,
  closed_at text not null,
  primary key (shop_id, business_date)
);

-- -----------------------------------------------------------------------------
-- 2. Strict Row Level Security: NO direct table reads or writes for anon users
-- -----------------------------------------------------------------------------

alter table public.shops enable row level security;
alter table public.shops force row level security;

alter table public.mirror_items enable row level security;
alter table public.mirror_items force row level security;

alter table public.mirror_sales enable row level security;
alter table public.mirror_sales force row level security;

alter table public.mirror_sale_items enable row level security;
alter table public.mirror_sale_items force row level security;

alter table public.mirror_stock_movements enable row level security;
alter table public.mirror_stock_movements force row level security;

alter table public.mirror_day_closures enable row level security;
alter table public.mirror_day_closures force row level security;

revoke all on table
  public.shops,
  public.mirror_items,
  public.mirror_sales,
  public.mirror_sale_items,
  public.mirror_stock_movements,
  public.mirror_day_closures
from anon, authenticated;

-- -----------------------------------------------------------------------------
-- 3. Write RPC: push_batch(shop_id, secret, payload)
--    Validates device secret hash, registers shop on first push, and performs
--    idempotent upserts by (shop_id, id).
-- -----------------------------------------------------------------------------

create or replace function public.push_batch(
  shop_id text,
  secret text,
  payload jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
#variable_conflict use_column
declare
  v_shop_id text := upper(trim(coalesce(push_batch.shop_id, '')));
  v_secret text := trim(coalesce(push_batch.secret, ''));
  v_secret_hash text;
  v_existing_secret_hash text;
  v_shop_name text;
  v_owner_pin_hash text;
  v_now timestamptz := now();
begin
  if length(v_shop_id) < 4 then
    raise exception 'shop_id must be at least 4 characters' using errcode = '22023';
  end if;

  if length(v_secret) < 16 then
    raise exception 'device secret must be at least 16 characters' using errcode = '22023';
  end if;

  v_secret_hash := encode(digest(v_secret, 'sha256'), 'hex');
  v_shop_name := coalesce(nullif(trim(payload->>'shop_name'), ''), 'Simple POS');
  v_owner_pin_hash := nullif(lower(trim(payload->>'owner_pin_hash')), '');

  select s.secret_hash
    into v_existing_secret_hash
    from public.shops s
   where s.shop_id = v_shop_id;

  if v_existing_secret_hash is null then
    if v_owner_pin_hash is null then
      raise exception 'owner_pin_hash is required to register shop' using errcode = '22023';
    end if;

    insert into public.shops as s (
      shop_id, shop_name, secret_hash, owner_pin_hash, last_synced_at
    ) values (
      v_shop_id, v_shop_name, v_secret_hash, v_owner_pin_hash, v_now
    );
  else
    if v_existing_secret_hash <> v_secret_hash then
      raise exception 'Invalid device secret for shop %', v_shop_id using errcode = '42501';
    end if;

    update public.shops as s
       set shop_name = v_shop_name,
           owner_pin_hash = coalesce(v_owner_pin_hash, s.owner_pin_hash),
           last_synced_at = v_now
     where s.shop_id = v_shop_id;
  end if;

  -- Upsert items snapshot
  if jsonb_typeof(payload->'items') = 'array' then
    insert into public.mirror_items as mi (
      shop_id, id, name, category, unit_type, price_cents,
      stock_milli, low_stock_milli, image_base64, is_low, active, updated_at
    )
    select
      v_shop_id,
      r->>'id',
      coalesce(r->>'name', ''),
      r->>'category',
      coalesce(r->>'unit_type', 'kg'),
      coalesce((r->>'price_cents')::bigint, 0),
      coalesce((r->>'stock_milli')::bigint, 0),
      coalesce((r->>'low_stock_milli')::bigint, 5000),
      r->>'image_base64',
      coalesce((r->>'is_low')::boolean, false),
      coalesce((r->>'active')::boolean, true),
      coalesce(r->>'updated_at', v_now::text)
    from jsonb_array_elements(payload->'items') as r
    where r->>'id' is not null
    on conflict (shop_id, id) do update set
      name = excluded.name,
      category = excluded.category,
      unit_type = excluded.unit_type,
      price_cents = excluded.price_cents,
      stock_milli = excluded.stock_milli,
      low_stock_milli = excluded.low_stock_milli,
      image_base64 = excluded.image_base64,
      is_low = excluded.is_low,
      active = excluded.active,
      updated_at = excluded.updated_at;

    -- Prune any mirror_items no longer in the tablet's snapshot (e.g. after DB restore)
    delete from public.mirror_items mi
     where mi.shop_id = v_shop_id
       and not exists (
         select 1
           from jsonb_array_elements(payload->'items') as r
          where r->>'id' = mi.id
       );
  end if;

  -- Upsert sales
  if jsonb_typeof(payload->'sales') = 'array' then
    insert into public.mirror_sales as ms (
      shop_id, id, receipt_no, business_date, total_cents, paid_cents,
      change_cents, payment_method, status, void_reason, created_at, voided_at
    )
    select
      v_shop_id,
      r->>'id',
      r->>'receipt_no',
      r->>'business_date',
      coalesce((r->>'total_cents')::bigint, 0),
      coalesce((r->>'paid_cents')::bigint, 0),
      coalesce((r->>'change_cents')::bigint, 0),
      coalesce(r->>'payment_method', 'cash'),
      coalesce(r->>'status', 'completed'),
      r->>'void_reason',
      coalesce(r->>'created_at', v_now::text),
      r->>'voided_at'
    from jsonb_array_elements(payload->'sales') as r
    where r->>'id' is not null
    on conflict (shop_id, id) do update set
      receipt_no = excluded.receipt_no,
      business_date = excluded.business_date,
      total_cents = excluded.total_cents,
      paid_cents = excluded.paid_cents,
      change_cents = excluded.change_cents,
      payment_method = excluded.payment_method,
      status = excluded.status,
      void_reason = excluded.void_reason,
      created_at = excluded.created_at,
      voided_at = excluded.voided_at;
  end if;

  -- Upsert sale_items
  if jsonb_typeof(payload->'sale_items') = 'array' then
    insert into public.mirror_sale_items as msi (
      shop_id, id, sale_id, item_id, name_snapshot,
      unit_type, unit_price_cents, qty_milli, line_total_cents
    )
    select
      v_shop_id,
      r->>'id',
      r->>'sale_id',
      r->>'item_id',
      coalesce(r->>'name_snapshot', ''),
      coalesce(r->>'unit_type', 'kg'),
      coalesce((r->>'unit_price_cents')::bigint, 0),
      coalesce((r->>'qty_milli')::bigint, 0),
      coalesce((r->>'line_total_cents')::bigint, 0)
    from jsonb_array_elements(payload->'sale_items') as r
    where r->>'id' is not null
    on conflict (shop_id, id) do update set
      sale_id = excluded.sale_id,
      item_id = excluded.item_id,
      name_snapshot = excluded.name_snapshot,
      unit_type = excluded.unit_type,
      unit_price_cents = excluded.unit_price_cents,
      qty_milli = excluded.qty_milli,
      line_total_cents = excluded.line_total_cents;
  end if;

  -- Upsert stock_movements
  if jsonb_typeof(payload->'stock_movements') = 'array' then
    insert into public.mirror_stock_movements as msm (
      shop_id, id, item_id, delta_milli, type, ref_id, note, created_at
    )
    select
      v_shop_id,
      r->>'id',
      r->>'item_id',
      coalesce((r->>'delta_milli')::bigint, 0),
      coalesce(r->>'type', 'sale'),
      r->>'ref_id',
      r->>'note',
      coalesce(r->>'created_at', v_now::text)
    from jsonb_array_elements(payload->'stock_movements') as r
    where r->>'id' is not null
    on conflict (shop_id, id) do update set
      item_id = excluded.item_id,
      delta_milli = excluded.delta_milli,
      type = excluded.type,
      ref_id = excluded.ref_id,
      note = excluded.note,
      created_at = excluded.created_at;
  end if;

  -- Upsert End-of-Day locked summaries
  if jsonb_typeof(payload->'day_closures') = 'array' then
    insert into public.mirror_day_closures as mdc (
      shop_id, business_date, total_sales_cents, completed_sales_count,
      voided_sales_count, cash_cents, gcash_cents, other_cents,
      total_kg_milli, total_pcs_milli, note, closed_at
    )
    select
      v_shop_id,
      r->>'business_date',
      coalesce((r->>'total_sales_cents')::bigint, 0),
      coalesce((r->>'completed_sales_count')::integer, 0),
      coalesce((r->>'voided_sales_count')::integer, 0),
      coalesce((r->>'cash_cents')::bigint, 0),
      coalesce((r->>'gcash_cents')::bigint, 0),
      coalesce((r->>'other_cents')::bigint, 0),
      coalesce((r->>'total_kg_milli')::bigint, 0),
      coalesce((r->>'total_pcs_milli')::bigint, 0),
      r->>'note',
      coalesce(r->>'closed_at', v_now::text)
    from jsonb_array_elements(payload->'day_closures') as r
    where r->>'business_date' is not null
    on conflict (shop_id, business_date) do update set
      total_sales_cents = excluded.total_sales_cents,
      completed_sales_count = excluded.completed_sales_count,
      voided_sales_count = excluded.voided_sales_count,
      cash_cents = excluded.cash_cents,
      gcash_cents = excluded.gcash_cents,
      other_cents = excluded.other_cents,
      total_kg_milli = excluded.total_kg_milli,
      total_pcs_milli = excluded.total_pcs_milli,
      note = excluded.note,
      closed_at = excluded.closed_at;
  end if;

  return jsonb_build_object(
    'ok', true,
    'shop_id', v_shop_id,
    'synced_at', v_now
  );
end;
$$;

revoke all on function public.push_batch(text, text, jsonb) from public;
grant execute on function public.push_batch(text, text, jsonb) to anon, authenticated;

-- -----------------------------------------------------------------------------
-- 4. Read RPC: owner_summary(shop_code, owner_pin)
--    Validates shop_code + owner_pin and returns today's totals, 7d/30d range
--    totals & daily series, recent 50 sales (with items), current stock,
--    and locked End-of-Day summaries.
-- -----------------------------------------------------------------------------

create or replace function public.owner_summary(
  shop_code text,
  owner_pin text
)
returns jsonb
language plpgsql
security definer
set search_path = public, extensions
as $$
#variable_conflict use_column
declare
  v_shop_id text := upper(trim(coalesce(owner_summary.shop_code, '')));
  v_pin text := trim(coalesce(owner_summary.owner_pin, ''));
  v_pin_hash text;
  v_shop record;
  v_today date := (now() at time zone 'Asia/Manila')::date;
  v_today_str text := to_char((now() at time zone 'Asia/Manila')::date, 'YYYY-MM-DD');
  v_7d_start text := to_char(((now() at time zone 'Asia/Manila')::date - 6), 'YYYY-MM-DD');
  v_30d_start text := to_char(((now() at time zone 'Asia/Manila')::date - 29), 'YYYY-MM-DD');
  v_today_summary jsonb;
  v_today_locked boolean := false;
  v_today_note text;
  v_range_7d jsonb;
  v_range_30d jsonb;
  v_daily_sales jsonb;
  v_stock jsonb;
  v_recent_sales jsonb;
  v_day_closures jsonb;
begin
  v_pin_hash := encode(digest(v_shop_id || ':' || v_pin, 'sha256'), 'hex');

  select s.shop_id, s.shop_name, s.owner_pin_hash, s.last_synced_at
    into v_shop
    from public.shops s
   where s.shop_id = v_shop_id;

  if not found or v_shop.owner_pin_hash <> v_pin_hash then
    raise exception 'Invalid shop code or owner PIN' using errcode = '42501';
  end if;

  select true, mdc.note
    into v_today_locked, v_today_note
    from public.mirror_day_closures mdc
   where mdc.shop_id = v_shop_id
     and mdc.business_date = v_today_str;
  v_today_locked := coalesce(v_today_locked, false);

  -- Today's totals (completed sales only; voided sales counted separately)
  select jsonb_build_object(
    'business_date', v_today_str,
    'is_locked', v_today_locked,
    'is_closed', v_today_locked,
    'closure_note', v_today_note,
    'total_cents', coalesce(sum(case when ms.status = 'completed' then ms.total_cents else 0 end), 0),
    'sales_count', count(*) filter (where ms.status = 'completed'),
    'voided_count', count(*) filter (where ms.status <> 'completed'),
    'cash_cents', coalesce(sum(case when ms.status = 'completed' and ms.payment_method = 'cash' then ms.total_cents else 0 end), 0),
    'gcash_cents', coalesce(sum(case when ms.status = 'completed' and ms.payment_method = 'gcash' then ms.total_cents else 0 end), 0),
    'other_cents', coalesce(sum(case when ms.status = 'completed' and ms.payment_method not in ('cash', 'gcash') then ms.total_cents else 0 end), 0)
  )
  into v_today_summary
  from public.mirror_sales ms
  where ms.shop_id = v_shop_id
    and ms.business_date = v_today_str;

  -- Last 7 days totals
  select jsonb_build_object(
    'start_date', v_7d_start,
    'end_date', v_today_str,
    'total_cents', coalesce(sum(ms.total_cents), 0),
    'sales_count', count(*)
  )
  into v_range_7d
  from public.mirror_sales ms
  where ms.shop_id = v_shop_id
    and ms.status = 'completed'
    and ms.business_date >= v_7d_start
    and ms.business_date <= v_today_str;

  -- Last 30 days totals
  select jsonb_build_object(
    'start_date', v_30d_start,
    'end_date', v_today_str,
    'total_cents', coalesce(sum(ms.total_cents), 0),
    'sales_count', count(*)
  )
  into v_range_30d
  from public.mirror_sales ms
  where ms.shop_id = v_shop_id
    and ms.status = 'completed'
    and ms.business_date >= v_30d_start
    and ms.business_date <= v_today_str;

  -- Daily sales series for the last 30 days (chronological)
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'business_date', d.day_str,
      'total_cents', coalesce(agg.total_cents, 0),
      'sales_count', coalesce(agg.sales_count, 0),
      'is_locked', (mdc.business_date is not null)
    ) order by d.day_str asc
  ), '[]'::jsonb)
  into v_daily_sales
  from (
    select to_char(gs::date, 'YYYY-MM-DD') as day_str
    from generate_series(v_today - 29, v_today, interval '1 day') as gs
  ) d
  left join (
    select
      ms.business_date,
      sum(ms.total_cents) as total_cents,
      count(*) as sales_count
    from public.mirror_sales ms
    where ms.shop_id = v_shop_id
      and ms.status = 'completed'
      and ms.business_date >= v_30d_start
      and ms.business_date <= v_today_str
    group by ms.business_date
  ) agg on agg.business_date = d.day_str
  left join public.mirror_day_closures mdc
    on mdc.shop_id = v_shop_id and mdc.business_date = d.day_str;

  -- Current stock levels (active items, out-of-stock & low-stock first)
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', mi.id,
      'name', mi.name,
      'category', mi.category,
      'unit_type', mi.unit_type,
      'price_cents', mi.price_cents,
      'stock_milli', mi.stock_milli,
      'low_stock_milli', mi.low_stock_milli,
      'image_base64', mi.image_base64,
      'is_low', (mi.stock_milli <= mi.low_stock_milli),
      'is_out', (mi.stock_milli <= 0),
      'updated_at', mi.updated_at
    )
    order by (mi.stock_milli <= 0) desc, (mi.stock_milli <= mi.low_stock_milli) desc, mi.name asc
  ), '[]'::jsonb)
  into v_stock
  from public.mirror_items mi
  where mi.shop_id = v_shop_id
    and mi.active = true;

  -- Recent 50 sales with itemized lines
  select coalesce(jsonb_agg(sale_row order by sale_row->>'created_at' desc), '[]'::jsonb)
  into v_recent_sales
  from (
    select jsonb_build_object(
      'id', ms.id,
      'receipt_no', ms.receipt_no,
      'business_date', ms.business_date,
      'total_cents', ms.total_cents,
      'paid_cents', ms.paid_cents,
      'change_cents', ms.change_cents,
      'payment_method', ms.payment_method,
      'status', ms.status,
      'void_reason', ms.void_reason,
      'created_at', ms.created_at,
      'voided_at', ms.voided_at,
      'items', coalesce((
        select jsonb_agg(
          jsonb_build_object(
            'name_snapshot', msi.name_snapshot,
            'unit_type', msi.unit_type,
            'unit_price_cents', msi.unit_price_cents,
            'qty_milli', msi.qty_milli,
            'line_total_cents', msi.line_total_cents
          )
        )
        from public.mirror_sale_items msi
        where msi.shop_id = v_shop_id
          and msi.sale_id = ms.id
      ), '[]'::jsonb)
    ) as sale_row
    from public.mirror_sales ms
    where ms.shop_id = v_shop_id
    order by ms.created_at desc
    limit 50
  ) recent;

  -- Recent 30 End-of-Day locked closures
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'business_date', mdc.business_date,
      'total_sales_cents', mdc.total_sales_cents,
      'completed_sales_count', mdc.completed_sales_count,
      'voided_sales_count', mdc.voided_sales_count,
      'cash_cents', mdc.cash_cents,
      'gcash_cents', mdc.gcash_cents,
      'other_cents', mdc.other_cents,
      'total_kg_milli', mdc.total_kg_milli,
      'total_pcs_milli', mdc.total_pcs_milli,
      'note', mdc.note,
      'closed_at', mdc.closed_at
    ) order by mdc.business_date desc
  ), '[]'::jsonb)
  into v_day_closures
  from (
    select *
      from public.mirror_day_closures
     where shop_id = v_shop_id
     order by business_date desc
     limit 30
  ) mdc;

  return jsonb_build_object(
    'shop_code', v_shop.shop_id,
    'shop_name', v_shop.shop_name,
    'last_synced_at', v_shop.last_synced_at,
    'today', v_today_summary,
    'range_7d', v_range_7d,
    'range_30d', v_range_30d,
    'daily_sales', v_daily_sales,
    'stock', v_stock,
    'recent_sales', v_recent_sales,
    'day_closures', v_day_closures
  );
end;
$$;

revoke all on function public.owner_summary(text, text) from public;
grant execute on function public.owner_summary(text, text) to anon, authenticated;
