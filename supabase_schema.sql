-- =============================================================================
-- اليوسفي نت - مخطط قاعدة بيانات Supabase (آمن: Supabase Auth + RLS + RPC)
-- الطريقة: افتح Supabase > SQL Editor > الصق هذا الملف كاملاً > Run
-- ثم: Authentication > Providers > Email  =>  أوقف "Confirm email"
-- ثم سجّل حساب المدير من التطبيق (الرقم 715332877) أول شخص.
-- =============================================================================

create extension if not exists pgcrypto;

create sequence if not exists public.account_seq start 70836;
create sequence if not exists public.wifi_number_seq start 1;

-- ---------------------------------------------------------------------------
-- الجداول
-- ---------------------------------------------------------------------------
create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  phone text not null unique,
  address text default '',
  activity text default '',
  doc_type text default 'بطاقة شخصية',
  doc_number text default '',
  doc_image text default '',
  role text not null default 'pos',          -- admin | staff | agent | wifi_owner | pos
  status text not null default 'pending',    -- pending | active | rejected | suspended
  rejection_reason text default '',
  parent_id uuid references public.users(id) on delete set null,
  parent_name text,
  account_number integer unique not null default nextval('public.account_seq'),
  balance numeric(14,2) not null default 0 check (balance >= 0),
  savings numeric(14,2) not null default 0,
  commission_rate numeric default 0,
  permissions jsonb not null default '{}'::jsonb,
  admin_perms jsonb not null default '{}'::jsonb,
  created_at timestamptz default now()
);

create table if not exists public.providers (
  id text primary key default gen_random_uuid()::text,
  name text not null,
  short_name text not null,
  color bigint not null default 4283326574,
  prefixes jsonb not null default '[]'::jsonb,
  allow_custom_amount boolean default true,
  min_amount numeric default 100,
  active boolean default true,
  sort_order integer default 0
);

create table if not exists public.packages (
  id text primary key default gen_random_uuid()::text,
  provider_id text not null references public.providers(id) on delete cascade,
  name text not null,
  description text default '',
  price numeric not null,
  active boolean default true
);

create table if not exists public.wifi_networks (
  id text primary key default gen_random_uuid()::text,
  number integer not null default nextval('public.wifi_number_seq'),
  name text not null,
  location text default '',
  phone text default '',
  owner_id uuid not null references public.users(id) on delete cascade,
  owner_name text default '',
  owner_account integer default 0,
  active boolean default true,
  categories jsonb not null default '[]'::jsonb
);

create table if not exists public.wifi_cards (
  id text primary key default gen_random_uuid()::text,
  network_id text not null references public.wifi_networks(id) on delete cascade,
  owner_id uuid not null,
  category_id text not null,
  category_name text default '',
  price numeric not null,
  code text not null,
  sold boolean not null default false,
  sold_to uuid,
  sold_to_name text,
  sold_at timestamptz,
  txn_id text,
  created_at timestamptz default now(),
  unique (network_id, code)
);
create index if not exists wifi_cards_stock_idx on public.wifi_cards (network_id, category_id, sold);

create table if not exists public.products (
  id text primary key default gen_random_uuid()::text,
  kind text not null,                         -- game | app
  name text not null,
  color bigint not null default 4280253032,
  id_label text default 'رقم الحساب / ID',
  active boolean default true,
  sort_order integer default 0
);

create table if not exists public.offers (
  id text primary key default gen_random_uuid()::text,
  product_id text not null references public.products(id) on delete cascade,
  title text not null,
  note text default '',
  price numeric not null,
  price_usd numeric default 0,
  active boolean default true
);

create table if not exists public.transactions (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null,
  user_name text not null,
  user_phone text default '',
  account_number integer not null,
  parent_id uuid,
  type text not null,
  status text not null,
  title text not null,
  target text default '',
  amount numeric not null,
  charged numeric not null,
  commission numeric default 0,
  balance_after numeric not null,
  note text default '',
  admin_note text default '',
  card_code text,
  details jsonb default '{}'::jsonb,
  created_at timestamptz default now()
);
create index if not exists transactions_user_idx on public.transactions (user_id, created_at desc);

-- طلبات شحن البرامج والألعاب (تتواصل معهم الإدارة عبر الواتساب)
create table if not exists public.service_requests (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null,
  user_name text not null,
  user_phone text default '',
  account_number integer default 0,
  kind text not null,                         -- game | app
  product_id text,
  product_name text not null,
  target text not null,                       -- رقم/ID المستخدم داخل التطبيق
  quantity text default '',                   -- كم يريد أن يشحن
  note text default '',
  status text not null default 'pending',     -- pending | success | failed
  admin_note text default '',
  created_at timestamptz default now()
);

create table if not exists public.payment_methods (
  id text primary key default gen_random_uuid()::text,
  name text not null,
  description text default '',
  account text default '',
  color bigint not null default 4283326574,
  active boolean default true,
  auto_mode boolean default false,
  sort_order integer default 0
);

create table if not exists public.deposit_requests (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null,
  user_name text not null,
  account_number integer not null,
  method_id text not null,
  method_name text not null,
  amount numeric not null check (amount > 0),
  reference text not null,
  sender_name text default '',
  status text not null default 'pending',
  admin_note text default '',
  created_at timestamptz default now()
);

