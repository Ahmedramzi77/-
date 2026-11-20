// supabase/functions/ai-assistant/index.ts
// المساعد الذكي الخاص بتطبيق اليوسفي نت (Al-Yousifi AI)
// يدعم: الاستعلام عن الرصيد، العملة المقيدة، حاسبة التحويل، قواعد سبأفون/YOO/يمن موبايل،
// البحث في الباقات، قنوات التغذية اليدوية، وتحليل التكلفة (صنعاء كاش) والمبيعات والأرباح للإدارة.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
  });

const normalizeDigits = (s: string) =>
  s.replace(/[٠-٩]/g, (d) => String("٠١٢٣٤٥٦٧٨٩".indexOf(d))).replace(/[٫،]/g, ".");

const fmt = (n: number) =>
  Number(n || 0).toLocaleString("en-US", {
    minimumFractionDigits: 0,
    maximumFractionDigits: 2,
  });

const round2 = (n: number) => Math.round(Number(n || 0) * 100) / 100;

const parseFirstNum = (text: string): number | null => {
  const norm = normalizeDigits(text).replace(/,/g, "");
  const m = norm.match(/(\d+(?:\.\d+)?)/);
  if (!m) return null;
  const v = Number(m[1]);
  return Number.isFinite(v) ? v : null;
};

