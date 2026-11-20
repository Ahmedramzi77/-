-- =============================================================================
-- اليوسفي نت - طبقة الربط مع شركات الاتصالات (Gateway)
-- شغّل هذا الملف في Supabase > SQL Editor *بعد* supabase_schema.sql
-- ثم انشر الدالة: supabase functions deploy topup-dispatch
-- =============================================================================

alter table public.packages     add column if not exists operator_code text default '';
alter table public.transactions add column if not exists external_ref  text default '';

-- إعدادات الربط لكل شركة. الجدول مغلق تماماً أمام التطبيق (لا توجد سياسات RLS):
-- يقرؤه فقط الـ Edge Function (service role) والدوال admin_get/set_gateway أدناه.
create table if not exists public.provider_gateway (
  provider_id   text primary key references public.providers(id) on delete cascade,
  mode          text not null default 'sandbox' check (mode in ('sandbox','live')),
  api_url       text default '',
  http_method   text default 'POST',
  headers       jsonb default '{}'::jsonb,   -- مثال: {"Authorization":"Bearer XXXX"} (سري)
  body_template text default '',             -- يدعم {{target}} {{amount}} {{code}} {{ref}}
  success_path  text default '',             -- مثال: status  أو  data.result
  success_value text default '',             -- مثال: OK  أو  0
  ref_path      text default '',             -- مسار رقم العملية عند الشركة
  message_path  text default '',             -- مسار رسالة الخطأ
  timeout_sec   integer default 25,
  updated_at    timestamptz default now()
);
alter table public.provider_gateway enable row level security;
revoke all on public.provider_gateway from anon, authenticated;