create table if not exists public.notifications (
  id text primary key default gen_random_uuid()::text,
  title text not null,
  body text not null,
  target text not null default 'all',
  created_at timestamptz default now()
);

create table if not exists public.chats (
  user_id uuid primary key,
  user_name text not null,
  last_message text default '',
  unread_admin boolean default false,
  unread_user boolean default false,
  updated_at timestamptz default now()
);

create table if not exists public.chat_messages (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null,
  text text not null,
  from_admin boolean default false,
  sender_name text not null,
  created_at timestamptz default now()
);

create table if not exists public.ledger_accounts (
  id text primary key default gen_random_uuid()::text,
  user_id uuid not null,
  name text not null,
  phone text default '',
  category text default 'عام',
  balance numeric default 0,
  updated_at timestamptz default now()
);

create table if not exists public.ledger_entries (
  id text primary key default gen_random_uuid()::text,
  account_id text not null references public.ledger_accounts(id) on delete cascade,
  user_id uuid not null,
  is_credit boolean default true,
  amount numeric not null,
  note text default '',
  created_at timestamptz default now()
);

create table if not exists public.app_settings (
  id text primary key,
  data jsonb not null default '{}'::jsonb
);

-- ---------------------------------------------------------------------------
-- دوال مساعدة للصلاحيات
-- ---------------------------------------------------------------------------
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from users where id = auth.uid() and role = 'admin' and status = 'active');
$$;

create or replace function public.admin_can(perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from users
    where id = auth.uid() and status = 'active'
      and (role = 'admin' or (role = 'staff' and coalesce((admin_perms ->> perm) = 'true', false)))
  );
$$;

create or replace function public.user_can(perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from users
    where id = auth.uid() and status = 'active'
      and (role = 'admin' or coalesce((permissions ->> perm) = 'true', false))
  );
$$;

-- ---------------------------------------------------------------------------
-- إنشاء ملف المستخدم تلقائياً عند التسجيل (دائماً "بانتظار الموافقة")
-- المدير الأول فقط: الرقم المحدد أدناه وعند عدم وجود أي مدير
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_phone text := split_part(new.email, '@', 1);
  v_parent uuid;
  v_parent_name text;
  v_admin boolean := false;
  v_perms jsonb;
  v_aperms jsonb := '{}'::jsonb;
begin
  if v_phone = '715332877' and not exists (select 1 from users where role = 'admin') then
    v_admin := true;
  end if;

  begin
    v_parent := nullif(meta ->> 'parent_id', '')::uuid;
  exception when others then
    v_parent := null;
  end;
  if v_parent is not null then
    select name into v_parent_name from users
      where id = v_parent and status = 'active' and (role = 'admin' or (permissions ->> 'agent') = 'true');
    if v_parent_name is null then v_parent := null; end if;
  end if;

  if v_admin then
    v_perms := '{"topup":true,"wifi":true,"wifiOwner":true,"games":true,"apps":true,"transfer":true,"deposit":true,"agent":true,"ledger":true,"support":true,"whatsapp":true}';
    v_aperms := '{"users":true,"orders":true,"deposits":true,"catalog":true,"ads":true,"notifications":true,"chats":true,"settings":true,"reports":true}';
  else
    v_perms := '{"topup":true,"wifi":true,"wifiOwner":false,"games":true,"apps":true,"transfer":true,"deposit":true,"agent":false,"ledger":true,"support":true,"whatsapp":false}';
  end if;

  insert into public.users (id, name, phone, address, activity, doc_type, doc_number, doc_image,
                            role, status, parent_id, parent_name, permissions, admin_perms)
  values (new.id,
          coalesce(nullif(meta ->> 'name', ''), v_phone),
          v_phone,
          coalesce(meta ->> 'address', ''),
          coalesce(meta ->> 'activity', ''),
          coalesce(nullif(meta ->> 'doc_type', ''), 'بطاقة شخصية'),
          coalesce(meta ->> 'doc_number', ''),
          '',
          case when v_admin then 'admin' else 'pos' end,
          case when v_admin then 'active' else 'pending' end,
          v_parent, v_parent_name, v_perms, v_aperms);
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- تسجيل العمليات (داخلي)
-- ---------------------------------------------------------------------------
create or replace function public._log_txn(
  p_user uuid, p_type text, p_status text, p_title text, p_target text,
  p_amount numeric, p_charged numeric, p_commission numeric, p_after numeric,
  p_note text default '', p_card text default null, p_details jsonb default '{}'::jsonb
) returns text
language plpgsql security definer set search_path = public as $$
declare u users; v_id text := gen_random_uuid()::text;
begin
  select * into u from users where id = p_user;
  insert into transactions (id, user_id, user_name, user_phone, account_number, parent_id, type, status,
                            title, target, amount, charged, commission, balance_after, note, card_code, details)
  values (v_id, u.id, u.name, u.phone, u.account_number, u.parent_id, p_type, p_status,
          p_title, p_target, p_amount, p_charged, p_commission, p_after, p_note, p_card, p_details);
  return v_id;