type CardItem = { title: string; value: string; subtitle?: string; tone?: string };
type CopyItem = { label: string; value: string };

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ message: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  const authHeader = req.headers.get("Authorization") ?? "";
  const asUser = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: who, error: whoErr } = await asUser.auth.getUser();
  if (whoErr || !who?.user) return json({ message: "غير مصرّح، يرجى تسجيل الدخول" }, 401);

  // deno-lint-ignore no-explicit-any
  let body: Record<string, any> = {};
  try {
    body = await req.json();
  } catch (_) {
    return json({ message: "صيغة الطلب غير صحيحة" }, 400);
  }

  const admin = createClient(url, service);
  const { data: userProfile } = await admin
    .from("users")
    .select("id, name, phone, account_number, role, status, region, currency, balance, commission_rate, permissions, admin_perms")
    .eq("id", who.user.id)
    .maybeSingle();

  if (!userProfile || userProfile.status !== "active") {
    return json({ message: "حسابك غير فعال أو قيد المراجعة" }, 403);
  }

  const isAdminOrReports =
    userProfile.role === "admin" ||
    (userProfile.role === "staff" && userProfile.admin_perms?.reports === true);

  const [{ data: ratesRows }, { data: settingsRow }] = await Promise.all([
    admin.from("exchange_rates").select("id, region_name, currency, buy_rate, sell_rate, updated_at"),
    admin.from("app_settings").select("data").eq("id", "app").maybeSingle(),
  ]);

  const ratesMap = new Map<string, Record<string, unknown>>();
  for (const r of ratesRows ?? []) {
    ratesMap.set(String(r.id), r as Record<string, unknown>);
  }

  const rateFromTable = Number(ratesMap.get("old_to_new_rate")?.buy_rate ?? 0);
  const rateFromSettings = Number(settingsRow?.data?.conversion_rate ?? 0);
  const convRate = rateFromTable > 0 ? rateFromTable : (rateFromSettings > 0 ? rateFromSettings : 2.96);
  const northSar = Number(ratesMap.get("north_sar")?.sell_rate ?? 0);
  const southSar = Number(ratesMap.get("south_sar")?.sell_rate ?? 0);

  const isSouth = userProfile.region === "south";
  const currLabel = isSouth ? "ريال جديد" : "ريال قديم";
  const regLabel = isSouth ? "عدن (الجنوب)" : "صنعاء (الشمال)";
  const qRaw = String(body.question ?? "").trim();
  const qNorm = normalizeDigits(qRaw).toLowerCase();

  const defaultSuggestions = [
    "كم رصيدي الحالي؟",
    "احسب تحويل 1000 قديم إلى جديد",
    "أسعار سبأفون وYOO",
    "طرق التغذية البنكية والحوالات",
    "شروط تسديد يمن موبايل",
    ...(isAdminOrReports ? ["كم كلفنا في صنعاء كاش وكم استفدنا اليوم؟", "ملخص الأرباح الشهري"] : []),
  ];

  const cards: CardItem[] = [];
  const copyItems: CopyItem[] = [];
  let reply = "";
  let facts: Record<string, unknown> = {
    account_number: userProfile.account_number,
    region: regLabel,
    currency: currLabel,
    conversion_rate: convRate,
  };

  const hasAny = (words: string[]) => words.some((w) => qNorm.includes(w));

  if (!qRaw) {
    reply =
      `أهلاً بك ${userProfile.name} في «اليوسفي AI» المساعد الذكي للتطبيق.\n` +
      `رصيدك الحالي: ${fmt(Number(userProfile.balance ?? 0))} ${currLabel} | نوع الحساب: ${regLabel}.\n` +
      `معامل التحويل المعتمد الآن: 1 قديم = ${convRate} جديد.`;
    cards.push(
      { title: "رصيدك الحالي", value: `${fmt(Number(userProfile.balance ?? 0))} ${currLabel}`, tone: "success" },
      { title: "معامل الصرف", value: `1 قديم = ${convRate} جديد`, tone: "info" },
    );
  } else if (
    hasAny(["تكلف", "كلف", "صنعاء كاش", "بعن", "ربح", "استفد", "أرباح", "ارباح", "تقرير", "معلق", "إقفال", "اقفال", "هامش"])
  ) {
    if (!isAdminOrReports) {
      reply = "بيانات تكلفة صنعاء كاش والمبيعات وصافي الربح مخصصة لحسابات الإدارة وصلاحية التقارير فقط.";
      cards.push({ title: "صلاحية مطلوبة", value: "للإدارة والتقارير فقط", tone: "warning" });
    } else {
      const now = new Date();
      // بداية اليوم بتوقيت اليمن (UTC+3)
      const yemenOffsetMs = 3 * 3600 * 1000;
      const yemenNow = new Date(now.getTime() + yemenOffsetMs);
      let fromDate: Date;
      let periodLabel = "اليوم";
      if (hasAny(["شهر", "شهري"])) {
        fromDate = new Date(Date.UTC(yemenNow.getUTCFullYear(), yemenNow.getUTCMonth(), 1) - yemenOffsetMs);
        periodLabel = "هذا الشهر";
      } else if (hasAny(["اسبوع", "أسبوع"])) {
        fromDate = new Date(now.getTime() - 7 * 86400 * 1000);
        periodLabel = "آخر 7 أيام";
      } else if (hasAny(["كل", "اجمالي العام", "شامل"])) {
        fromDate = new Date(now.getTime() - 90 * 86400 * 1000);
        periodLabel = "آخر 90 يوماً";
      } else {
        fromDate = new Date(Date.UTC(yemenNow.getUTCFullYear(), yemenNow.getUTCMonth(), yemenNow.getUTCDate()) - yemenOffsetMs);
      }

      const [{ data: txRows }, { data: expRows }, { data: pendDeps }] = await Promise.all([
        admin
          .from("transactions")
          .select("id, type, status, title, target, user_name, charged, sanaacash_cost, cost_amount, profit_amount, net_profit, bank_fee, commission, gateway_region, cost_source, details, created_at")
          .gte("created_at", fromDate.toISOString())
          .order("created_at", { ascending: false })
          .limit(500),
        admin
          .from("expenses")
          .select("amount, title, category")
          .gte("created_at", fromDate.toISOString()),
        admin
          .from("deposit_requests")
          .select("id, amount")
          .eq("status", "pending"),
      ]);

      const txns = txRows ?? [];
      const salesTypes = new Set(["topup", "wifi", "game", "app"]);
      const successSales = txns.filter((t) => t.status === "success" && salesTypes.has(String(t.type)));
      const pendingTxns = txns.filter((t) => t.status === "pending");

      let totalCost = 0;
      let totalSales = 0;
      let totalGross = 0;
      let bankFees = 0;
      const byProv = new Map<string, { count: number; cost: number; sales: number; profit: number }>();

      for (const t of successSales) {
        const charged = Number(t.charged ?? 0);
        const sc = Number(t.sanaacash_cost ?? 0);
        const ca = Number(t.cost_amount ?? 0);
        const c = sc > 0 ? sc : (ca > 0 ? ca : round2(charged * 0.94));
        const p = Number(t.profit_amount ?? 0) !== 0 ? Number(t.profit_amount) : round2(charged - c);
        totalCost += c;
        totalSales += charged;
        totalGross += p;
        bankFees += Number(t.bank_fee ?? 0);

        const provName =
          String(t.details?.provider ?? "") ||
          (t.type === "wifi" ? "شبكات الواي فاي" : t.type === "game" ? "شحن الألعاب" : "أخرى");
        const cur = byProv.get(provName) ?? { count: 0, cost: 0, sales: 0, profit: 0 };
        cur.count += 1;
        cur.cost += c;
        cur.sales += charged;
        cur.profit += p;
        byProv.set(provName, cur);
      }

      const totalExpenses = (expRows ?? []).reduce((a, e) => a + Number(e.amount ?? 0), 0);
      const netProfit = round2(totalGross - bankFees - totalExpenses);
      const marginPct = totalSales > 0 ? round2((netProfit / totalSales) * 100) : 0;
      const pendDepCount = (pendDeps ?? []).length;
      const pendDepSum = (pendDeps ?? []).reduce((a, d) => a + Number(d.amount ?? 0), 0);

      const topProviders = [...byProv.entries()]
        .sort((a, b) => b[1].sales - a[1].sales)
        .slice(0, 4);

      const lines: string[] = [
        `📊 ملخص التكلفة والمبيعات وصافي الربح (${periodLabel}):`,
        `• عدد عمليات البيع الناجحة: ${successSales.length}`,
        `• كلف في صنعاء كاش: ${fmt(round2(totalCost))} ريال`,
        `• بكم بعناه للعملاء: ${fmt(round2(totalSales))} ريال`,
        `• المصروفات ورسوم البنوك: ${fmt(round2(totalExpenses + bankFees))} ريال`,
        `• كم استفدنا (صافي الربح): ${fmt(netProfit)} ريال (هامش ${marginPct}%)`,
        `• طلبات تغذية معلقة: ${pendDepCount} (بمبلغ ${fmt(round2(pendDepSum))}) | عمليات معلقة: ${pendingTxns.length}`,
      ];

      if (topProviders.length > 0) {
        lines.push("\nأبرز الشركات:");
        for (const [name, st] of topProviders) {
          lines.push(`- ${name}: ${st.count} عملية | تكلفة ${fmt(round2(st.cost))} | بيع ${fmt(round2(st.sales))} | ربح ${fmt(round2(st.profit))}`);
        }
      }

      if (successSales.length > 0) {
        lines.push("\nآخر 3 عمليات:");
        for (const t of successSales.slice(0, 3)) {
          const c = Number(t.sanaacash_cost ?? 0) > 0
            ? Number(t.sanaacash_cost)
            : (Number(t.cost_amount ?? 0) > 0 ? Number(t.cost_amount) : round2(Number(t.charged ?? 0) * 0.94));
          const ch = Number(t.charged ?? 0);
          const pf = round2(ch - c - Number(t.bank_fee ?? 0));
          lines.push(`• ${t.title} (${t.target}) — كلف ${fmt(c)} | بعناه ${fmt(ch)} | ربح ${fmt(pf)}`);
        }
      }

      reply = lines.join("\n");
      cards.push(
        { title: "كلف في صنعاء كاش", value: `${fmt(round2(totalCost))} ريال`, subtitle: periodLabel, tone: "warning" },
        { title: "بكم بعناه", value: `${fmt(round2(totalSales))} ريال`, subtitle: `${successSales.length} عملية`, tone: "info" },
        { title: "كم استفدنا (صافي)", value: `${fmt(netProfit)} ريال`, subtitle: `هامش ${marginPct}%`, tone: netProfit >= 0 ? "success" : "danger" },
        { title: "المعلق (تغذية / تسديد)", value: `${pendDepCount} / ${pendingTxns.length}`, tone: "warning" },
      );
      facts = { periodLabel, count: successSales.length, totalCost: round2(totalCost), totalSales: round2(totalSales), netProfit, marginPct, pendDepCount, pendingTxnsCount: pendingTxns.length };
    }
  } else if (hasAny(["رصيد", "حسابي", "رقمي", "عملت", "العملة", "تغيير العملة", "تعديل العملة"])) {
    const bal = Number(userProfile.balance ?? 0);
    cards.push(
      { title: "الرصيد المتاح", value: `${fmt(bal)} ${currLabel}`, tone: "success" },
      { title: "رقم الحساب", value: `${userProfile.account_number ?? "-"}`, tone: "info" },
      { title: "نطاق الحساب والعملة", value: `${regLabel} • ${currLabel}`, subtitle: "مقفل للمدير فقط", tone: "warning" },
    );
    reply =
      `أهلاً ${userProfile.name}:\n` +
      `• رقم الحساب: ${userProfile.account_number ?? "-"}\n` +
      `• رصيدك الحالي: ${fmt(bal)} ${currLabel}\n` +
      `• نوع الحساب: ${regLabel} (${currLabel})\n` +
      `• نسبة عمولتك: ${Number(userProfile.commission_rate ?? 0)}%\n` +
      `ملاحظة: نوع الحساب والعملة مقيدان من قاعدة البيانات ولا يمكن تغييره إلا من لوحة المدير فقط.`;
    facts = { ...facts, balance: bal, commissionRate: userProfile.commission_rate };
  } else if (hasAny(["عملياتي", "سجل", "آخر", "اخر", "حالت", "حوالاتي"])) {
    const { data: myTxns } = await admin
      .from("transactions")
      .select("id, type, status, title, target, charged, balance_after, created_at")
      .eq("user_id", who.user.id)
      .order("created_at", { ascending: false })
      .limit(5);

    const rows = myTxns ?? [];
    if (rows.length === 0) {
      reply = "لا توجد عمليات مسجلة في حسابك حتى الآن.";
    } else {
      const lines = ["آخر 5 عمليات في حسابك:"];
      for (const r of rows) {
        const stAr = r.status === "success" ? "ناجحة" : (r.status === "pending" ? "قيد المعالجة" : "مرفوضة/فاشلة");
        lines.push(`• ${r.title} (${r.target || "-"}) — ${fmt(Number(r.charged ?? 0))} ${currLabel} — [${stAr}]`);
      }
      reply = lines.join("\n");
      const last = rows[0];
      cards.push(
        { title: "آخر عملية", value: String(last.title ?? ""), subtitle: `${last.target ?? ""} (${last.status})`, tone: "info" },
        { title: "الرصيد بعد آخر عملية", value: `${fmt(Number(last.balance_after ?? userProfile.balance ?? 0))} ${currLabel}`, tone: "success" },
      );
    }
  } else if (hasAny(["تغذية", "غذي", "ايداع", "إيداع", "بنك", "كريمي", "حوال", "صراف", "مستلم", "طربوش"])) {
    const [{ data: banks }, { data: bankAccs }, { data: exCos }, { data: receivers }] = await Promise.all([
      admin.from("deposit_banks").select("id, name, short_code, special_number").eq("active", true).order("sort_order"),
      admin.from("deposit_bank_accounts").select("bank_id, account_number, account_name, currency_label, account_region").eq("active", true).order("sort_order"),
      admin.from("exchange_companies").select("name, phone").eq("active", true).order("sort_order"),
      admin.from("transfer_receivers").select("full_name, phone, phone_alt, city").eq("active", true).order("sort_order"),
    ]);

    const lines = ["قنوات التغذية اليدوية المتاحة حالياً (تتطلب إرفاق صورة الإيصال أو السند للمراجعة):"];
    const bankNameById = new Map<string, string>((banks ?? []).map((b) => [String(b.id), String(b.name)]));

    if ((bankAccs ?? []).length > 0) {
      lines.push("\n🏦 الحسابات البنكية:");
      for (const a of (bankAccs ?? []).slice(0, 6)) {
        const bn = bankNameById.get(String(a.bank_id)) ?? "بنك";
        lines.push(`• ${bn} (${a.currency_label ?? ""}): ${a.account_number} — ${a.account_name}`);
        copyItems.push({ label: `${bn} (${a.currency_label ?? ""})`, value: String(a.account_number) });
      }
    }
    if ((receivers ?? []).length > 0) {
      lines.push("\n💸 مستلمو الحوالات المالية:");
      for (const rv of (receivers ?? []).slice(0, 3)) {
        lines.push(`• ${rv.full_name} — ${rv.phone}${rv.phone_alt ? ` / ${rv.phone_alt}` : ""}`);
        copyItems.push({ label: `اسم المستلم: ${rv.full_name}`, value: `${rv.full_name} - ${rv.phone}` });
      }
    }
    if ((exCos ?? []).length > 0) {
      lines.push(`\n🏢 شركات الصرافة المعتمدة: ${(exCos ?? []).map((e) => e.name).join("، ")}`);
    }

    reply = lines.join("\n");
    cards.push(
      { title: "الحسابات البنكية النشطة", value: `${(bankAccs ?? []).length} حساب`, tone: "info" },
      { title: "شركات الصرافة المتاحة", value: `${(exCos ?? []).length} شركة`, tone: "success" },
    );
  } else if (hasAny(["سبأفون", "سبافون", "yoo", "ييو", "موحد", "موحدة"]) && !hasAny(["باقة", "باقات"])) {
    const n = parseFirstNum(qRaw) ?? 1;
    const sabafonOld = round2(n * 12.10);
    const sabafonNew = round2(sabafonOld * convRate);
    const youOld = round2(n * 1.21);
    const youNew = round2(youOld * convRate);

    reply =
      `قواعد تسعير سبأفون وYOO:\n` +
      `• العلاقة المعتمدة: 1 سبأفون = 10 YOO (وحدة YOO = 1.21 قديم | وحدة سبأفون = 12.10 قديم).\n` +
      `• ${n} وحدة سبأفون = ${fmt(sabafonOld)} قديم (أو ${fmt(sabafonNew)} جديد حسب المعامل ${convRate}).\n` +
      `• ${n} وحدة YOO = ${fmt(youOld)} قديم (أو ${fmt(youNew)} جديد).\n` +
      `• تنبيه مهم: الباقات والأسعار الموحدة الخاصة بـ YOO متاحة للأرقام الجنوبية فقط وتُمنع تلقائياً للأرقام غير الجنوبية من السيرفر والتطبيق.`;
    cards.push(
      { title: "علاقة التسعير", value: "1 سبأفون = 10 YOO", tone: "info" },
      { title: `${n} وحدة سبأفون`, value: `${fmt(sabafonOld)} قديم`, subtitle: `${fmt(sabafonNew)} جديد`, tone: "success" },
      { title: "باقات YOO الموحدة", value: "للأرقام الجنوبية فقط", tone: "warning" },
    );
  } else if (hasAny(["يمن موبايل", "موبايل", "بواب", "مزدوج", "تضاعف", "شرط", "شروط"])) {
    reply =
      `قواعد يمن موبايل والبوابات في التطبيق:\n` +
      `• سعر باقات يمن موبايل واحد في الشمال والجنوب ولا يضاعَف للحساب الشمالي.\n` +
      `• رقم يمن موبايل شمالي: لا يمكن تسديده عبر بوابة الجنوب (تظهر رسالة المنع وتُستخدم بوابة الشمال).\n` +
      `• حساب الجنوب عند التسديد عبر بوابة الشمال: يتحول السعر باستخدام معامل الصرف (1 قديم = ${convRate} جديد) مرة واحدة فقط دون تحويل مزدوج.\n` +
      `• حساب الشمال يعمل على البوابة الشمالية وبالريال القديم مباشرة.`;
    cards.push(
      { title: "معامل التحويل الحالي", value: `1 قديم = ${convRate} جديد`, tone: "info" },
      { title: "بوابة الجنوب + رقم شمال", value: "ممنوع من السيرفر والتطبيق", tone: "warning" },
    );
  } else if (hasAny(["باقة", "باقات", "مزايا", "فورجي", "4g", "ثابت", "عدن نت", "ادسل", "adsl"])) {
    const { data: pkgRows } = await admin
      .from("packages")
      .select("provider_id, name, price, south_price, category, region_target, validity_info, active")
      .eq("active", true)
      .limit(150);

    const stopWords = new Set(["كم", "بكم", "سعر", "اسعار", "أسعار", "باقة", "باقات", "اريد", "أريد", "عرض", "عروض"]);
    const tokens = qNorm.split(/\s+/).filter((t) => t.length >= 2 && !stopWords.has(t));
    const matches = (pkgRows ?? []).filter((p) => {
      if (!isSouth && String(p.provider_id) === "you" && (String(p.region_target) === "south" || String(p.category).includes("موحد"))) {
        return false;
      }
      if (tokens.length === 0) return true;
      const hay = `${p.name} ${p.provider_id} ${p.category}`.toLowerCase();
      return tokens.some((tk) => hay.includes(tk));
    }).slice(0, 6);

    if (matches.length === 0) {
      reply = "لم أجد باقة مطابقة تماماً، جرب كتابة اسم الشركة (يمن موبايل، سبأفون، يو، عدن نت، يمن 4G) أو افتح كبينة السداد.";
    } else {
      const lines = [`أبرز الباقات المطابقة لطلبك (${isSouth ? "سعر حسابك بالريال الجديد" : "سعر حسابك بالريال القديم"}):`];
      for (const p of matches) {
        const sp = Number(p.south_price ?? 0);
        const bp = Number(p.price ?? 0);
        const displayPrice = isSouth ? (sp > 0 ? sp : round2(bp * convRate)) : bp;
        lines.push(`• ${p.name} (${p.provider_id}): ${fmt(displayPrice)} ${currLabel}${p.validity_info ? ` • ${p.validity_info}` : ""}`);
      }
      reply = lines.join("\n");
      cards.push({ title: "نتائج الباقات", value: `${matches.length} باقات`, tone: "info" });
    }
  } else if (hasAny(["حول", "تحويل", "قديم", "جديد", "صرف", "سعودي"]) || parseFirstNum(qRaw) !== null) {
    const n = parseFirstNum(qRaw) ?? 1000;
    const oldToNew = round2(n * convRate);
    const newToOld = round2(n / convRate);
    reply =
      `حاسبة الصرف والتحويل (المعامل المعتمد حالياً: 1 قديم = ${convRate} جديد):\n` +
      `• ${fmt(n)} ريال قديم × ${convRate} = ${fmt(oldToNew)} ريال جديد\n` +
      `• ${fmt(n)} ريال جديد ÷ ${convRate} = ${fmt(newToOld)} ريال قديم` +
      (northSar > 0 || southSar > 0
        ? `\n• سعر السعودي المسجل: الشمال ${northSar > 0 ? fmt(northSar) : "-"} قديم | الجنوب ${southSar > 0 ? fmt(southSar) : "-"} جديد`
        : "");
    cards.push(
      { title: `${fmt(n)} قديم → جديد`, value: `${fmt(oldToNew)} ريال جديد`, tone: "success" },
      { title: `${fmt(n)} جديد → قديم`, value: `${fmt(newToOld)} ريال قديم`, tone: "info" },
    );
    facts = { ...facts, input: n, oldToNew, newToOld, northSar, southSar };
  } else {
    reply =
      `أنا «اليوسفي AI» المساعد الذكي للتطبيق.\n` +
      `يمكنني مساعدتك فوراً في:\n` +
      `• معرفة رصيدك الحالي وتفاصيل آخر عملياتك\n` +
      `• حساب تحويل الريال القديم ⇄ الجديد (المعامل الحالي ${convRate})\n` +
      `• توضيح أسعار سبأفون وYOO وشروط الباقات الموحدة ويمن موبايل\n` +
      `• عرض الحسابات البنكية وشركات الصرافة للتغذية ونسخها بضغطة واحدة\n` +
      `• البحث عن أسعار الباقات المتاحة${isAdminOrReports ? "\n• تقارير الإدارة: كم كلفنا في صنعاء كاش وبكم بعناه وكم استفدنا" : ""}`;
    cards.push(
      { title: "رصيدك", value: `${fmt(Number(userProfile.balance ?? 0))} ${currLabel}`, tone: "success" },
      { title: "معامل الصرف", value: `${convRate}`, tone: "info" },
    );
  }

  // تحسين الصياغة عبر Gemini (اختياري إذا كان GEMINI_API_KEY مضافاً في Secrets)
  let usedLlm = false;
  const geminiKey = Deno.env.get("GEMINI_API_KEY")?.trim();
  if (geminiKey && qRaw) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 8000);
    try {
      const gRes = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=${encodeURIComponent(geminiKey)}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          signal: ctrl.signal,
          body: JSON.stringify({
            contents: [{
              role: "user",
              parts: [{
                text:
                  `أنت «اليوسفي AI»، المساعد الذكي الرسمي لتطبيق اليوسفي نت.\n` +
                  `أجب باللغة العربية بأسلوب مختصر، ودود، ودقيق 100% معتمداً حصراً على الحقائق المحسوبة التالية دون تغيير أي رقم أو اختراع معلومات:\n` +
                  `الحقائق: ${JSON.stringify(facts)}\n` +
                  `الرد المرجعي من النظام:\n${reply}\n\n` +
                  `سؤال المستخدم: ${qRaw}`,
              }],
            }],
            generationConfig: { temperature: 0.2, maxOutputTokens: 500 },
          }),
        },
      );
      clearTimeout(timer);
      if (gRes.ok) {
        const gData = await gRes.json();
        const txt = String(gData?.candidates?.[0]?.content?.parts?.[0]?.text ?? "").trim();
        if (txt.length >= 10) {
          reply = txt;
          usedLlm = true;
        }
      }
    } catch (_) {
      clearTimeout(timer);
    }
  }

  return json({
    reply,
    cards,
    copy_items: copyItems,
    suggestions: defaultSuggestions,
    used_llm: usedLlm,
  });
});