-- ---------------------------------------------------------------------------
-- شراء باقة / سداد:
--   وضع sandbox (افتراضي): خصم فوري + نجاح فوري (تسجيل محاسبي فقط - لا يصل شحن حقيقي)
--   وضع live: خصم + عملية "pending" ثم يرسلها الـ Edge Function للشركة ويحسم النتيجة
-- ---------------------------------------------------------------------------
create or replace function public.buy_package(
  p_provider text, p_package text, p_target text, p_amount numeric default 0
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  u users; prov providers; pkg packages; gw provider_gateway;
  v_amount numeric; v_comm numeric; v_charged numeric; v_after numeric; v_id text; v_title text;
  v_pkg_name text := ''; v_code text := ''; v_live boolean; v_status text;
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
    v_amount := pkg.price; v_pkg_name := pkg.name; v_code := coalesce(pkg.operator_code, '');
    v_title := prov.name || ' - ' || pkg.name;
  else
    if not prov.allow_custom_amount then raise exception 'هذه الشركة لا تقبل مبلغاً مفتوحاً'; end if;
    v_amount := coalesce(p_amount, 0);
    if v_amount < prov.min_amount then
      raise exception 'الحد الأدنى للسداد % ريال', prov.min_amount;
    end if;
    v_title := 'سداد ' || prov.name;
  end if;

  select * into gw from provider_gateway where provider_id = p_provider;
  v_live := found and gw.mode = 'live' and coalesce(gw.api_url, '') <> '';
  v_status := case when v_live then 'pending' else 'success' end;

  v_comm := round(v_amount * coalesce(u.commission_rate, 0) / 100, 2);
  v_charged := v_amount - v_comm;
  if u.balance < v_charged then raise exception 'رصيدك غير كافٍ'; end if;
  v_after := u.balance - v_charged;
  update users set balance = v_after where id = u.id;

  v_id := _log_txn(u.id, 'topup', v_status, v_title, trim(p_target), v_amount, v_charged, v_comm, v_after,
                   '', null,
                   jsonb_build_object('provider', prov.name, 'provider_id', prov.id, 'package', v_pkg_name,
                                      'operator_code', v_code, 'live', v_live));
  return jsonb_build_object('txn_id', v_id, 'balance', v_after, 'status', v_status);
end $$;

-- ---------------------------------------------------------------------------
-- حجز العملية للإرسال (يمنع الإرسال المزدوج للشركة)
-- ---------------------------------------------------------------------------
create or replace function public._claim_topup(p_txn text) returns boolean
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update transactions
     set details = coalesce(details, '{}'::jsonb) || jsonb_build_object('claimed_at', now())
   where id = p_txn and type in ('topup','wifi','game','app') and status = 'pending'
     and coalesce(details ->> 'claimed_at', '') = '';
  get diagnostics n = row_count;
  return n = 1;
end $$;

-- ---------------------------------------------------------------------------
-- حسم النتيجة: نجاح -> success | فشل -> failed + استرجاع المبلغ للعميل (مرة واحدة فقط)
-- ---------------------------------------------------------------------------
create or replace function public._finalize_topup(p_txn text, p_ok boolean, p_ref text, p_msg text)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare t transactions; v_bal numeric;
begin
  select * into t from transactions where id = p_txn and type = 'topup' for update;
  if not found then raise exception 'العملية غير موجودة'; end if;
  if t.status <> 'pending' then
    return jsonb_build_object('status', t.status, 'already', true);
  end if;
  if p_ok then
    update transactions set status = 'success', external_ref = coalesce(p_ref, ''),
           admin_note = coalesce(p_msg, '') where id = p_txn;
    return jsonb_build_object('status', 'success', 'ref', coalesce(p_ref, ''));
  end if;
  update users set balance = balance + t.charged where id = t.user_id returning balance into v_bal;
  update transactions set status = 'failed',
         admin_note = left('فشل التسديد وتم استرجاع المبلغ' ||
                           case when coalesce(p_msg, '') <> '' then ': ' || p_msg else '' end, 300)
   where id = p_txn;
  return jsonb_build_object('status', 'failed', 'balance', v_bal, 'message', coalesce(p_msg, ''));
end $$;

-- حسم يدوي من الإدارة للعمليات المعلّقة (مثلاً بعد انقطاع الاتصال بالشركة وتأكدك من النتيجة)
create or replace function public.admin_resolve_topup(p_txn text, p_ok boolean, p_note text default '')
returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not (is_admin() or admin_can('orders') or admin_can('reports')) then raise exception 'ليس لديك صلاحية حسم العمليات'; end if;
  return _finalize_topup(p_txn, p_ok, 'manual', p_note);
end $$;

-- ---------------------------------------------------------------------------
-- إعدادات الربط (للمدير فقط). الهيدرز (المفاتيح) لا تُرجَع أبداً للتطبيق.
-- ---------------------------------------------------------------------------
create or replace function public.admin_get_gateway(p_provider text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g provider_gateway;
begin
  if not is_admin() then raise exception 'للمدير فقط'; end if;
  select * into g from provider_gateway where provider_id = p_provider;
  if not found then
    return jsonb_build_object('mode', 'sandbox', 'api_url', '', 'http_method', 'POST', 'has_headers', false,
      'body_template', '', 'success_path', '', 'success_value', '', 'ref_path', '', 'message_path', '',
      'timeout_sec', 25);
  end if;
  return jsonb_build_object('mode', g.mode, 'api_url', g.api_url, 'http_method', g.http_method,
    'has_headers', coalesce(g.headers, '{}'::jsonb) <> '{}'::jsonb, 'body_template', g.body_template,
    'success_path', g.success_path, 'success_value', g.success_value, 'ref_path', g.ref_path,
    'message_path', g.message_path, 'timeout_sec', g.timeout_sec);
end $$;

-- p_headers = null  => إبقاء الهيدرز القديمة كما هي
create or replace function public.admin_set_gateway(
  p_provider text, p_mode text, p_api_url text, p_http_method text, p_headers jsonb,
  p_body_template text, p_success_path text, p_success_value text, p_ref_path text,
  p_message_path text, p_timeout integer
) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'للمدير فقط'; end if;
  if p_mode = 'live' and coalesce(trim(p_api_url), '') = '' then
    raise exception 'أدخل رابط API قبل تفعيل الوضع الحقيقي';
  end if;
  insert into provider_gateway (provider_id, mode, api_url, http_method, headers, body_template,
                                success_path, success_value, ref_path, message_path, timeout_sec, updated_at)
  values (p_provider, p_mode, trim(p_api_url), upper(coalesce(p_http_method, 'POST')),
          coalesce(p_headers, '{}'::jsonb), coalesce(p_body_template, ''), coalesce(p_success_path, ''),
          coalesce(p_success_value, ''), coalesce(p_ref_path, ''), coalesce(p_message_path, ''),
          greatest(5, least(coalesce(p_timeout, 25), 60)), now())
  on conflict (provider_id) do update set
    mode = excluded.mode, api_url = excluded.api_url, http_method = excluded.http_method,
    headers = case when p_headers is null then provider_gateway.headers else excluded.headers end,
    body_template = excluded.body_template, success_path = excluded.success_path,
    success_value = excluded.success_value, ref_path = excluded.ref_path,
    message_path = excluded.message_path, timeout_sec = excluded.timeout_sec, updated_at = now();
end $$;

-- ---------------------------------------------------------------------------
-- الصلاحيات
-- ---------------------------------------------------------------------------
revoke all on function public._claim_topup(text) from public, anon, authenticated;
revoke all on function public._finalize_topup(text,boolean,text,text) from public, anon, authenticated;
grant execute on function public._claim_topup(text) to service_role;
grant execute on function public._finalize_topup(text,boolean,text,text) to service_role;

revoke all on function public.admin_resolve_topup(text,boolean,text) from public, anon;
revoke all on function public.admin_get_gateway(text) from public, anon;
revoke all on function public.admin_set_gateway(text,text,text,text,jsonb,text,text,text,text,text,integer) from public, anon;
grant execute on function public.admin_resolve_topup(text,boolean,text) to authenticated;
grant execute on function public.admin_get_gateway(text) to authenticated;
grant execute on function public.admin_set_gateway(text,text,text,text,jsonb,text,text,text,text,text,integer) to authenticated;
revoke all on function public.buy_package(text,text,text,numeric) from public, anon;
grant execute on function public.buy_package(text,text,text,numeric) to authenticated;

-- ---------------------------------------------------------------------------
-- أسعار الباقات: أسعار موثّقة فقط
--  • يمن موبايل: من الموقع الرسمي yemenmobile.com.ye (شاملة الضرائب)
--  • YOU: من مصدر خارجي (kbeertech.com) - راجع الأسعار مع الشركة/الموزّع قبل الاعتماد
--  • بقية الشركات: لا توجد أسعار موثّقة، لذلك أُزيلت الباقات الوهمية القديمة؛
--    أضف باقاتها الحقيقية من لوحة الإدارة > الكتالوج، أو استخدم السداد بمبلغ مفتوح.
-- شغّل هذا الجزء مرة واحدة فقط.
-- =============================================================================
delete from public.packages
 where name in ('باقة مزايا الشهرية','باقة نت 4G - 6 جيجا','باقة فورجي الأسبوعية',
                'باقة سبأفون الشهرية','باقة نت 3 جيجا','باقة يو الذهبية','باقة يو نت 5 جيجا',
                'باقة واي الشهرية','ADSL - 512 كيلو','ADSL - 1 ميجا','عدن نت 20 جيجا','يمن 4G - 15 جيجا');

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
  ('you', 'باقة فورجي 9 جيجا',  'سعر موحد - مصدر خارجي، راجع السعر', 3485),
  ('you', 'باقة مكس 10 جيجا',   'نت + دقائق - مصدر خارجي، راجع السعر', 5990),
  ('you', 'باقة سمارت نت 20 جيجا', 'فورجي - سعر تقريبي، راجع السعر', 9680),
  ('you', 'باقة مكس الكبرى 30 جيجا', '350 دقيقة + 350 رسالة - مصدر خارجي، راجع السعر', 14000),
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
where not exists (select 1 from public.packages x where x.provider_id = v.p and x.name = v.n);

-- =============================================================================
-- بوابة التغذية الفورية التلقائية (بنك الكريمي "حاسب" والمحافظ الإلكترونية)
-- انشر الدالة المرافقة: supabase functions deploy deposit-dispatch
-- =============================================================================
alter table public.payment_methods add column if not exists auto_mode boolean default false;

create table if not exists public.deposit_gateway (
  method_id     text primary key references public.payment_methods(id) on delete cascade,
  mode          text not null default 'manual' check (mode in ('manual','live')),
  gateway_type  text not null default 'kuraimi' check (gateway_type in ('kuraimi','wallet','custom')),
  api_url       text default '',
  merchant_user text default '',
  merchant_pass text default '',
  currency_zone text default 'YER',
  headers       jsonb default '{}'::jsonb,
  body_template text default '',
  success_path  text default 'Code',
  success_value text default '1',
  ref_path      text default 'Data.TransactionID',
  message_path  text default 'Message',
  timeout_sec   integer default 25,
  updated_at    timestamptz default now()
);
alter table public.deposit_gateway enable row level security;
revoke all on public.deposit_gateway from anon, authenticated;

-- قراءة إعدادات بوابة التغذية (للمدير فقط - لا يُرجَع السر)
create or replace function public.admin_get_deposit_gateway(p_method text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare g deposit_gateway;
begin
  if not is_admin() then raise exception 'للمدير فقط'; end if;
  select * into g from deposit_gateway where method_id = p_method;
  if not found then
    return jsonb_build_object(
      'mode', 'manual', 'gateway_type', 'kuraimi', 'api_url', '', 'merchant_user', '',
      'currency_zone', 'YER', 'has_secret', false, 'body_template', '',
      'success_path', 'Code', 'success_value', '1',
      'ref_path', 'Data.TransactionID', 'message_path', 'Message', 'timeout_sec', 25
    );
  end if;
  return jsonb_build_object(
    'mode', g.mode, 'gateway_type', g.gateway_type, 'api_url', g.api_url,
    'merchant_user', g.merchant_user, 'currency_zone', g.currency_zone,
    'has_secret', (coalesce(g.merchant_pass, '') <> '' or coalesce(g.headers, '{}'::jsonb) <> '{}'::jsonb),
    'body_template', g.body_template, 'success_path', g.success_path,
    'success_value', g.success_value, 'ref_path', g.ref_path,
    'message_path', g.message_path, 'timeout_sec', g.timeout_sec
  );
end $$;

-- حفظ إعدادات بوابة التغذية (كلمة المرور أو الهيدرز الفارغة تبقى كما هي)
create or replace function public.admin_set_deposit_gateway(
  p_method text, p_mode text, p_gateway_type text, p_api_url text,
  p_merchant_user text, p_merchant_pass text, p_currency_zone text,
  p_headers jsonb, p_body_template text, p_success_path text, p_success_value text,
  p_ref_path text, p_message_path text, p_timeout integer
) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'للمدير فقط'; end if;
  if p_mode = 'live' and coalesce(trim(p_api_url), '') = '' then
    raise exception 'أدخل رابط API قبل تفعيل التغذية التلقائية';
  end if;
  insert into deposit_gateway (
    method_id, mode, gateway_type, api_url, merchant_user, merchant_pass,
    currency_zone, headers, body_template, success_path, success_value,
    ref_path, message_path, timeout_sec, updated_at
  )
  values (
    p_method, p_mode, coalesce(nullif(p_gateway_type, ''), 'kuraimi'), trim(p_api_url),
    trim(coalesce(p_merchant_user, '')), coalesce(p_merchant_pass, ''),
    coalesce(nullif(trim(p_currency_zone), ''), 'YER'),
    coalesce(p_headers, '{}'::jsonb), coalesce(p_body_template, ''),
    coalesce(p_success_path, 'Code'), coalesce(p_success_value, '1'),
    coalesce(p_ref_path, 'Data.TransactionID'), coalesce(p_message_path, 'Message'),
    greatest(5, least(coalesce(p_timeout, 25), 60)), now()
  )
  on conflict (method_id) do update set
    mode = excluded.mode,
    gateway_type = excluded.gateway_type,
    api_url = excluded.api_url,
    merchant_user = excluded.merchant_user,
    merchant_pass = case when coalesce(p_merchant_pass, '') = '' then deposit_gateway.merchant_pass else excluded.merchant_pass end,
    currency_zone = excluded.currency_zone,
    headers = case when p_headers is null then deposit_gateway.headers else excluded.headers end,
    body_template = excluded.body_template,
    success_path = excluded.success_path,
    success_value = excluded.success_value,
    ref_path = excluded.ref_path,
    message_path = excluded.message_path,
    timeout_sec = excluded.timeout_sec,
    updated_at = now();

  update public.payment_methods set auto_mode = (p_mode = 'live') where id = p_method;
end $$;

-- بدء طلب تغذية تلقائية (يسجّل الطلب بحالة pending تمهيداً لاستدعاء Edge Function)
create or replace function public.init_auto_deposit(
  p_method text, p_amount numeric, p_customer_id text, p_code text
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u users; m payment_methods; gw deposit_gateway; v_id text;
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول'; end if;
  if not user_can('deposit') then raise exception 'ليس لديك صلاحية التغذية'; end if;
  select * into u from users where id = auth.uid();
  if u.status <> 'active' then raise exception 'حسابك غير فعال'; end if;
  select * into m from payment_methods where id = p_method and active;
  if not found then raise exception 'طريقة التغذية غير متوفرة'; end if;
  if coalesce(p_amount, 0) <= 0 then raise exception 'أدخل مبلغاً صحيحاً'; end if;
  if coalesce(trim(p_customer_id), '') = '' or coalesce(trim(p_code), '') = '' then
    raise exception 'أدخل رقم الحساب/المميز والرمز التعريفي';
  end if;

  select * into gw from deposit_gateway where method_id = p_method;
  v_id := gen_random_uuid()::text;
  insert into deposit_requests (
    id, user_id, user_name, account_number, method_id, method_name,
    amount, reference, sender_name, status, admin_note
  ) values (
    v_id, u.id, u.name, u.account_number, m.id, m.name,
    p_amount, trim(p_customer_id), u.name, 'pending', ''
  );
  return jsonb_build_object('dep_id', v_id, 'mode', coalesce(gw.mode, 'manual'));
end $$;

-- حسم طلب التغذية التلقائية (يُستدعى من service_role في Edge Function فقط)
create or replace function public._finalize_auto_deposit(
  p_dep text, p_ok boolean, p_ref text, p_msg text
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r deposit_requests; v_after numeric;
begin
  select * into r from deposit_requests where id = p_dep for update;
  if not found then raise exception 'طلب التغذية غير موجود'; end if;
  if r.status <> 'pending' then
    return jsonb_build_object('status', r.status, 'already', true);
  end if;
  if p_ok then
    update users set balance = balance + r.amount where id = r.user_id returning balance into v_after;
    update deposit_requests
       set status = 'success',
           reference = coalesce(nullif(trim(p_ref), ''), reference),
           admin_note = 'تغذية تلقائية عبر API'
     where id = p_dep;
    perform _log_txn(
      r.user_id, 'deposit', 'success', 'تغذية عبر ' || r.method_name,
      coalesce(nullif(trim(p_ref), ''), r.reference),
      r.amount, r.amount, 0, v_after, 'تغذية فورية تلقائية', null,
      jsonb_build_object('dep_id', r.id, 'auto', true)
    );
    return jsonb_build_object('status', 'success', 'balance', v_after, 'ref', coalesce(p_ref, ''));
  end if;

  update deposit_requests
     set status = 'failed',
         admin_note = left(coalesce(nullif(p_msg, ''), 'فشل التحقق من الكود'), 300)
   where id = p_dep;
  return jsonb_build_object('status', 'failed', 'message', coalesce(p_msg, ''));
end $$;

revoke all on function public._finalize_auto_deposit(text,boolean,text,text) from public, anon, authenticated;
grant execute on function public._finalize_auto_deposit(text,boolean,text,text) to service_role;

revoke all on function public.admin_get_deposit_gateway(text) from public, anon;
revoke all on function public.admin_set_deposit_gateway(text,text,text,text,text,text,text,jsonb,text,text,text,text,text,integer) from public, anon;
revoke all on function public.init_auto_deposit(text,numeric,text,text) from public, anon;

grant execute on function public.admin_get_deposit_gateway(text) to authenticated;
grant execute on function public.admin_set_deposit_gateway(text,text,text,text,text,text,text,jsonb,text,text,text,text,text,integer) to authenticated;
grant execute on function public.init_auto_deposit(text,numeric,text,text) to authenticated;

-- =============================================================================
-- بوابة صنعاء كاش المتكاملة (SanaaCash API Integration)
-- الاتصالات + الإنترنت + عدن نت + يمن 4G + واي فاي + الألعاب والبطاقات + Webhook
-- =============================================================================
create sequence if not exists public.sanaacash_trans_seq start 100001;

alter table public.products add column if not exists service_code text default '';
alter table public.offers   add column if not exists operator_code text default '';

create table if not exists public.sanaacash_config (
  id              text primary key default 'default',
  base_url        text not null default 'https://sanaacash.yrbso.net/api/yr/',
  server_ip       text not null default '185.11.8.122',
  userid          text not null default '733957912',
  username        text not null default '733957912',
  password        text not null default 'ahmed220033',
  live_mode       boolean not null default true,
  webhook_secret  text not null default '',
  last_balance    numeric(14,2) default 0,
  last_balance_at timestamptz,
  updated_at      timestamptz default now()
);
alter table public.sanaacash_config enable row level security;
revoke all on public.sanaacash_config from anon, authenticated;

insert into public.sanaacash_config (id, base_url, server_ip, userid, username, password, live_mode)
values ('default', 'https://sanaacash.yrbso.net/api/yr/', '185.11.8.122', '733957912', '733957912', 'ahmed220033', true)
on conflict (id) do update set
  base_url  = excluded.base_url,
  server_ip = excluded.server_ip,
  userid    = excluded.userid,
  username  = excluded.username,
  password  = excluded.password,
  live_mode = excluded.live_mode,
  updated_at = now();

create table if not exists public.sanaacash_transactions (
  trans_id       text primary key,
  txn_id         text references public.transactions(id) on delete set null,
  user_id        uuid not null,
  service        text not null,
  action         text not null default 'bill',
  mobile         text not null default '',
  amount         numeric(14,2) not null default 0,
  charged        numeric(14,2) not null default 0,
  operator_code  text default '',
  request_params jsonb default '{}'::jsonb,
  token_used     text default '',
  backpass       text not null default '',
  status         text not null default 'pending' check (status in ('pending','success','failed')),
  result_code    text default '',
  result_desc    text default '',
  is_done        integer default 0,
  is_ban         integer default 0,
  external_seq   text default '',
  card_number    text default '',
  card_password  text default '',
  refunded       boolean not null default false,
  raw_response   jsonb default '{}'::jsonb,
  created_at     timestamptz default now(),
  updated_at     timestamptz default now()
);
create index if not exists sanaacash_txns_user_idx on public.sanaacash_transactions (user_id, created_at desc);
create index if not exists sanaacash_txns_status_idx on public.sanaacash_transactions (status, created_at desc);
create index if not exists sanaacash_txns_txn_idx on public.sanaacash_transactions (txn_id);

alter table public.sanaacash_transactions enable row level security;

create policy sanaacash_txns_read on public.sanaacash_transactions for select to authenticated
  using (user_id = auth.uid() or public.admin_can('reports') or public.admin_can('orders') or public.admin_can('catalog'));

do $$
begin
  execute 'alter publication supabase_realtime add table public.sanaacash_transactions';
exception when others then null;
end $$;

-- خوارزمية توليد التوكن الإجبارية في صنعاء كاش:
-- hashPassword = md5(Password)
-- token = md5(hashPassword + transid + Username + mobile)
create or replace function public.sanaacash_generate_token(p_transid text, p_mobile text)
returns text
language plpgsql stable security definer set search_path = public as $$
declare
  cfg sanaacash_config;
  v_hash_pass text;
  v_raw text;
begin
  select * into cfg from sanaacash_config where id = 'default';
  if not found then raise exception 'إعدادات صنعاء كاش غير موجودة'; end if;
  v_hash_pass := md5(coalesce(cfg.password, ''));
  v_raw := v_hash_pass || coalesce(p_transid, '') || coalesce(cfg.username, '') || coalesce(p_mobile, '');
  return md5(v_raw);
end $$;
revoke all on function public.sanaacash_generate_token(text,text) from public, anon, authenticated;
grant execute on function public.sanaacash_generate_token(text,text) to service_role;

create or replace function public._next_sanaacash_transid()
returns text
language sql security definer set search_path = public as $$
  select nextval('public.sanaacash_trans_seq')::text;
$$;
revoke all on function public._next_sanaacash_transid() from public, anon, authenticated;
grant execute on function public._next_sanaacash_transid() to service_role;

-- دالة تنفيذ الشراء/السداد المشتركة (تدعم جميع خيارات صنعاء كاش)
create or replace function public._execute_buy_package(
  p_provider text, p_package text, p_target text, p_amount numeric default 0, p_options jsonb default '{}'::jsonb
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  u users; prov providers; pkg packages; gw provider_gateway; sc sanaacash_config;
  v_amount numeric; v_comm numeric; v_charged numeric; v_after numeric; v_id text; v_title text;
  v_pkg_name text := ''; v_code text := ''; v_live boolean := false; v_use_sanaa boolean := false;
  v_status text; v_trans_id text := ''; v_backpass text := '';
  v_service text := ''; v_action text := 'bill';
  v_opts jsonb := coalesce(p_options, '{}'::jsonb);
  v_north boolean := coalesce((v_opts ->> 'north_gateway')::boolean, true);
  v_line_type text := coalesce(nullif(v_opts ->> 'line_type', ''), 'prepaid');
  v_yem4g_type text := coalesce(nullif(v_opts ->> 'yem4g_type', ''), '2');
  v_solfa text := coalesce(nullif(v_opts ->> 'solfa', ''), 'N');
  v_method text := coalesce(nullif(v_opts ->> 'method', ''), 'New');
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
    v_amount := pkg.price; v_pkg_name := pkg.name; v_code := coalesce(pkg.operator_code, '');
    v_title := prov.name || ' - ' || pkg.name;
  else
    if not prov.allow_custom_amount then raise exception 'هذه الشركة لا تقبل مبلغاً مفتوحاً'; end if;
    v_amount := coalesce(p_amount, 0);
    if v_amount < prov.min_amount then
      raise exception 'الحد الأدنى للسداد % ريال', prov.min_amount;
    end if;
    v_title := 'سداد ' || prov.name;
  end if;

  select * into gw from provider_gateway where provider_id = p_provider;
  if found and gw.mode = 'live' and coalesce(gw.api_url, '') <> '' then
    v_live := true;
  end if;

  select * into sc from sanaacash_config where id = 'default';
  if found and sc.live_mode and coalesce(sc.base_url, '') <> ''
     and p_provider in ('yemen_mobile','you','sabafon','y','landline','yemen_net','aden_net','yemen_4g')
     and not (gw.mode = 'live' and coalesce(gw.api_url, '') <> '') then
    v_use_sanaa := true;
    v_live := true;
  end if;

  v_status := case when v_live then 'pending' else 'success' end;
  v_comm := round(v_amount * coalesce(u.commission_rate, 0) / 100, 2);
  v_charged := v_amount - v_comm;
  if u.balance < v_charged then raise exception 'رصيدك غير كافٍ'; end if;
  v_after := u.balance - v_charged;
  update users set balance = v_after where id = u.id;

  if v_use_sanaa then
    v_trans_id := nextval('public.sanaacash_trans_seq')::text;
    v_backpass := encode(gen_random_bytes(12), 'hex');
    if p_provider = 'yemen_mobile' then
      if v_code <> '' then
        v_service := 'offeryem'; v_action := 'billoffer';
      else
        v_service := 'yem'; v_action := 'bill';
      end if;
    elsif p_provider = 'yemen_4g' then
      v_service := 'yem4g'; v_action := 'bill';
      if v_code <> '' then v_yem4g_type := '1'; end if;
    elsif p_provider = 'yemen_net' then
      v_service := 'post'; v_action := 'bill';
    elsif p_provider = 'landline' then
      v_service := 'post'; v_action := 'bill';
    elsif p_provider = 'aden_net' then
      v_service := 'adenet'; v_action := 'bill';
    elsif p_provider = 'you' then
      if v_code like 'mtn:%' or v_code = '' then
        v_service := 'mtn'; v_action := 'bill';
      else
        v_service := 'mtnoffer'; v_action := 'bill';
      end if;
    elsif p_provider = 'sabafon' then
      if v_code like 'sbayoffer:%' then
        v_service := 'sbayoffer'; v_action := 'bill';
      elsif v_code like 'sbay:%' or (v_code = '' and not v_north) then
        v_service := 'sbay'; v_action := 'bill';
      elsif v_code like 'sabaoffer:%' then
        v_service := 'sabaoffer'; v_action := 'bill';
      elsif v_code like 'sabaphone:%' then
        v_service := 'sabaphone'; v_action := 'bill';
      else
        v_service := 'sabaunits'; v_action := 'bill';
      end if;
    elsif p_provider = 'y' then
      v_service := 'why'; v_action := 'bill';
    end if;
  end if;

  v_id := _log_txn(
    u.id, 'topup', v_status, v_title, trim(p_target), v_amount, v_charged, v_comm, v_after,
    '', null,
    jsonb_build_object(
      'provider', prov.name, 'provider_id', prov.id, 'package', v_pkg_name,
      'operator_code', v_code, 'live', v_live, 'sanaacash', v_use_sanaa,
      'trans_id', v_trans_id, 'service', v_service, 'options', v_opts
    )
  );

  if v_use_sanaa then
    update public.transactions set external_ref = v_trans_id where id = v_id;
    insert into public.sanaacash_transactions (
      trans_id, txn_id, user_id, service, action, mobile, amount, charged, operator_code,
      request_params, backpass, status
    ) values (
      v_trans_id, v_id, u.id, v_service, v_action, trim(p_target), v_amount, v_charged, v_code,
      jsonb_build_object(
        'provider_id', p_provider, 'operator_code', v_code,
        'north_gateway', v_north, 'line_type', v_line_type,
        'yem4g_type', v_yem4g_type, 'solfa', v_solfa, 'method', v_method
      ),
      v_backpass, 'pending'
    );
  end if;

  return jsonb_build_object(
    'txn_id', v_id,
    'trans_id', v_trans_id,
    'balance', v_after,
    'status', v_status,
    'sanaacash', v_use_sanaa
  );
end $$;

create or replace function public.buy_package(
  p_provider text, p_package text, p_target text, p_amount numeric default 0
) returns jsonb
language sql security definer set search_path = public as $$
  select public._execute_buy_package(p_provider, p_package, p_target, p_amount, '{}'::jsonb);
$$;

create or replace function public.buy_package_v2(
  p_provider text, p_package text, p_target text, p_amount numeric default 0, p_options jsonb default '{}'::jsonb
) returns jsonb
language sql security definer set search_path = public as $$
  select public._execute_buy_package(p_provider, p_package, p_target, p_amount, p_options);
$$;

-- شراء كرت واي فاي مباشرة من بوابة صنعاء كاش
create or replace function public.init_sanaacash_wifi_bill(
  p_net_id text, p_net_name text, p_unit_id text, p_unit_name text, p_price numeric, p_mobile text default ''
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  u users; sc sanaacash_config;
  v_after numeric; v_id text; v_trans_id text; v_backpass text; v_mob text;
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول'; end if;
  if not user_can('wifi') then raise exception 'ليس لديك صلاحية شراء الكروت'; end if;
  select * into u from users where id = auth.uid() for update;
  if u.status <> 'active' then raise exception 'حسابك غير فعال'; end if;
  select * into sc from sanaacash_config where id = 'default';
  if not found or not sc.live_mode then raise exception 'بوابة واي فاي صنعاء كاش غير مفعلة'; end if;
  if coalesce(p_price, 0) <= 0 then raise exception 'سعر الفئة غير صحيح'; end if;
  if u.balance < p_price then raise exception 'رصيدك غير كافٍ'; end if;

  v_after := u.balance - p_price;
  update users set balance = v_after where id = u.id;

  v_mob := coalesce(nullif(trim(p_mobile), ''), u.phone);
  v_trans_id := nextval('public.sanaacash_trans_seq')::text;
  v_backpass := encode(gen_random_bytes(12), 'hex');

  v_id := _log_txn(
    u.id, 'wifi', 'pending', 'كرت واي فاي: ' || p_net_name || ' - ' || p_unit_name,
    v_mob, p_price, p_price, 0, v_after, '', null,
    jsonb_build_object(
      'sanaacash', true, 'service', 'wifi_bill', 'trans_id', v_trans_id,
      'wifinetwork', p_net_id, 'wifiunit', p_unit_id,
      'network_name', p_net_name, 'unit_name', p_unit_name
    )
  );
  update public.transactions set external_ref = v_trans_id where id = v_id;

  insert into public.sanaacash_transactions (
    trans_id, txn_id, user_id, service, action, mobile, amount, charged, operator_code,
    request_params, backpass, status
  ) values (
    v_trans_id, v_id, u.id, 'wifi_bill', 'bill', v_mob, p_price, p_price, p_unit_id,
    jsonb_build_object(
      'wifinetwork', p_net_id, 'wifiunit', p_unit_id,
      'network_name', p_net_name, 'unit_name', p_unit_name
    ),
    v_backpass, 'pending'
  );

  return jsonb_build_object('txn_id', v_id, 'trans_id', v_trans_id, 'balance', v_after, 'status', 'pending');
end $$;

-- شحن الألعاب والبطاقات الفوري عبر بوابة صنعاء كاش (gameswcards)
create or replace function public.init_sanaacash_game_order(
  p_product_id text, p_offer_id text, p_target text, p_extra jsonb default '{}'::jsonb
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  u users; pr products; of_row offers; sc sanaacash_config;
  v_comm numeric; v_charged numeric; v_after numeric;
  v_id text; v_trans_id text; v_backpass text; v_mob text;
  v_ex jsonb := coalesce(p_extra, '{}'::jsonb);
begin
  if auth.uid() is null then raise exception 'يجب تسجيل الدخول'; end if;
  select * into u from users where id = auth.uid() for update;
  if u.status <> 'active' then raise exception 'حسابك غير فعال'; end if;
  select * into pr from products where id = p_product_id and active;
  if not found then raise exception 'المنتج غير متوفر'; end if;
  if not user_can(case when pr.kind = 'game' then 'games' else 'apps' end) then
    raise exception 'ليس لديك صلاحية تنفيذ هذا الطلب';
  end if;
  if coalesce(trim(pr.service_code), '') = '' then
    raise exception 'هذا المنتج غير مربوط بمسار الشحن الفوري بعد';
  end if;
  select * into of_row from offers where id = p_offer_id and product_id = p_product_id and active;
  if not found then raise exception 'الفئة غير متوفرة'; end if;
  if coalesce(trim(of_row.operator_code), '') = '' then
    raise exception 'كود الفئة الموحد غير مضبوط لدى الإدارة';
  end if;
  if coalesce(trim(p_target), '') = '' then raise exception 'أدخل معرف اللاعب أو الحساب'; end if;

  select * into sc from sanaacash_config where id = 'default';
  if not found or not sc.live_mode then raise exception 'بوابة الشحن التلقائي متوقفة حالياً'; end if;

  v_comm := round(of_row.price * coalesce(u.commission_rate, 0) / 100, 2);
  v_charged := of_row.price - v_comm;
  if u.balance < v_charged then raise exception 'رصيدك غير كافٍ'; end if;
  v_after := u.balance - v_charged;
  update users set balance = v_after where id = u.id;

  v_mob := coalesce(nullif(trim(v_ex ->> 'mobile'), ''), u.phone);
  v_trans_id := nextval('public.sanaacash_trans_seq')::text;
  v_backpass := encode(gen_random_bytes(12), 'hex');

  v_id := _log_txn(
    u.id, pr.kind, 'pending', pr.name || ' - ' || of_row.title, trim(p_target),
    of_row.price, v_charged, v_comm, v_after,
    coalesce(v_ex ->> 'note', ''), null,
    jsonb_build_object(
      'sanaacash', true, 'service', 'gameswcards', 'trans_id', v_trans_id,
      'type', pr.service_code, 'uniqcode', of_row.operator_code,
      'product_name', pr.name, 'offer_title', of_row.title
    )
  );
  update public.transactions set external_ref = v_trans_id where id = v_id;

  insert into public.sanaacash_transactions (
    trans_id, txn_id, user_id, service, action, mobile, amount, charged, operator_code,
    request_params, backpass, status
  ) values (
    v_trans_id, v_id, u.id, 'gameswcards', 'bill', v_mob, of_row.price, v_charged, of_row.operator_code,
    jsonb_build_object(
      'type', pr.service_code,
      'uniqcode', of_row.operator_code,
      'playerid', trim(p_target),
      'playername', coalesce(v_ex ->> 'playername', ''),
      'zoneid', coalesce(v_ex ->> 'zoneid', ''),
      'email', coalesce(v_ex ->> 'email', '')
    ),
    v_backpass, 'pending'
  );

  return jsonb_build_object('txn_id', v_id, 'trans_id', v_trans_id, 'balance', v_after, 'status', 'pending');
end $$;

-- حسم عمليات صنعاء كاش وإدارة الإرجاع التلقائي عند الفشل/الحظر
create or replace function public._finalize_sanaacash_txn(
  p_trans_id text,
  p_status text,
  p_result_code text default '',
  p_result_desc text default '',
  p_is_done integer default 0,
  p_is_ban integer default 0,
  p_seq text default '',
  p_card_num text default '',
  p_card_pass text default '',
  p_raw jsonb default '{}'::jsonb
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  st sanaacash_transactions;
  t transactions;
  v_bal numeric;
  v_card_full text := '';
  v_was_pending boolean;
begin
  select * into st from sanaacash_transactions where trans_id = p_trans_id for update;
  if not found then
    return jsonb_build_object('found', false, 'status', 'not_found');
  end if;
  v_was_pending := (st.status = 'pending');

  if st.txn_id is not null then
    select * into t from transactions where id = st.txn_id for update;
  end if;

  if st.status = 'failed' and st.refunded then
    return jsonb_build_object('status', 'failed', 'already', true, 'refunded', true);
  end if;

  if st.status = 'success' and p_status <> 'failed' then
    return jsonb_build_object('status', 'success', 'already', true);
  end if;

  if p_status = 'pending' then
    update sanaacash_transactions set
      result_code  = coalesce(nullif(p_result_code, ''), result_code),
      result_desc  = coalesce(nullif(p_result_desc, ''), result_desc),
      raw_response = coalesce(p_raw, raw_response),
      updated_at   = now()
    where trans_id = p_trans_id;
    if st.txn_id is not null then
      update transactions set
        admin_note = left(coalesce(nullif(p_result_desc, ''), 'قيد المعالجة لدى المزود'), 300)
      where id = st.txn_id and status = 'pending';
    end if;
    return jsonb_build_object('status', 'pending', 'trans_id', p_trans_id);
  end if;

  if p_status = 'success' then
    if coalesce(trim(p_card_num), '') <> '' then
      v_card_full := case
        when coalesce(trim(p_card_pass), '') <> ''
          then trim(p_card_num) || ' | الرقم السري: ' || trim(p_card_pass)
        else trim(p_card_num)
      end;
    end if;

    update sanaacash_transactions set
      status       = 'success',
      result_code  = coalesce(nullif(p_result_code, ''), result_code),
      result_desc  = coalesce(nullif(p_result_desc, ''), 'success'),
      is_done      = greatest(coalesce(p_is_done, 0), 1),
      is_ban       = 0,
      external_seq = coalesce(nullif(p_seq, ''), external_seq),
      card_number  = coalesce(nullif(p_card_num, ''), card_number),
      card_password= coalesce(nullif(p_card_pass, ''), card_password),
      raw_response = coalesce(p_raw, raw_response),
      updated_at   = now()
    where trans_id = p_trans_id;

    if st.txn_id is not null then
      update transactions set
        status       = 'success',
        external_ref = coalesce(nullif(p_seq, ''), p_trans_id),
        card_code    = coalesce(nullif(v_card_full, ''), card_code),
        admin_note   = left(coalesce(nullif(p_result_desc, ''), 'تم التنفيذ بنجاح'), 300)
      where id = st.txn_id;
    end if;

    return jsonb_build_object(
      'status', 'success',
      'trans_id', p_trans_id,
      'ref', coalesce(nullif(p_seq, ''), p_trans_id),
      'card_number', coalesce(p_card_num, ''),
      'card_password', coalesce(p_card_pass, '')
    );
  end if;

  -- فشل أو حظر/إلغاء (10xx أو action=ban أو isBan=1) -> إرجاع المبلغ فوراً لمحفظة المستخدم
  if not st.refunded and st.txn_id is not null and t.id is not null and t.charged > 0 then
    update users set balance = balance + t.charged where id = t.user_id returning balance into v_bal;
    update sanaacash_transactions set
      status       = 'failed',
      result_code  = coalesce(nullif(p_result_code, ''), result_code),
      result_desc  = coalesce(nullif(p_result_desc, ''), 'فشل التنفيذ'),
      is_done      = 0,
      is_ban       = coalesce(p_is_ban, 0),
      refunded     = true,
      raw_response = coalesce(p_raw, raw_response),
      updated_at   = now()
    where trans_id = p_trans_id;

    update transactions set
      status     = 'failed',
      admin_note = left('تم الإلغاء وإرجاع ' || t.charged::text || ' ريال لمحفظتك' ||
                        case when coalesce(p_result_desc, '') <> '' then ' (' || p_result_desc || ')' else '' end, 300)
    where id = st.txn_id;

    if not v_was_pending or coalesce(p_is_ban, 0) = 1 then
      insert into public.notifications (title, body, target)
      values (
        'استرجاع مبلغ عملية ملغاة #' || p_trans_id,
        'تم إلغاء العملية (' || t.title || ') للرقم ' || t.target || ' واسترجاع ' || t.charged::text || ' ريال إلى رصيدك تلقائياً. السبب: ' || coalesce(p_result_desc, ''),
        t.user_id::text
      );
    end if;

    return jsonb_build_object('status', 'failed', 'refunded', true, 'balance', v_bal, 'trans_id', p_trans_id);
  end if;

  update sanaacash_transactions set
    status       = 'failed',
    result_code  = coalesce(nullif(p_result_code, ''), result_code),
    result_desc  = coalesce(nullif(p_result_desc, ''), 'فشل التنفيذ'),
    is_ban       = coalesce(p_is_ban, 0),
    raw_response = coalesce(p_raw, raw_response),
    updated_at   = now()
  where trans_id = p_trans_id;

  return jsonb_build_object('status', 'failed', 'refunded', st.refunded, 'trans_id', p_trans_id);
end $$;

-- إعدادات صنعاء كاش للمدير فقط
create or replace function public.admin_get_sanaacash_config() returns jsonb
language plpgsql security definer set search_path = public as $$
declare cfg sanaacash_config;
begin
  if not is_admin() then raise exception 'للمدير فقط'; end if;
  select * into cfg from sanaacash_config where id = 'default';
  if not found then
    return jsonb_build_object(
      'base_url', 'https://sanaacash.yrbso.net/api/yr/',
      'server_ip', '185.11.8.122',
      'userid', '733957912',
      'username', '733957912',
      'live_mode', true,
      'has_password', true,
      'last_balance', 0,
      'last_balance_at', null
    );
  end if;
  return jsonb_build_object(
    'base_url', cfg.base_url,
    'server_ip', cfg.server_ip,
    'userid', cfg.userid,
    'username', cfg.username,
    'live_mode', cfg.live_mode,
    'has_password', coalesce(cfg.password, '') <> '',
    'last_balance', coalesce(cfg.last_balance, 0),
    'last_balance_at', cfg.last_balance_at
  );
end $$;

create or replace function public.admin_set_sanaacash_config(
  p_base_url text, p_server_ip text, p_userid text, p_username text, p_password text, p_live_mode boolean
) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'للمدير فقط'; end if;
  if coalesce(trim(p_base_url), '') = '' or coalesce(trim(p_userid), '') = '' or coalesce(trim(p_username), '') = '' then
    raise exception 'أدخل الرابط ورقم الحساب واسم المستخدم';
  end if;
  insert into sanaacash_config (id, base_url, server_ip, userid, username, password, live_mode, updated_at)
  values (
    'default',
    trim(p_base_url),
    trim(coalesce(p_server_ip, '')),
    trim(p_userid),
    trim(p_username),
    coalesce(nullif(p_password, ''), 'ahmed220033'),
    coalesce(p_live_mode, true),
    now()
  )
  on conflict (id) do update set
    base_url   = excluded.base_url,
    server_ip  = excluded.server_ip,
    userid     = excluded.userid,
    username   = excluded.username,
    password   = case when coalesce(p_password, '') = '' then sanaacash_config.password else excluded.password end,
    live_mode  = excluded.live_mode,
    updated_at = now();
end $$;

revoke all on function public._execute_buy_package(text,text,text,numeric,jsonb) from public, anon, authenticated;
revoke all on function public._finalize_sanaacash_txn(text,text,text,text,integer,integer,text,text,text,jsonb) from public, anon, authenticated;
grant execute on function public._finalize_sanaacash_txn(text,text,text,text,integer,integer,text,text,text,jsonb) to service_role;

revoke all on function public.buy_package_v2(text,text,text,numeric,jsonb) from public, anon;
revoke all on function public.init_sanaacash_wifi_bill(text,text,text,text,numeric,text) from public, anon;
revoke all on function public.init_sanaacash_game_order(text,text,text,jsonb) from public, anon;
revoke all on function public.admin_get_sanaacash_config() from public, anon;
revoke all on function public.admin_set_sanaacash_config(text,text,text,text,text,boolean) from public, anon;

grant execute on function public.buy_package_v2(text,text,text,numeric,jsonb) to authenticated;
grant execute on function public.init_sanaacash_wifi_bill(text,text,text,text,numeric,text) to authenticated;
grant execute on function public.init_sanaacash_game_order(text,text,text,jsonb) to authenticated;
grant execute on function public.admin_get_sanaacash_config() to authenticated;
grant execute on function public.admin_set_sanaacash_config(text,text,text,text,text,boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- تزويد الكتالوج بأكواد الربط الرسمية لـ SanaaCash (يمن موبايل، عدن نت، يو، سبأفون، واي، والألعاب)
-- ---------------------------------------------------------------------------
update public.providers set prefixes = '["79"]', allow_custom_amount = true where id = 'aden_net';
update public.providers set prefixes = '["10"]', allow_custom_amount = true where id = 'yemen_4g';

-- يمن موبايل: تحديث الأكواد الرسمية (offeryem) على الباقات الحالية
update public.packages set operator_code = 'A69329' where provider_id = 'yemen_mobile' and name = 'باقة نت 150 ميجا';
update public.packages set operator_code = 'A69330' where provider_id = 'yemen_mobile' and name = 'باقة نت 300 ميجا';
update public.packages set operator_code = 'A69331' where provider_id = 'yemen_mobile' and name = 'باقة نت 450 ميجا';
update public.packages set operator_code = 'A69338' where provider_id = 'yemen_mobile' and name = 'باقة نت 700 ميجا';
update public.packages set operator_code = 'A69339' where provider_id = 'yemen_mobile' and name = 'باقة نت 1.5 جيجا';
update public.packages set operator_code = 'A69340' where provider_id = 'yemen_mobile' and name = 'باقة نت 3 جيجا';
update public.packages set operator_code = 'A69341' where provider_id = 'yemen_mobile' and name = 'باقة نت 5 جيجا';
update public.packages set operator_code = 'A69342' where provider_id = 'yemen_mobile' and name = 'باقة نت 7 جيجا';
update public.packages set operator_code = 'A69343' where provider_id = 'yemen_mobile' and name = 'باقة نت 15 جيجا';
update public.packages set operator_code = 'A68329' where provider_id = 'yemen_mobile' and name = 'باقة تواصل';

-- YOU: تحديث الأكواد المطابقة في الباقات الحالية
update public.packages set operator_code = '223', price = 500 where provider_id = 'you' and name = 'باقة واتساب بلا حدود';
update public.packages set operator_code = '207', price = 2954 where provider_id = 'you' and name = 'باقة فورجي 9 جيجا';
update public.packages set operator_code = '200' where provider_id = 'you' and name = 'باقة مكس 10 جيجا';
update public.packages set operator_code = '208', price = 1899 where provider_id = 'you' and name = 'فورجي مكس الأسبوعية';
update public.packages set operator_code = '211' where provider_id = 'you' and name = 'باقة سمارت نت 20 جيجا';
update public.packages set operator_code = '212' where provider_id = 'you' and name = 'باقة مكس الكبرى 30 جيجا';
update public.packages set operator_code = '205' where provider_id = 'you' and name = 'باقة سمارت نت 6 جيجا';
update public.packages set operator_code = '209' where provider_id = 'you' and name = 'باقة سمارت نت 12 جيجا';
update public.packages set operator_code = '222' where provider_id = 'you' and name = 'باقة التواصل الاجتماعي الشهرية';

-- سبأفون: تحديث الباقات الحالية
update public.packages set operator_code = 'sabaoffer:70' where provider_id = 'sabafon' and name = 'باقة يابلاش الشهرية';
update public.packages set operator_code = 'sabaoffer:84' where provider_id = 'sabafon' and name = 'سبأنت 4G - 6 جيجا';
update public.packages set operator_code = 'sabaoffer:85' where provider_id = 'sabafon' and name = 'سبأنت 4G - 12 جيجا';
update public.packages set operator_code = 'sabaoffer:72' where provider_id = 'sabafon' and name = 'باقة هايبرد فورجي الشهرية';

-- إضافة باقات صنعاء كاش الكاملة بدون تكرار
insert into public.packages (provider_id, name, description, price, operator_code)
select v.p, v.n, v.d, v.pr, v.oc from (values
  -- يمن موبايل إضافية (مزايا + فورجي)
  ('yemen_mobile', 'مزايا الشهرية - دفع مسبق', 'باقة مزايا الشهرية شريحة+برمجة', 1196, 'A38394'),
  ('yemen_mobile', 'مزايا ماكس الشهرية', 'دفع مسبق شريحة+برمجة', 2000, 'A75328'),
  ('yemen_mobile', 'فورجي 1 جيجا اليومية', 'مزايا فورجي يومين - دفع مسبق', 400, 'A88337'),
  ('yemen_mobile', 'فورجي 2 جيجا الأسبوعية', 'مزايا فورجي أسبوعية - دفع مسبق', 1400, 'A88336'),
  ('yemen_mobile', 'فورجي 4 جيجا الشهرية', 'مزايا فورجي شهرية - دفع مسبق', 2400, 'A88335'),
  ('yemen_mobile', 'فورجي 6 جيجا الشهرية', 'إنترنت 4G شهرية - دفع مسبق', 2400, 'A88332'),
  ('yemen_mobile', 'فورجي 12 جيجا الشهرية', 'إنترنت 4G شهرية - دفع مسبق', 4400, 'A88333'),
  ('yemen_mobile', 'فورجي 25 جيجا الشهرية', 'إنترنت 4G شهرية - دفع مسبق', 9000, 'A88334'),
  ('yemen_mobile', 'باقة سوبر فورجي الشهرية', 'باقة سوبر 4G شهرية - دفع مسبق', 2000, 'A5533822'),
  ('yemen_mobile', 'مزايا ماكس فورجي الشهرية', '4 جيجا نت + 1000 دقيقة + 500 رسالة', 3500, 'A88441'),
  ('yemen_mobile', 'فورجي فولتي اليومية 1 جيجا', '1 جيجا نت + 40 دقيقة + 40 رسالة', 400, 'A4990004'),
  ('yemen_mobile', 'فورجي فولتي الأسبوعية 2 جيجا', '2 جيجا نت + 200 دقيقة + 200 رسالة', 1400, 'A4990005'),
  ('yemen_mobile', 'فورجي فولتي الشهرية 4 جيجا', '4 جيجا نت + 300 دقيقة + 300 رسالة', 2400, 'A4990006'),
  -- عدن نت (الفئات الرسمية 3000, 6000, 9000, 12000, 30000)
  ('aden_net', 'عدن نت - باقة 20 جيجا', 'باقة 20 جيجا الشهرية', 3000, '3000'),
  ('aden_net', 'عدن نت - باقة 40 جيجا', 'باقة 40 جيجا الشهرية', 6000, '6000'),
  ('aden_net', 'عدن نت - باقة 60 جيجا', 'باقة 60 جيجا الشهرية', 9000, '9000'),
  ('aden_net', 'عدن نت - باقة 80 جيجا', 'باقة 80 جيجا الشهرية', 12000, '12000'),
  ('aden_net', 'عدن نت - الباقة التجارية', 'باقة الإنترنت التجاري', 30000, '30000'),
  -- YOU (باقات وفئات الشحن الفوري)
  ('you', 'فورجي اليومية 1 جيجا (YOU)', 'باقة فورجي اليومية', 421, '210'),
  ('you', 'توفير اليومية (YOU)', 'باقة التوفير اليومية', 513, '202'),
  ('you', 'مكس الأسبوعية (YOU)', 'باقة مكس الأسبوعية', 513, '225'),
  ('you', 'مكالمات 600 دقيقة الأسبوعية', 'دقائق مكالمات أسبوعية', 1038, '204'),
  ('you', 'باقة 2 جيجا الأسبوعية', 'إنترنت أسبوعية', 1250, '205'),
  ('you', 'فورجي الأسبوعية 3 جيجا', 'باقة فورجي أسبوعية', 1478, '206'),
  ('you', 'مكس بلس (YOU)', 'باقة مكس بلس الشهرية', 1563, '200'),
  ('you', 'سوا 250 دقيقة + 300 رسالة', 'باقة سوا الشهرية', 1875, '218'),
  ('you', 'مكس 600 دقيقة + 300 ميجا', 'دفع مسبق', 2500, '221'),
  ('you', 'سوا مكس الشهرية (YOU)', 'دقائق + رسائل + نت', 4375, '219'),
  ('you', 'شحن فوري 410 وحدة (YOU)', 'فئة الشحن الفوري 410', 513, 'mtn:4'),
  ('you', 'شحن فوري 830 وحدة (YOU)', 'فئة الشحن الفوري 830', 984, 'mtn:6'),
  ('you', 'شحن فوري 1000 وحدة (YOU)', 'فئة الشحن الفوري 1000', 1250, 'mtn:11'),
  ('you', 'شحن فوري 1250 وحدة (YOU)', 'فئة الشحن الفوري 1250', 1481, 'mtn:7'),
  ('you', 'شحن فوري 2500 وحدة (YOU)', 'فئة الشحن الفوري 2500', 2963, 'mtn:8'),
  ('you', 'شحن فوري 5000 وحدة (YOU)', 'فئة الشحن الفوري 5000', 5925, 'mtn:9'),
  ('you', 'شحن فوري 7500 وحدة (YOU)', 'فئة الشحن الفوري 7500', 8888, 'mtn:10'),
  -- سبأفون الشمال (sabaoffer + sabaphone)
  ('sabafon', 'شمال: يابلاش اليومية', 'دفع مسبق - بوابة الشمال', 482, 'sabaoffer:68'),
  ('sabafon', 'شمال: يابلاش الأسبوعية', 'دفع مسبق - بوابة الشمال', 482, 'sabaoffer:69'),
  ('sabafon', 'شمال: يابلاش بلس', 'دفع مسبق - بوابة الشمال', 1506, 'sabaoffer:74'),
  ('sabafon', 'شمال: سوبرنت 250 ميجا (30 يوم)', 'بوابة الشمال', 1205, 'sabaoffer:82'),
  ('sabafon', 'شمال: سوبرنت 500 ميجا (30 يوم)', 'بوابة الشمال', 1808, 'sabaoffer:83'),
  ('sabafon', 'شمال: شحن فوري 40 وحدة', 'فئة 40 - بوابة الشمال', 482, 'sabaphone:16'),
  ('sabafon', 'شمال: شحن فوري 60 وحدة', 'فئة 60 - بوابة الشمال', 723, 'sabaphone:21'),
  ('sabafon', 'شمال: شحن فوري 100 وحدة', 'فئة 100 - بوابة الشمال', 1205, 'sabaphone:14'),
  ('sabafon', 'شمال: شحن فوري 125 وحدة', 'فئة 125 - بوابة الشمال', 1506, 'sabaphone:8'),
  ('sabafon', 'شمال: شحن فوري 300 وحدة', 'فئة 300 - بوابة الشمال', 3615, 'sabaphone:10'),
  -- سبأفون الجنوب (sbay)
  ('sabafon', 'جنوب: شحن فوري 150 وحدة', 'فئة 150 - بوابة الجنوب', 188, 'sbay:1'),
  ('sabafon', 'جنوب: شحن فوري 400 وحدة', 'فئة 400 - بوابة الجنوب', 500, 'sbay:2'),
  ('sabafon', 'جنوب: شحن فوري 600 وحدة', 'فئة 600 - بوابة الجنوب', 750, 'sbay:3'),
  ('sabafon', 'جنوب: شحن فوري 830 وحدة', 'فئة 830 - بوابة الجنوب', 1038, 'sbay:4'),
  ('sabafon', 'جنوب: شحن فوري 1250 وحدة', 'فئة 1250 - بوابة الجنوب', 1563, 'sbay:5'),
  ('sabafon', 'جنوب: شحن فوري 2500 وحدة', 'فئة 2500 - بوابة الجنوب', 3125, 'sbay:6'),
  ('sabafon', 'جنوب: شحن فوري 5000 وحدة', 'فئة 5000 - بوابة الجنوب', 6250, 'sbay:7'),
  ('sabafon', 'جنوب: شحن فوري 10000 وحدة', 'فئة 10000 - بوابة الجنوب', 12500, 'sbay:8'),
  -- شركة واي (why)
  ('y', 'واي: فئة 701', 'بطاقة 701 فورية', 130, 'why:15'),
  ('y', 'واي: فئة 702', 'بطاقة 702 فورية', 300, 'why:16'),
  ('y', 'واي: فئة 703', 'بطاقة 703 فورية', 350, 'why:17'),
  ('y', 'واي: فئة 704', 'بطاقة 704 فورية', 525, 'why:18'),
  ('y', 'واي: فئة 705', 'بطاقة 705 فورية', 1250, 'why:19'),
  ('y', 'واي: باقة كرم 250', 'صالحة 7 أيام - مكالمات ورسائل', 250, 'whypkg:91'),
  ('y', 'واي: باقة كرم 500', 'صالحة 30 يوم - مكالمات ورسائل', 500, 'whypkg:92'),
  ('y', 'واي: باقة كرم 900', 'صالحة 45 يوم - مكالمات ورسائل', 900, 'whypkg:93'),
  ('y', 'واي: باقة كرم 2000', 'صالحة 60 يوم - مكالمات ورسائل', 2000, 'whypkg:94')
) as v(p, n, d, pr, oc)
where not exists (
  select 1 from public.packages x where x.provider_id = v.p and x.operator_code = v.oc
);

-- ربط الألعاب والبطاقات بأكواد خدمة gameswcards من ملف الربط
update public.products set service_code = 'freefire'      where id = 'g_freefire';
update public.products set service_code = 'pubg'          where id = 'g_pubg';
update public.products set service_code = 'legends'       where id = 'g_mlbb';
update public.products set service_code = 'clashofclanz'  where id = 'g_coc';
update public.products set service_code = 'loardstelmble' where id = 'g_lords';
update public.products set service_code = 'likee'         where id = 'a_likee';
update public.products set service_code = 'bigolive'      where id = 'a_bigo';