end $$;
revoke all on function public._log_txn(uuid,text,text,text,text,numeric,numeric,numeric,numeric,text,text,jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 1) سداد الباقات والرصيد: تلقائي وفوري بدون موافقة الإدارة إذا كان الرصيد كافياً
-- ---------------------------------------------------------------------------
create or replace function public.buy_package(
  p_provider text, p_package text, p_target text, p_amount numeric default 0
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  u users; prov providers; pkg packages;
  v_amount numeric; v_comm numeric; v_charged numeric; v_after numeric; v_id text; v_title text;
  v_pkg_name text := '';
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول'; end if;
  if not user_can('topup') then raise exception 'ليس لديك صلاحية السداد'; end if;
  select * into u from users where id = auth.uid() for update;
  if u.status <> 'active' then raise exception 'حسابك غير فعال'; end if;
  select * into prov from providers where id = p_provider and active;
  if not found then raise exception 'الشركة غير متوفرة حالياً'; end if;
  if coalesce(trim(p_target), '') = '' then raise exception 'أدخل رقم الهاتف أو الحساب'; end if;

  if coalesce(p_package, '') <> '' then
    select * into pkg from packages where id = p_package and provider_id = p_provider and active;
    if not found then raise exception 'الباقة غير متوفرة'; end if;
    v_amount := pkg.price;
    v_pkg_name := pkg.name;
    v_title := prov.name || ' - ' || pkg.name;
  else
    if not prov.allow_custom_amount then raise exception 'هذه الشركة لا تقبل مبلغاً مفتوحاً'; end if;
    v_amount := coalesce(p_amount, 0);
    if v_amount < prov.min_amount then
      raise exception 'الحد الأدنى للسداد % ريال', prov.min_amount;
    end if;
    v_title := 'سداد ' || prov.name;
  end if;

  v_comm := round(v_amount * coalesce(u.commission_rate, 0) / 100, 2);
  v_charged := v_amount - v_comm;
  if u.balance < v_charged then raise exception 'رصيدك غير كافٍ'; end if;
  v_after := u.balance - v_charged;
  update users set balance = v_after where id = u.id;
  v_id := _log_txn(u.id, 'topup', 'success', v_title, trim(p_target), v_amount, v_charged, v_comm, v_after,
                   '', null, jsonb_build_object('provider', prov.name, 'package', v_pkg_name));
  return jsonb_build_object('txn_id', v_id, 'balance', v_after);
end $$;

-- ---------------------------------------------------------------------------
-- 2) شراء كرت واي فاي: يُخصم من العميل ويُضاف سعره تلقائياً لرصيد صاحب الشبكة
-- ---------------------------------------------------------------------------
create or replace function public.buy_wifi_card(p_network text, p_category text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  u users; net wifi_networks; cat jsonb; card wifi_cards;
  v_price numeric; v_cname text; v_after numeric; v_owner_after numeric; v_id text;
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول'; end if;
  if not user_can('wifi') then raise exception 'ليس لديك صلاحية شراء الكروت'; end if;
  select * into u from users where id = auth.uid() for update;
  if u.status <> 'active' then raise exception 'حسابك غير فعال'; end if;
  select * into net from wifi_networks where id = p_network and active;
  if not found then raise exception 'الشبكة غير متوفرة'; end if;

  select c into cat from jsonb_array_elements(net.categories) as c where c ->> 'id' = p_category limit 1;
  if cat is null then raise exception 'الفئة غير موجودة'; end if;
  v_price := (cat ->> 'price')::numeric;
  v_cname := cat ->> 'name';

  select * into card from wifi_cards
    where network_id = p_network and category_id = p_category and sold = false
    order by created_at limit 1 for update skip locked;
  if not found then raise exception 'نفذت كروت هذه الفئة حالياً، تواصل مع صاحب الشبكة'; end if;
  if u.balance < v_price then raise exception 'رصيدك غير كافٍ'; end if;

  update users set balance = balance - v_price where id = u.id returning balance into v_after;
  update users set balance = balance + v_price where id = net.owner_id returning balance into v_owner_after;
  if net.owner_id = u.id then v_after := v_owner_after; end if;

  v_id := _log_txn(u.id, 'wifi', 'success', 'كرت ' || net.name || ' - ' || v_cname, net.name,
                   v_price, v_price, 0, v_after, '', card.code,
                   jsonb_build_object('network_id', net.id, 'network', net.name, 'category', v_cname));
  perform _log_txn(net.owner_id, 'wifi_sale', 'success', 'بيع كرت ' || v_cname, u.name,
                   v_price, v_price, 0, v_owner_after, '', null,
                   jsonb_build_object('network_id', net.id, 'buyer', u.name, 'category', v_cname));
  update wifi_cards set sold = true, sold_to = u.id, sold_to_name = u.name, sold_at = now(), txn_id = v_id
    where id = card.id;
  return jsonb_build_object('txn_id', v_id, 'code', card.code, 'balance', v_after);
end $$;

-- مخزون الكروت لكل فئة (بدون كشف الأكواد)
create or replace function public.wifi_stock(p_network text)
returns table(category_id text, stock bigint)
language sql stable security definer set search_path = public as $$
  select category_id, count(*) from wifi_cards
  where network_id = p_network and sold = false group by category_id;
$$;

-- إضافة كروت للمخزون (صاحب الشبكة أو الإدارة)
create or replace function public.add_wifi_cards(p_network text, p_category text, p_codes text[])
returns integer
language plpgsql security definer set search_path = public as $$
declare net wifi_networks; cat jsonb; n integer;
begin
  select * into net from wifi_networks where id = p_network;
  if not found then raise exception 'الشبكة غير موجودة'; end if;
  if net.owner_id <> auth.uid() and not admin_can('catalog') then raise exception 'هذه الشبكة ليست شبكتك'; end if;
  if net.owner_id = auth.uid() and not user_can('wifiOwner') and not admin_can('catalog') then
    raise exception 'ليس لديك صلاحية صاحب شبكة';
  end if;
  select c into cat from jsonb_array_elements(net.categories) as c where c ->> 'id' = p_category limit 1;
  if cat is null then raise exception 'الفئة غير موجودة'; end if;
  insert into wifi_cards (network_id, owner_id, category_id, category_name, price, code)
  select p_network, net.owner_id, p_category, cat ->> 'name', (cat ->> 'price')::numeric, trim(c)
  from unnest(p_codes) as c where trim(c) <> ''
  on conflict (network_id, code) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- ---------------------------------------------------------------------------
-- 3) التحويل بين الحسابات
-- ---------------------------------------------------------------------------
create or replace function public.lookup_account(p_account integer) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_name text;
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول'; end if;
  select name into v_name from users where account_number = p_account and status = 'active';
  if v_name is null then raise exception 'رقم الحساب غير موجود'; end if;
  return jsonb_build_object('name', v_name);
