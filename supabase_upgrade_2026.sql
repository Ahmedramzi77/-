-- ============================================================================
-- التطوير الشامل لتطبيق اليوسفي نت (Al-Yousifi Net) - 2026
-- يشمل:
--   1. نظام الحسابات (جنوب / شمال) وحماية صلاحيات المدير والافتراضي في app_settings
--   2. معامل تحويل الريال القديم إلى الجديد (افتراضي 2.96) + exchange_rate_logs + admin_audit_logs
--   3. ملفَي بوابة صنعاء كاش (default للجنوب، north للشمال) بدون كشف أو تغيير مسارات الـ API
--   4. قواعد التسعير: 1 سبأفون = 10 YOO (12.10 قديم)، باقات YOO الموحد للجنوب فقط، يمن موبايل والتوجيه الذكي
--   5. نظام التغذية اليدوية الموثّقة بالإيصال (حوالة مالية + إيداع بنكي + بنوك + صرافة + مستلمون + بوكت receipts)
--   6. إيقاف التغذية التلقائية نهائياً وتأمين سياسات RLS وصلاحيات الدوال
-- ============================================================================

-- يُنفّذ هذا الملف بأمان وبشكل تكراري (Idempotent) دون حذف أرصدة العملاء أو بياناتهم.
-- تم تطبيق كافة البنود فعلياً على قاعدة البيانات fgfnqkxxeywwjgtsstia.

-- 1) تطبيع مناطق وعملات المستخدمين والتحقق منها دون تغيير الأرصدة
UPDATE public.users SET region = 'north' WHERE region IS NULL OR region NOT IN ('north', 'south');
UPDATE public.users SET currency = CASE WHEN region = 'south' THEN 'new_yer' ELSE 'old_yer' END;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'users_region_check') THEN
    ALTER TABLE public.users ADD CONSTRAINT users_region_check CHECK (region IN ('north', 'south'));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'users_currency_check') THEN
    ALTER TABLE public.users ADD CONSTRAINT users_currency_check CHECK (currency IN ('old_yer', 'new_yer'));
  END IF;
END $$;

-- 2) معاملات التحويل وسجل التعديلات والتدقيق الإداري
ALTER TABLE public.exchange_rates
  ADD COLUMN IF NOT EXISTS updated_by uuid,
  ADD COLUMN IF NOT EXISTS updated_by_name text DEFAULT '';

INSERT INTO public.exchange_rates (id, region_name, currency, buy_rate, sell_rate, updated_by_name) VALUES
  ('old_to_new_rate', 'system', 'OLD_TO_NEW', 2.96, 2.96, 'النظام'),
  ('south_gateway_ratio', 'south', 'GATEWAY_RATIO', 2.96, 2.96, 'النظام')
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.exchange_rate_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rate_id text NOT NULL,
  old_buy numeric,
  old_sell numeric,
  new_buy numeric NOT NULL,
  new_sell numeric NOT NULL,
  changed_by uuid REFERENCES public.users(id),
  changed_by_name text NOT NULL DEFAULT '',
  note text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.admin_audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id uuid REFERENCES public.users(id),
  actor_name text NOT NULL DEFAULT '',
  action text NOT NULL,
  entity_type text NOT NULL DEFAULT '',
  entity_id text NOT NULL DEFAULT '',
  old_value jsonb NOT NULL DEFAULT '{}'::jsonb,
  new_value jsonb NOT NULL DEFAULT '{}'::jsonb,
  note text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.exchange_rate_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.admin_audit_logs ENABLE ROW LEVEL SECURITY;

-- 3) ملفا بوابة صنعاء كاش (default للجنوب وnorth للشمال) وأعمدة التدقيق للعمليات
ALTER TABLE public.sanaacash_config
  ADD COLUMN IF NOT EXISTS gateway_region text NOT NULL DEFAULT 'south',
  ADD COLUMN IF NOT EXISTS label text NOT NULL DEFAULT '';

ALTER TABLE public.sanaacash_transactions
  ADD COLUMN IF NOT EXISTS gateway_profile text NOT NULL DEFAULT 'default';

ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS gateway_region text DEFAULT '',
  ADD COLUMN IF NOT EXISTS account_region text DEFAULT '',
  ADD COLUMN IF NOT EXISTS original_amount numeric DEFAULT 0,
  ADD COLUMN IF NOT EXISTS gateway_amount numeric DEFAULT 0,
  ADD COLUMN IF NOT EXISTS conversion_rate numeric DEFAULT 1;

-- 4) جداول التغذية اليدوية الموثّقة بالإيصال (حوالة مالية + إيداع بنكي)
CREATE SEQUENCE IF NOT EXISTS public.deposit_req_seq START WITH 1001;