end $$;

create or replace function public.transfer_balance(p_to_account integer, p_amount numeric, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  a users; b users; s jsonb; v_fee numeric; v_min numeric; v_total numeric; v_a numeric; v_b numeric;
begin
  if not user_can('transfer') then raise exception 'ليس لديك صلاحية التحويل'; end if;
  select data into s from app_settings where id = 'app';
  v_fee := coalesce((s ->> 'transferFee')::numeric, 0);
  v_min := coalesce((s ->> 'minTransfer')::numeric, 1);
  if p_amount is null or p_amount < v_min then raise exception 'الحد الأدنى للتحويل % ريال', v_min; end if;
  select * into b from users where account_number = p_to_account;
  if not found then raise exception 'رقم الحساب غير موجود'; end if;
  if b.id = auth.uid() then raise exception 'لا يمكن التحويل لنفس الحساب'; end if;
  if b.status <> 'active' then raise exception 'حساب المستلم غير فعال'; end if;
  perform 1 from users where id in (auth.uid(), b.id) order by id for update;
  select * into a from users where id = auth.uid();
  if a.status <> 'active' then raise exception 'حسابك غير فعال'; end if;
  v_total := p_amount + v_fee;
  if a.balance < v_total then raise exception 'رصيدك غير كافٍ'; end if;
  update users set balance = balance - v_total where id = a.id returning balance into v_a;
  update users set balance = balance + p_amount where id = b.id returning balance into v_b;
  perform _log_txn(a.id, 'transfer_out', 'success', 'تحويل إلى ' || b.name, b.account_number::text,
                   p_amount, v_total, 0, v_a, coalesce(p_note, ''), null, jsonb_build_object('fee', v_fee));
  perform _log_txn(b.id, 'transfer_in', 'success', 'تحويل من ' || a.name, a.account_number::text,
                   p_amount, p_amount, 0, v_b, coalesce(p_note, ''), null, '{}'::jsonb);
  return jsonb_build_object('balance', v_a);
end $$;

-- ---------------------------------------------------------------------------
-- 4) أعمال الإدارة
-- ---------------------------------------------------------------------------
create or replace function public.approve_deposit(p_id text, p_amount numeric default null)
returns void
language plpgsql security definer set search_path = public as $$
declare r deposit_requests; v_amt numeric; v_after numeric;
begin
  if not admin_can('deposits') then raise exception 'ليس لديك صلاحية'; end if;
  select * into r from deposit_requests where id = p_id for update;
  if not found or r.status <> 'pending' then raise exception 'تمت معالجة هذا الطلب مسبقاً'; end if;
  v_amt := coalesce(p_amount, r.amount);
  if v_amt <= 0 then raise exception 'المبلغ غير صحيح'; end if;
  update users set balance = balance + v_amt where id = r.user_id returning balance into v_after;
  update deposit_requests set status = 'success', amount = v_amt where id = p_id;
  perform _log_txn(r.user_id, 'deposit', 'success', 'تغذية عبر ' || r.method_name, r.reference,
                   v_amt, v_amt, 0, v_after, '', null, '{}'::jsonb);
end $$;

create or replace function public.reject_deposit(p_id text, p_note text default '')
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not admin_can('deposits') then raise exception 'ليس لديك صلاحية'; end if;
  update deposit_requests set status = 'failed', admin_note = coalesce(p_note, '')
    where id = p_id and status = 'pending';
  if not found then raise exception 'تمت معالجة هذا الطلب مسبقاً'; end if;
end $$;

create or replace function public.admin_adjust(p_user uuid, p_amount numeric, p_credit boolean, p_note text default '')
returns void
language plpgsql security definer set search_path = public as $$
declare v_after numeric;
begin
  if not admin_can('users') then raise exception 'ليس لديك صلاحية'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'المبلغ غير صحيح'; end if;
  if p_credit then
    update users set balance = balance + p_amount where id = p_user returning balance into v_after;
  else
    update users set balance = balance - p_amount where id = p_user returning balance into v_after;
  end if;
  if v_after is null then raise exception 'المستخدم غير موجود'; end if;
  perform _log_txn(p_user, case when p_credit then 'admin_credit' else 'admin_debit' end, 'success',
                   case when p_credit then 'إيداع من الإدارة' else 'خصم من الإدارة' end, '',
                   p_amount, p_amount, 0, v_after, coalesce(p_note, ''), null, '{}'::jsonb);
exception when check_violation then
  raise exception 'الرصيد لا يسمح بالخصم';
end $$;

create or replace function public.admin_update_user(
  p_user uuid, p_role text, p_status text, p_commission numeric,
  p_permissions jsonb, p_admin_perms jsonb, p_reason text default '',
  p_name text default null, p_address text default null, p_activity text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare t users;
begin
  if not admin_can('users') then raise exception 'ليس لديك صلاحية'; end if;
  select * into t from users where id = p_user;
  if not found then raise exception 'المستخدم غير موجود'; end if;
  if p_role not in ('admin','staff','agent','wifi_owner','pos') then raise exception 'دور غير صحيح'; end if;
  if p_status not in ('pending','active','rejected','suspended') then raise exception 'حالة غير صحيحة'; end if;
  if not is_admin() and (t.role in ('admin','staff') or p_role in ('admin','staff')) then
    raise exception 'فقط المدير يمكنه تعديل الإداريين';
  end if;
  if p_user = auth.uid() and (p_role <> t.role or p_status <> 'active') then
    raise exception 'لا يمكنك تعديل صلاحياتك أو إيقاف حسابك';
  end if;
  update users set
    role = p_role, status = p_status,
    commission_rate = coalesce(p_commission, 0),
    permissions = coalesce(p_permissions, permissions),
    admin_perms = case when p_role = 'staff' then coalesce(p_admin_perms, '{}'::jsonb)
                       when p_role = 'admin' then admin_perms else '{}'::jsonb end,
    rejection_reason = case when p_status = 'rejected' then coalesce(p_reason, '') else '' end,
    name = coalesce(nullif(p_name, ''), name),
    address = coalesce(p_address, address),
    activity = coalesce(p_activity, activity)
  where id = p_user;
end $$;

create or replace function public.dashboard_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not (
    admin_can('reports') or admin_can('users') or admin_can('orders') or
    admin_can('deposits') or admin_can('ads') or admin_can('catalog') or
    admin_can('chats') or admin_can('notifications') or admin_can('settings')
  ) then
    raise exception 'ليس لديك صلاحية';
  end if;
  return jsonb_build_object(
    'users', (select count(*) from users),
    'pending_users', (select count(*) from users where status = 'pending'),
    'balances', (select coalesce(sum(balance), 0) from users),
    'pending_requests', (select count(*) from service_requests where status = 'pending'),
    'pending_deposits', (select count(*) from deposit_requests where status = 'pending'),
    'today_ops', (select count(*) from transactions where created_at >= date_trunc('day', now())),
    'today_sales', (select coalesce(sum(charged), 0) from transactions
                    where type in ('topup','wifi') and status = 'success' and created_at >= date_trunc('day', now())),
    'month_sales', (select coalesce(sum(charged), 0) from transactions
                    where type in ('topup','wifi') and status = 'success' and created_at >= date_trunc('month', now()))
  );
end $$;

-- ---------------------------------------------------------------------------
-- توثيق الهوية: العميل يرفع/يعيد رفع بطاقته أو جوازه
-- ---------------------------------------------------------------------------
create or replace function public.set_my_doc(p_type text, p_number text, p_image text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  update users set
    doc_type = coalesce(nullif(p_type, ''), doc_type),
    doc_number = coalesce(nullif(p_number, ''), doc_number),
    doc_image = coalesce(nullif(p_image, ''), doc_image),
    status = case when status = 'rejected' then 'pending' else status end,
    rejection_reason = case when status = 'rejected' then '' else rejection_reason end
  where id = auth.uid() and status in ('pending', 'rejected');
end $$;

-- ---------------------------------------------------------------------------
-- الدفتر المحاسبي
-- ---------------------------------------------------------------------------
create or replace function public.ledger_add(p_account text, p_credit boolean, p_amount numeric, p_note text default '')
returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_amount is null or p_amount <= 0 then raise exception 'المبلغ غير صحيح'; end if;
  update ledger_accounts
    set balance = balance + case when p_credit then p_amount else -p_amount end, updated_at = now()
    where id = p_account and user_id = auth.uid();
  if not found then raise exception 'الحساب غير موجود'; end if;
  insert into ledger_entries (account_id, user_id, is_credit, amount, note)
  values (p_account, auth.uid(), p_credit, p_amount, coalesce(p_note, ''));
end $$;

-- صلاحيات تنفيذ الدوال للمستخدمين المسجلين فقط
do $$
declare f text;
begin
  foreach f in array array[
    'buy_package(text,text,text,numeric)', 'buy_wifi_card(text,text)', 'wifi_stock(text)',
    'add_wifi_cards(text,text,text[])', 'lookup_account(integer)', 'transfer_balance(integer,numeric,text)',
    'approve_deposit(text,numeric)', 'reject_deposit(text,text)', 'admin_adjust(uuid,numeric,boolean,text)',
    'admin_update_user(uuid,text,text,numeric,jsonb,jsonb,text,text,text,text)', 'dashboard_stats()',
    'set_my_doc(text,text,text)', 'ledger_add(text,boolean,numeric,text)',
    'is_admin()', 'admin_can(text)', 'user_can(text)'
  ] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- سياسات الأمان (RLS)
-- ---------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['users','providers','packages','wifi_networks','wifi_cards','products','offers',
    'transactions','service_requests','payment_methods','deposit_requests','notifications','chats',
    'chat_messages','ledger_accounts','ledger_entries','app_settings'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;

  -- جداول الكتالوج: قراءة للجميع (المسجلين) وكتابة لصلاحية الكتالوج
  foreach t in array array['providers','packages','products','offers','payment_methods'] loop
    execute format('drop policy if exists "%1$s_read" on public.%1$I', t);
    execute format('create policy "%1$s_read" on public.%1$I for select to authenticated using (true)', t);
    execute format('drop policy if exists "%1$s_write" on public.%1$I', t);
    execute format('create policy "%1$s_write" on public.%1$I for all to authenticated using (public.admin_can(''catalog'')) with check (public.admin_can(''catalog''))', t);
  end loop;
end $$;

drop policy if exists users_read on public.users;
create policy users_read on public.users for select to authenticated
  using (id = auth.uid() or parent_id = auth.uid() or public.admin_can('users') or public.admin_can('reports'));

drop policy if exists wifi_networks_read on public.wifi_networks;
create policy wifi_networks_read on public.wifi_networks for select to authenticated using (true);
drop policy if exists wifi_networks_write on public.wifi_networks;
create policy wifi_networks_write on public.wifi_networks for all to authenticated
  using (owner_id = auth.uid() or public.admin_can('catalog'))
  with check (public.admin_can('catalog') or (owner_id = auth.uid() and public.user_can('wifiOwner')));

drop policy if exists wifi_cards_read on public.wifi_cards;
create policy wifi_cards_read on public.wifi_cards for select to authenticated
  using (owner_id = auth.uid() or public.admin_can('catalog'));
drop policy if exists wifi_cards_delete on public.wifi_cards;
create policy wifi_cards_delete on public.wifi_cards for delete to authenticated
  using ((owner_id = auth.uid() or public.admin_can('catalog')) and sold = false);

drop policy if exists transactions_read on public.transactions;
create policy transactions_read on public.transactions for select to authenticated
  using (user_id = auth.uid() or parent_id = auth.uid() or public.admin_can('reports') or public.admin_can('orders'));

drop policy if exists service_requests_read on public.service_requests;
create policy service_requests_read on public.service_requests for select to authenticated
  using (user_id = auth.uid() or public.admin_can('orders'));
drop policy if exists service_requests_insert on public.service_requests;
create policy service_requests_insert on public.service_requests for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending'
              and public.user_can(case when kind = 'game' then 'games' else 'apps' end));
drop policy if exists service_requests_update on public.service_requests;
create policy service_requests_update on public.service_requests for update to authenticated
  using (public.admin_can('orders')) with check (public.admin_can('orders'));

drop policy if exists deposit_requests_read on public.deposit_requests;
create policy deposit_requests_read on public.deposit_requests for select to authenticated
  using (user_id = auth.uid() or public.admin_can('deposits'));
drop policy if exists deposit_requests_insert on public.deposit_requests;
create policy deposit_requests_insert on public.deposit_requests for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending' and public.user_can('deposit'));

drop policy if exists notifications_read on public.notifications;
create policy notifications_read on public.notifications for select to authenticated
  using (target = 'all' or target = auth.uid()::text or public.admin_can('notifications'));
drop policy if exists notifications_write on public.notifications;
create policy notifications_write on public.notifications for all to authenticated
  using (public.admin_can('notifications')) with check (public.admin_can('notifications'));

drop policy if exists chats_all on public.chats;
create policy chats_all on public.chats for all to authenticated
  using (user_id = auth.uid() or public.admin_can('chats'))
  with check (user_id = auth.uid() or public.admin_can('chats'));

drop policy if exists chat_messages_read on public.chat_messages;
create policy chat_messages_read on public.chat_messages for select to authenticated
  using (user_id = auth.uid() or public.admin_can('chats'));
drop policy if exists chat_messages_insert on public.chat_messages;
create policy chat_messages_insert on public.chat_messages for insert to authenticated
  with check ((user_id = auth.uid() and from_admin = false) or (public.admin_can('chats') and from_admin = true));

drop policy if exists ledger_accounts_all on public.ledger_accounts;
create policy ledger_accounts_all on public.ledger_accounts for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists ledger_entries_read on public.ledger_entries;
create policy ledger_entries_read on public.ledger_entries for select to authenticated
  using (user_id = auth.uid());

drop policy if exists app_settings_read on public.app_settings;
create policy app_settings_read on public.app_settings for select to authenticated using (true);
drop policy if exists app_settings_write on public.app_settings;
create policy app_settings_write on public.app_settings for all to authenticated
  using (public.admin_can('settings') or public.admin_can('ads'))
  with check (public.admin_can('settings') or public.admin_can('ads'));

-- ---------------------------------------------------------------------------
-- تخزين صور البطائق والجوازات (خاص)
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public) values ('docs', 'docs', false)
on conflict (id) do nothing;

drop policy if exists docs_insert_own on storage.objects;
create policy docs_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'docs' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists docs_select on storage.objects;
create policy docs_select on storage.objects for select to authenticated
  using (bucket_id = 'docs' and ((storage.foldername(name))[1] = auth.uid()::text or public.admin_can('users')));

-- ---------------------------------------------------------------------------
-- التحديث الفوري (Realtime)
-- ---------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['users','transactions','deposit_requests','service_requests','notifications','chats',
    'chat_messages','ledger_accounts','ledger_entries','providers','packages','products','offers',
    'payment_methods','wifi_networks','app_settings'] loop
    begin
      execute format('alter publication supabase_realtime add table public.%I', t);
    exception when others then null;
    end;
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- بيانات أولية
-- ---------------------------------------------------------------------------
create or replace function public._c(h text) returns bigint language sql immutable as
$$ select ('x' || h)::bit(32)::bigint $$;

insert into public.app_settings (id, data) values ('app', jsonb_build_object(
  'appName', 'اليوسفي نت',
  'marquee', 'كروت شبكات الواي فاي متوفرة في التطبيق من مختلف محافظات اليمن. للبحث عن شبكات منطقتك ادخل كبينة WIFI',
  'supportPhone', '715332877', 'whatsapp', '715332877',
  'usdRate', 534, 'transferFee', 0, 'minTransfer', 100,
  'banners', jsonb_build_array('تعليمات تغذيه عبر كريمي جوال', 'تسديد فوري وتلقائي لجميع باقات الإنترنت والاتصالات'),
  'maintenance', false)) on conflict (id) do nothing;

insert into public.providers (id, name, short_name, color, prefixes, sort_order) values
  ('yemen_mobile', 'يمن موبايل', 'يمن موبايل', _c('FFC2185B'), '["77","78"]', 1),
  ('sabafon', 'سبأفون', 'سبأفون', _c('FF0D47A1'), '["71"]', 2),
  ('you', 'YOU', 'يو', _c('FFFBC02D'), '["73"]', 3),
  ('y', 'واي', 'واي', _c('FF6A1B9A'), '["70"]', 4),
  ('landline', 'الهاتف الثابت', 'ثابت', _c('FFEF6C00'), '["01","02","03","04","05","06","07"]', 5),
  ('yemen_net', 'يمن نت', 'يمن نت', _c('FF00897B'), '[]', 6),
  ('aden_net', 'عدن نت', 'عدن نت', _c('FF00ACC1'), '[]', 7),
  ('yemen_4g', 'يمن 4G', '4G', _c('FF1565C0'), '[]', 8)
on conflict (id) do nothing;

-- أسعار موثّقة فقط: يمن موبايل من الموقع الرسمي، YOU من مصدر خارجي (راجعها).
-- بقية الشركات: أضف باقاتها الحقيقية من لوحة الإدارة (انظر supabase_gateway.sql).
insert into public.packages (provider_id, name, description, price)
select * from (values
  ('yemen_mobile', 'باقة نت 150 ميجا',  'شهرية - 3G/4G', 500),
  ('yemen_mobile', 'باقة نت 300 ميجا',  'شهرية - 3G/4G', 900),
  ('yemen_mobile', 'باقة نت 450 ميجا',  'شهرية - 3G/4G', 1300),
  ('yemen_mobile', 'باقة نت 700 ميجا',  'شهرية - 3G/4G', 1800),
  ('yemen_mobile', 'باقة نت 1.5 جيجا',  'شهرية - 3G/4G', 3300),
  ('yemen_mobile', 'باقة نت 3 جيجا',    'شهرية - 3G/4G', 4500),
  ('yemen_mobile', 'باقة نت 5 جيجا',    'شهرية - 3G/4G', 7000),
  ('yemen_mobile', 'باقة نت 7 جيجا',    'شهرية - 3G/4G', 9000),
  ('yemen_mobile', 'باقة نت 15 جيجا',   'شهرية - 3G/4G', 15000),
  ('yemen_mobile', 'باقة تواصل',        '600 دقيقة + 600 رسالة محلية - 30 يوماً', 1500),
  ('you', 'باقة فورجي 9 جيجا',  'سعر موحد - راجع السعر', 3485),
  ('you', 'باقة مكس 10 جيجا',   'نت + دقائق - راجع السعر', 5990),
  ('you', 'باقة سمارت نت 20 جيجا', 'فورجي - سعر تقريبي، راجع السعر', 9680),
  ('you', 'باقة مكس الكبرى 30 جيجا', '350 دقيقة + 350 رسالة - راجع السعر', 14000),
  ('you', 'باقة سمارت نت 6 جيجا',  'شهرية - سعر تقريبي، راجع السعر', 2400),
  ('you', 'باقة سمارت نت 12 جيجا', 'شهرية - سعر تقريبي، راجع السعر', 4500),
  ('you', 'فورجي مكس الأسبوعية', '3 جيجا + 200 دقيقة + 200 رسالة - 7 أيام - سعر تقريبي', 1800),
  ('you', 'باقة التواصل الاجتماعي الشهرية', 'واتساب وفيسبوك وتويتر - سعر تقريبي', 1650),
  ('you', 'باقة واتساب بلا حدود', 'مخصصة لواتساب - سعر تقريبي', 400),
  ('sabafon', 'سبأنت 4G - 6 جيجا',  '30 يوماً - مصدر خارجي، راجع السعر', 2400),
  ('sabafon', 'سبأنت 4G - 12 جيجا', '30 يوماً - مصدر خارجي، راجع السعر', 4500),
  ('sabafon', 'باقة يابلاش الشهرية', '4 جيجا + 300 دقيقة + 300 رسالة - 30 يوماً', 2390),
  ('sabafon', 'باقة هايبرد فورجي الشهرية', '5 جيجا + دقائق + 300 رسالة - 30 يوماً', 3350)
) v(p, n, d, pr)
where not exists (select 1 from public.packages);

insert into public.payment_methods (name, description, account, color, sort_order)
select * from (values
  ('غذي حسابك مباشر (كريمي جوال)', 'خذ الرمز التعريفي من تطبيق الكريمي واملأ البيانات', '', _c('FF5E35B1'), 1),
  ('غذي حسابك مباشر (محفظة جوالي)', 'كود المبلغ خذه من تطبيق جوالي الشراء أونلاين', '', _c('FFF9A825'), 2),
  ('غذي حسابك مباشر (محفظة جيب)', 'كود المبلغ ادخل محفظة جيب الشراء أونلاين وانسخه', '', _c('FFD32F2F'), 3),
  ('غذي عبر محفظة فلوسك', 'سجل رقمك المسجل بمحفظة فلوسك والمبلغ', '', _c('FF1565C0'), 4),
  ('غذي حسابك محفظة كاش', 'تحتاج إلى تفعيل كود الشراء أول مرة من الإعدادات', '', _c('FF00695C'), 5)
) v(n, d, a, c, o)
where not exists (select 1 from public.payment_methods);

insert into public.products (id, kind, name, color, id_label, sort_order) values
  ('g_freefire', 'game', 'فري فاير', _c('FFE65100'), 'ID اللاعب', 1),
  ('g_pubg', 'game', 'ببجي موبايل (شدات)', _c('FF283593'), 'ID اللاعب', 2),
  ('g_mlbb', 'game', 'موبايل ليجند', _c('FF6A1B9A'), 'ID اللاعب + السيرفر', 3),
  ('g_coc', 'game', 'كلاش اوف كلانس', _c('FF00838F'), 'رقم الحساب', 4),
  ('g_lords', 'game', 'جواهر لوردس موبايل', _c('FFAD1457'), 'ID اللاعب', 5),
  ('g_ludo', 'game', 'يلا لودو', _c('FF1E7B65'), 'ID اللاعب', 6),
  ('a_tiktok', 'app', 'عملات تيكتوك', _c('FF1E7B65'), 'اسم المستخدم / ID', 1),
  ('a_likee', 'app', 'لايكي Likee', _c('FFE65100'), 'ID الحساب', 2),
  ('a_bigo', 'app', 'بيجو لايف', _c('FF00ACC1'), 'ID الحساب', 3),
  ('a_imo', 'app', 'ايمو لايف', _c('FF6A1B9A'), 'ID الحساب', 4),
  ('a_yami', 'app', 'يامي ستار', _c('FFAD1457'), 'ID الحساب', 5),
  ('a_wow', 'app', 'واو شات', _c('FF283593'), 'ID الحساب', 6)
on conflict (id) do nothing;

insert into public.offers (product_id, title, note, price, price_usd)
select p.id, p.name || ' [ ' || o.q || ' ]', 'الوقت القياسي لتجهيز العملية 3-15 دقيقة', o.pr, o.usd
from public.products p
cross join (values ('110', 1300, 2.43), ('341', 3900, 7.3), ('572', 6500, 12.2), ('1166', 13000, 24.3)) as o(q, pr, usd)
where p.kind = 'game' and not exists (select 1 from public.offers);

insert into public.offers (product_id, title, note, price, price_usd)
select p.id, p.name || ' [ ' || o.q || ' ]', 'الوقت القياسي لتجهيز العملية 3-15 دقيقة', o.pr, o.usd
from public.products p
cross join (values ('200', 1297, 2.429), ('350', 2270, 4.251), ('500', 3242, 6.072), ('700', 4540, 8.501), ('1400', 8910, 16.686)) as o(q, pr, usd)
where p.kind = 'app' and not exists (select 1 from public.offers where product_id like 'a\_%');