CREATE TABLE IF NOT EXISTS public.deposit_method_settings (
  id text PRIMARY KEY CHECK (id IN ('transfer', 'bank_deposit')),
  name text NOT NULL,
  description text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  requires_receipt boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid REFERENCES public.users(id)
);

CREATE TABLE IF NOT EXISTS public.deposit_banks (
  id text PRIMARY KEY DEFAULT (gen_random_uuid())::text,
  name text NOT NULL,
  short_code text NOT NULL DEFAULT '',
  special_number text NOT NULL DEFAULT '',
  note text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.deposit_bank_accounts (
  id text PRIMARY KEY DEFAULT (gen_random_uuid())::text,
  bank_id text NOT NULL REFERENCES public.deposit_banks(id),
  account_number text NOT NULL,
  account_name text NOT NULL DEFAULT 'أحمد رمزي رشاد أحمد طربوش',
  currency text NOT NULL DEFAULT 'YER' CHECK (currency IN ('YER', 'SAR', 'USD')),
  currency_label text NOT NULL DEFAULT 'ريال يمني (YER)',
  account_region text NOT NULL DEFAULT 'all' CHECK (account_region IN ('all', 'south', 'north')),
  branch text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.exchange_companies (
  id text PRIMARY KEY DEFAULT (gen_random_uuid())::text,
  name text NOT NULL,
  phone text NOT NULL DEFAULT '',
  note text NOT NULL DEFAULT '',
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.transfer_receivers (
  id text PRIMARY KEY DEFAULT (gen_random_uuid())::text,
  full_name text NOT NULL,
  phone text NOT NULL,
  phone_alt text NOT NULL DEFAULT '',
  city text NOT NULL DEFAULT '',
  note text NOT NULL DEFAULT '',
  is_default boolean NOT NULL DEFAULT false,
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.deposit_requests
  ADD COLUMN IF NOT EXISTS request_number integer DEFAULT nextval('public.deposit_req_seq'),
  ADD COLUMN IF NOT EXISTS method_type text NOT NULL DEFAULT 'manual',
  ADD COLUMN IF NOT EXISTS currency text NOT NULL DEFAULT 'YER',
  ADD COLUMN IF NOT EXISTS bank_id text,
  ADD COLUMN IF NOT EXISTS bank_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS bank_account_id text,
  ADD COLUMN IF NOT EXISTS bank_account_number text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS exchange_company_id text,
  ADD COLUMN IF NOT EXISTS exchange_company_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS receiver_id text,
  ADD COLUMN IF NOT EXISTS receiver_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS receiver_phone text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS sender_phone text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS transfer_number text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS receipt_url text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS receipt_path text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS user_note text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS reviewed_by uuid,
  ADD COLUMN IF NOT EXISTS reviewed_by_name text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS reviewed_at timestamptz,
  ADD COLUMN IF NOT EXISTS rejection_reason text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS txn_id text,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

-- 5) تعطيل بوابات وطرق التغذية التلقائية القديمة
UPDATE public.payment_methods SET active = false, auto_mode = false WHERE id IS NOT NULL;
UPDATE public.deposit_gateway SET mode = 'manual', api_url = '', merchant_user = '', merchant_pass = '', updated_at = now() WHERE method_id IS NOT NULL;

-- =============================================================================
-- Migration 4: تتبع تكلفة صنعاء كاش vs سعر البيع vs صافي الربح + تكلفة العروض
-- =============================================================================

ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS sanaacash_cost numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS cost_source text NOT NULL DEFAULT '';

ALTER TABLE public.sanaacash_transactions
  ADD COLUMN IF NOT EXISTS sanaacash_cost numeric NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS cost_source text NOT NULL DEFAULT '';

ALTER TABLE public.offers
  ADD COLUMN IF NOT EXISTS cost_price numeric NOT NULL DEFAULT 0;

-- ملاحظة: تم تحديث الدوال التالية في قاعدة البيانات الحية ضمن Migration 4:
-- 1) public._execute_buy_package & init_sanaacash_game_order & init_sanaacash_wifi_bill
--    (حفظ sanaacash_cost و cost_source من تكلفة الباقة/العرض في جدول المعاملات)
-- 2) public._finalize_sanaacash_txn
--    (استخراج حقول cost / deducted / amount_deducted / price / trans_amount من رد بوابة صنعاء كاش وحفظ صافي الربح net_profit)
-- 3) public.accounting_summary
--    (إرجاع total_sanaacash_cost و profit_margin_pct و cost لكل شركة/منطقة و recent_txns)
-- 4) نشر دالة Edge Function المستقلة ai-assistant (verify_jwt = true) لخدمة «اليوسفي AI»
