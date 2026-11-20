// supabase/functions/topup-dispatch/index.ts
// بوابة صنعاء كاش المتكاملة (SanaaCash API) + طبقة provider_gateway العامة.
// تدعم: يمن موبايل (query / bill / queryoffer / solfa / offeryem)، يمن 4G، يمن نت / الثابت (post)،
// عدن نت (adenet)، يو (mtn / mtnoffer)، سبأفون الشمال والجنوب (sabaphone / sabaoffer / sabaunits / sbay / sbayoffer)،
// واي (why)، كروت الواي فاي (getnets / getunits / bill)، الألعاب والبطاقات (gameswcards)، وفحص العمليات ورصيد الوكيل (info).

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

// ---- Pure TypeScript RFC-1321 MD5 (lowercase hex) ----
const MD5_K = new Uint32Array([
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
]);

const MD5_S = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

function md5(input: string): string {
  const bytes = new TextEncoder().encode(input);
  const bitLen = bytes.length * 8;
  const padLen = (((bytes.length + 8) >>> 6) + 1) * 64;
  const buf = new Uint8Array(padLen);
  buf.set(bytes);
  buf[bytes.length] = 0x80;
  const dv = new DataView(buf.buffer);
  dv.setUint32(padLen - 8, bitLen >>> 0, true);
  dv.setUint32(padLen - 4, Math.floor(bitLen / 0x100000000) >>> 0, true);

  let a0 = 0x67452301;
  let b0 = 0xefcdab89;
  let c0 = 0x98badcfe;
  let d0 = 0x10325476;

  for (let i = 0; i < padLen; i += 64) {
    let a = a0;
    let b = b0;
    let c = c0;
    let d = d0;
    for (let j = 0; j < 64; j++) {
      let f = 0;
      let g = 0;
      if (j < 16) {
        f = (b & c) | (~b & d);
        g = j;
      } else if (j < 32) {
        f = (d & b) | (~d & c);
        g = (5 * j + 1) % 16;
      } else if (j < 48) {
        f = b ^ c ^ d;
        g = (3 * j + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * j) % 16;
      }
      const word = dv.getUint32(i + g * 4, true);
      const sum = (a + f + MD5_K[j] + word) >>> 0;
      const rot = ((sum << MD5_S[j]) | (sum >>> (32 - MD5_S[j]))) >>> 0;
      a = d;
      d = c;
      c = b;
      b = (b + rot) >>> 0;
    }
    a0 = (a0 + a) >>> 0;
    b0 = (b0 + b) >>> 0;
    c0 = (c0 + c) >>> 0;
    d0 = (d0 + d) >>> 0;
  }

  const out = new Uint8Array(16);
  const odv = new DataView(out.buffer);
  odv.setUint32(0, a0, true);
  odv.setUint32(4, b0, true);
  odv.setUint32(8, c0, true);
  odv.setUint32(12, d0, true);
  return Array.from(out).map((x) => x.toString(16).padStart(2, "0")).join("");
}

/// خوارزمية التوكن الإجبارية في بوابة صنعاء كاش:
/// hashPassword = md5(Password)
/// token = md5(hashPassword + transid + Username + mobile)
function generateToken(password: string, transid: string, username: string, mobile: string): string {
  const hashPassword = md5(password);
  return md5(`${hashPassword}${transid}${username}${mobile}`);
}

// deno-lint-ignore no-explicit-any
function pick(obj: any, path: string): unknown {
  if (!path) return undefined;
  // deno-lint-ignore no-explicit-any
  return path.split(".").reduce((o: any, k) => (o == null ? undefined : o[k]), obj);
}

function fill(tpl: string, vars: Record<string, string>, mode: "json" | "url" | "raw"): string {
  return tpl.replace(/\{\{(\w+)\}\}/g, (_, k) => {
    const v = String(vars[k] ?? "");
    if (mode === "json") return JSON.stringify(v).slice(1, -1);
    if (mode === "url") return encodeURIComponent(v);
    return v;
  });
}

function isUnderProcess(code: string, desc: string): boolean {
  const low = desc.toLowerCase();
  return code === "-2" || low.includes("under process") || low.includes("under proccess") || low.includes("in progress");
}

function fmtAmount(v: unknown): string {
  const n = Number(v);
  if (!Number.isFinite(n)) return String(v ?? "");
  return Number.isInteger(n) ? String(n) : String(n);
}

async function fetchJsonGet(targetUrl: string, timeoutSec = 30): Promise<{ okHttp: boolean; httpStatus: number; text: string; data: Record<string, unknown> | null }> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), Math.max(5, timeoutSec) * 1000);
  try {
    const res = await fetch(targetUrl, { method: "GET", signal: ctrl.signal });
    clearTimeout(timer);
    const text = await res.text();
    let parsed: Record<string, unknown> | null = null;
    try {
      const p = JSON.parse(text);
      if (p && typeof p === "object") parsed = p as Record<string, unknown>;
    } catch (_) { /* non-json */ }
    return { okHttp: res.ok, httpStatus: res.status, text, data: parsed };
  } catch (err) {
    clearTimeout(timer);
    throw err;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ message: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // 1) التحقق من هوية المستخدم المسجل
  const authHeader = req.headers.get("Authorization") ?? "";
  const asUser = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: who, error: whoErr } = await asUser.auth.getUser();
  if (whoErr || !who?.user) return json({ message: "غير مصرّح" }, 401);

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
    .select("id, name, role, status, region, permissions, admin_perms")
    .eq("id", who.user.id)
    .maybeSingle();
  const isAdminUser = userProfile?.status === "active" &&
    (userProfile?.role === "admin" ||
      (userProfile?.role === "staff" && (userProfile?.admin_perms?.reports === true || userProfile?.admin_perms?.orders === true || userProfile?.admin_perms?.catalog === true)));

  type ScCfg = {
    id: string;
    base_url: string;
    userid: string;
    username: string;
    password: string;
    live_mode: boolean;
  };
  const cfgCache = new Map<string, ScCfg | null>();
  const loadConfig = async (profile?: string | null): Promise<ScCfg | null> => {
    const id = profile === "north" ? "north" : "default";
    if (cfgCache.has(id)) return cfgCache.get(id) ?? null;
    const { data } = await admin.from("sanaacash_config").select("*").eq("id", id).maybeSingle();
    if (!data || !data.base_url || !data.userid || !data.username || !data.password) {
      cfgCache.set(id, null);
      return null;
    }
    const cfg: ScCfg = {
      id: String(data.id),
      base_url: String(data.base_url).replace(/\/+$/, ""),
      userid: String(data.userid),
      username: String(data.username),
      password: String(data.password),
      live_mode: Boolean(data.live_mode),
    };
    cfgCache.set(id, cfg);
    return cfg;
  };

  const resolveUserProfileId = (requestedProfile: unknown): string => {
    const reqProf = String(requestedProfile ?? "").trim();
    if (!isAdminUser && userProfile?.region === "north") return "north";
    if (reqProf === "north" || reqProf === "default") return reqProf;
    return userProfile?.region === "north" ? "north" : "default";
  };

  const webhookUrl = `${url.replace(/\/+$/, "")}/functions/v1/sanaacash-webhook`;

  const action = String(body.action ?? "dispatch");

  // ---------------------------------------------------------------------------
  // 0) تغيير كلمة مرور مستخدم من قِبل الإدارة (Admin Password Reset)
  // ---------------------------------------------------------------------------
  if (action === "admin_reset_password") {
    const canManageUsers = userProfile?.status === "active" &&
      (userProfile?.role === "admin" ||
        (userProfile?.role === "staff" && userProfile?.admin_perms?.users === true));
    if (!canManageUsers) {
      return json({ message: "ليس لديك صلاحية تعديل كلمات مرور المستخدمين" }, 403);
    }
    const targetUserId = String(body.user_id ?? "").trim();
    const newPassword = String(body.new_password ?? "").trim();
    if (!targetUserId || newPassword.length < 6) {
      return json({ message: "كلمة المرور الجديدة يجب أن تكون 6 أحرف أو أرقام على الأقل" }, 400);
    }
    const { error: upErr } = await admin.auth.admin.updateUserById(targetUserId, {
      password: newPassword,
    });
    if (upErr) {
      return json({ message: "تعذر تحديث كلمة المرور" }, 400);
    }
    await admin.from("admin_audit_logs").insert({
      actor_id: who.user.id,
      actor_name: String(userProfile?.name ?? "المدير"),
      action: "admin_reset_password",
      entity_type: "users",
      entity_id: targetUserId,
      old_value: {},
      new_value: {},
      note: "إعادة تعيين كلمة مرور مستخدم",
    });
    return json({ status: "success", message: "تم تغيير كلمة مرور المستخدم بنجاح" });
  }

  // ---------------------------------------------------------------------------
  // A) الاستعلامات الفورية (يمن موبايل رصيد/باقات/سلفة، يمن 4G، ثابت/ADSL، عدن نت)
  // ---------------------------------------------------------------------------
  if (action === "query") {
    if (userProfile?.status !== "active") return json({ message: "حسابك غير فعال" }, 403);
    const scCfg = await loadConfig(resolveUserProfileId(body.gateway_profile));
    if (!scCfg || !scCfg.live_mode) {
      return json({ resultCode: "-1", resultDesc: "بوابة الاستعلام غير مفعّلة حالياً" }, 503);
    }
    const queryType = String(body.query_type ?? "");
    const mobile = String(body.mobile ?? "").trim();
    const num = String(body.num ?? "").trim();
    if (!mobile) return json({ message: "أدخل رقم الهاتف أو المشترك" }, 400);

    const { data: transIdRaw } = await admin.rpc("_next_sanaacash_transid");
    const transId = String(transIdRaw ?? Date.now());
    const token = generateToken(scCfg.password, transId, scCfg.username, mobile);

    const params = new URLSearchParams({ userid: scCfg.userid, mobile, transid: transId, token });
    let path = "";
    if (queryType === "yem_balance") {
      path = "yem";
      params.set("action", "query");
    } else if (queryType === "yem_offers") {
      path = "yem";
      params.set("action", "queryoffer");
    } else if (queryType === "yem_solfa") {
      path = "yem";
      params.set("action", "solfa");
    } else if (queryType === "yem4g_query") {
      path = "yem4g";
      params.set("action", "query");
    } else if (queryType === "post_query") {
      path = "post";
      params.set("action", "query");
    } else if (queryType === "adenet_query") {
      path = "adenet";
      params.set("action", "query");
      params.set("num", num || "3000");
    } else if (queryType === "elect_query" || queryType === "water_query") {
      path = "electwater";
      params.set("action", "query");
      params.set("act", queryType === "elect_query" ? "elect" : "water");
    } else {
      return json({ message: "نوع الاستعلام غير مدعوم" }, 400);
    }

    try {
      const r = await fetchJsonGet(`${scCfg.base_url}/${path}?${params.toString()}`, 25);
      const d = r.data ?? { resultCode: String(r.httpStatus), resultDesc: r.text };
      return json({ trans_id: transId, query_type: queryType, gateway_profile: scCfg.id, ...d });
    } catch (_) {
      return json({ resultCode: "-1", resultDesc: "تعذر الاتصال ببوابة صنعاء كاش حالياً" }, 502);
    }
  }

  // ---------------------------------------------------------------------------
  // B) كروت الواي فاي المباشرة من صنعاء كاش: جلب الشبكات (getnets) وجلب الفئات (getunits)
  // ---------------------------------------------------------------------------
  if (action === "wifi_getnets" || action === "wifi_getunits") {
    if (userProfile?.status !== "active") return json({ message: "حسابك غير فعال" }, 403);
    const scCfg = await loadConfig(resolveUserProfileId(body.gateway_profile));
    if (!scCfg || !scCfg.live_mode) {
      return json({ resultCode: "-1", resultDesc: "بوابة الواي فاي غير مفعّلة حالياً" }, 503);
    }
    const { data: transIdRaw } = await admin.rpc("_next_sanaacash_transid");
    const transId = String(transIdRaw ?? Date.now());
    const networkId = String(body.network_id ?? "").trim();
    if (action === "wifi_getunits" && !networkId) {
      return json({ message: "رقم الشبكة مطلوب" }, 400);
    }

    const callWifiCatalog = async (withMobileParam: boolean) => {
      const mobileVal = withMobileParam ? scCfg.userid : "";
      const token = generateToken(scCfg.password, transId, scCfg.username, mobileVal);
      const p = new URLSearchParams({
        action: action === "wifi_getnets" ? "getnets" : "getunits",
        userid: scCfg.userid,
        transid: transId,
        token,
      });
      if (withMobileParam) p.set("mobile", mobileVal);
      if (action === "wifi_getunits") p.set("networkid", networkId);
      return await fetchJsonGet(`${scCfg.base_url}/wifi?${p.toString()}`, 25);
    };

    try {
      let r = await callWifiCatalog(false);
      const code1 = String(r.data?.resultCode ?? "");
      if (code1 !== "0") {
        // بعض الخوادم تتحقق من وجود mobile في الاستعلام والتوكن
        const r2 = await callWifiCatalog(true);
        if (String(r2.data?.resultCode ?? "") === "0" || !r.data) r = r2;
      }
      return json(r.data ?? { resultCode: String(r.httpStatus), resultDesc: r.text });
    } catch (_) {
      return json({ resultCode: "-1", resultDesc: "تعذر جلب بيانات شبكات الواي فاي من المزود" }, 502);
    }
  }

  // ---------------------------------------------------------------------------
  // C) فحص رصيد الوكيل (info?action=balance) — يدعم بوابة الجنوب (default) وبوابة الشمال (north)
  // ---------------------------------------------------------------------------
  if (action === "agent_balance") {
    if (!isAdminUser) return json({ message: "للمدير والمشرفين فقط" }, 403);
    const scCfg = await loadConfig(String(body.gateway_profile ?? "default"));
    if (!scCfg) {
      return json({ resultCode: "-1", resultDesc: "بيانات البوابة المطلوبة غير مكتملة" }, 400);
    }
    const { data: transIdRaw } = await admin.rpc("_next_sanaacash_transid");
    const transId = String(transIdRaw ?? Date.now());
    const mobile = scCfg.userid;
    const token = generateToken(scCfg.password, transId, scCfg.username, mobile);
    const params = new URLSearchParams({ userid: scCfg.userid, mobile, transid: transId, token, action: "balance" });

    try {
      const r = await fetchJsonGet(`${scCfg.base_url}/info?${params.toString()}`, 25);
      const d = r.data ?? { resultCode: String(r.httpStatus), resultDesc: r.text };
      if (String(d.resultCode ?? "") === "0" && d.balance != null) {
        const balNum = Number(d.balance);
        if (Number.isFinite(balNum)) {
          await admin.from("sanaacash_config").update({
            last_balance: balNum,
            last_balance_at: new Date().toISOString(),
          }).eq("id", scCfg.id);
        }
      }
      return json({ trans_id: transId, gateway_profile: scCfg.id, ...d });
    } catch (_) {
      return json({ resultCode: "-1", resultDesc: "تعذر الاتصال بسيرفر صنعاء كاش" }, 502);
    }
  }

  // ---------------------------------------------------------------------------
  // D) فحص حالة عملية واحدة أو مزامنة كل المعلّقة (info?action=status)
  // ---------------------------------------------------------------------------
  const inspectOneTrans = async (scTxn: Record<string, unknown>) => {
    const scCfg = await loadConfig(String(scTxn.gateway_profile ?? "default"));
    if (!scCfg) {
      return { status: String(scTxn.status), trans_id: String(scTxn.trans_id), message: "تعذر تحميل إعدادات البوابة" };
    }
    const transId = String(scTxn.trans_id);
    const mobile = String(scTxn.mobile ?? scCfg.userid);
    const token = generateToken(scCfg.password, transId, scCfg.username, mobile);
    const params = new URLSearchParams({ userid: scCfg.userid, mobile, transid: transId, token, action: "status" });

    const r = await fetchJsonGet(`${scCfg.base_url}/info?${params.toString()}`, 25);
    const d = r.data ?? {};
    const code = String(d.resultCode ?? "");
    const desc = String(d.reason ?? d.resultDesc ?? "");

    if (code === "0") {
      const isBan = Number(d.isBan ?? 0);
      const isDone = Number(d.isDone ?? 0);
      if (isBan === 1) {
        const { data: fin } = await admin.rpc("_finalize_sanaacash_txn", {
          p_trans_id: transId,
          p_status: "failed",
          p_result_code: "ban",
          p_result_desc: desc || "ملغاة/محظورة من المزود",
          p_is_done: 0,
          p_is_ban: 1,
          p_seq: "",
          p_card_num: "",
          p_card_pass: "",
          p_raw: d,
        });
        return { ...(fin ?? {}), raw: d, message: desc || "تم إلغاء العملية وإرجاع المبلغ" };
      }
      if (isDone === 1) {
        const { data: fin } = await admin.rpc("_finalize_sanaacash_txn", {
          p_trans_id: transId,
          p_status: "success",
          p_result_code: "0",
          p_result_desc: desc || "تم التنفيذ بنجاح",
          p_is_done: 1,
          p_is_ban: 0,
          p_seq: "",
          p_card_num: "",
          p_card_pass: "",
          p_raw: d,
        });
        return { ...(fin ?? {}), raw: d, message: desc || "تم التنفيذ بنجاح" };
      }
      return { status: "pending", trans_id: transId, raw: d, message: desc || "العملية ما زالت قيد التنفيذ" };
    }

    return { status: String(scTxn.status), trans_id: transId, resultCode: code, raw: d, message: desc || "رد فحص الحالة" };
  };

  if (action === "check_status") {
    const transIdParam = String(body.trans_id ?? "").trim();
    const txnIdParam = String(body.txn_id ?? "").trim();
    let scTxn: Record<string, unknown> | null = null;
    if (transIdParam) {
      const { data } = await admin.from("sanaacash_transactions").select("*").eq("trans_id", transIdParam).maybeSingle();
      scTxn = data;
    } else if (txnIdParam) {
      const { data } = await admin.from("sanaacash_transactions").select("*").eq("txn_id", txnIdParam).maybeSingle();
      scTxn = data;
    }
    if (!scTxn) return json({ message: "العملية غير مسجلة في بوابة صنعاء كاش" }, 404);
    if (scTxn.user_id !== who.user.id && !isAdminUser) return json({ message: "غير مصرّح" }, 403);

    try {
      const res = await inspectOneTrans(scTxn);
      return json(res);
    } catch (_) {
      return json({ status: scTxn.status, trans_id: scTxn.trans_id, message: "تعذر الاتصال بالمزود حالياً" }, 502);
    }
  }

  if (action === "sync_pending") {
    if (!isAdminUser) return json({ message: "للمدير والمشرفين فقط" }, 403);
    const { data: pendingRows } = await admin
      .from("sanaacash_transactions")
      .select("*")
      .eq("status", "pending")
      .order("created_at", { ascending: false })
      .limit(20);

    let succeeded = 0;
    let failed = 0;
    let stillPending = 0;
    for (const row of pendingRows ?? []) {
      try {
        const res = await inspectOneTrans(row);
        if (res.status === "success") succeeded++;
        else if (res.status === "failed") failed++;
        else stillPending++;
      } catch (_) {
        stillPending++;
      }
    }
    return json({ checked: (pendingRows ?? []).length, succeeded, failed, still_pending: stillPending });
  }

  // ---------------------------------------------------------------------------
  // E) تنفيذ عملية التسديد/الشراء الحقيقية (dispatch)
  // ---------------------------------------------------------------------------
  const txnId = String(body.txn_id ?? "");
  if (!txnId) return json({ message: "txn_id مطلوب" }, 400);

  const { data: txn } = await admin.from("transactions").select("*").eq("id", txnId).maybeSingle();
  if (!txn || (txn.user_id !== who.user.id && !isAdminUser)) {
    return json({ message: "العملية غير موجودة" }, 404);
  }
  if (txn.status !== "pending") {
    return json({ status: txn.status, message: txn.admin_note ?? "", card_code: txn.card_code ?? "", trans_id: txn.external_ref ?? "" });
  }

  const { data: claimed } = await admin.rpc("_claim_topup", { p_txn: txnId });
  if (!claimed) return json({ status: "pending", message: "العملية قيد المعالجة حالياً" });

  // هل العملية مربوطة ببوابة صنعاء كاش؟
  const { data: scTxn } = await admin.from("sanaacash_transactions").select("*").eq("txn_id", txnId).maybeSingle();

  if (scTxn) {
    const transId = String(scTxn.trans_id);
    const rp = (scTxn.request_params ?? {}) as Record<string, unknown>;
    const scCfg = await loadConfig(String(scTxn.gateway_profile ?? rp.gateway_profile ?? "default"));
    if (!scCfg || !scCfg.live_mode || !scCfg.base_url) {
      const { data: fin } = await admin.rpc("_finalize_sanaacash_txn", {
        p_trans_id: transId,
        p_status: "failed",
        p_result_code: "config",
        p_result_desc: "بوابة صنعاء كاش غير مفعّلة",
        p_is_done: 0,
        p_is_ban: 0,
        p_seq: "",
        p_card_num: "",
        p_card_pass: "",
        p_raw: {},
      });
      return json({ ...(fin ?? {}), message: "بوابة صنعاء كاش غير مفعّلة وتم إرجاع المبلغ" });
    }

    if (String(rp.provider_id ?? "") === "yemen_mobile" && scCfg.id === "default" && String(rp.number_region ?? "") === "north") {
      const msg = "هذا الرقم تابع للشمال، لا يمكن تسديده عبر بوابة الجنوب. يرجى استخدام بوابة الشمال.";
      const { data: fin } = await admin.rpc("_finalize_sanaacash_txn", {
        p_trans_id: transId,
        p_status: "failed",
        p_result_code: "region_blocked",
        p_result_desc: msg,
        p_is_done: 0,
        p_is_ban: 0,
        p_seq: "",
        p_card_num: "",
        p_card_pass: "",
        p_raw: {},
      });
      return json({ ...(fin ?? {}), message: msg });
    }

    const mobile = String(scTxn.mobile ?? "");
    const amountStr = fmtAmount(scTxn.amount);
    const token = generateToken(scCfg.password, transId, scCfg.username, mobile);
    await admin.from("sanaacash_transactions").update({ token_used: token }).eq("trans_id", transId);

    const opCode = String(scTxn.operator_code ?? rp.operator_code ?? "").trim();
    const service = String(scTxn.service ?? "");
    const params = new URLSearchParams({
      userid: scCfg.userid,
      mobile,
      transid: transId,
      token,
    });

    let endpointPath = "";
    if (service === "offeryem") {
      endpointPath = "offeryem";
      params.set("action", "billoffer");
      params.set("offerkey", opCode);
      params.set("method", String(rp.method ?? "New"));
      params.set("solfa", String(rp.solfa ?? "N"));
    } else if (service === "yem") {
      endpointPath = "yem";
      params.set("action", "bill");
      params.set("amount", amountStr);
    } else if (service === "yem4g") {
      endpointPath = "yem4g";
      params.set("action", "bill");
      params.set("amount", amountStr);
      params.set("type", String(rp.yem4g_type ?? "2"));
    } else if (service === "post") {
      endpointPath = "post";
      params.set("action", "bill");
      params.set("amount", amountStr);
      params.set("type", String(rp.provider_id) === "landline" ? "line" : "adsl");
    } else if (service === "adenet") {
      endpointPath = "adenet";
      params.set("action", "bill");
      params.set("num", opCode || amountStr);
    } else if (service === "mtn") {
      endpointPath = "mtn";
      params.set("action", "bill");
      params.set("type", String(rp.line_type ?? "prepaid"));
      if (opCode.startsWith("mtn:")) {
        params.set("num", opCode.split(":")[1]);
      } else {
        params.set("num", amountStr);
        params.set("israsid", "1");
      }
    } else if (service === "mtnoffer") {
      endpointPath = "mtnoffer";
      params.set("num", opCode);
    } else if (service === "sabaoffer") {
      endpointPath = "sabaoffer";
      params.set("num", opCode.replace(/^sabaoffer:/, ""));
    } else if (service === "sabaphone") {
      endpointPath = "sabaphone";
      params.set("action", "bill");
      params.set("num", opCode.replace(/^sabaphone:/, ""));
    } else if (service === "sabaunits") {
      endpointPath = "sabaunits";
      params.set("num", amountStr);
    } else if (service === "sbay") {
      endpointPath = "sbay";
      params.set("action", "bill");
      params.set("num", opCode.startsWith("sbay:") ? opCode.split(":")[1] : amountStr);
    } else if (service === "sbayoffer") {
      endpointPath = "sbayoffer";
      params.set("num", opCode.replace(/^sbayoffer:/, ""));
    } else if (service === "why") {
      endpointPath = "why";
      params.set("action", "bill");
      if (opCode.startsWith("why:")) {
        params.set("num", opCode.split(":")[1]);
      } else if (opCode.startsWith("whypkg:")) {
        params.set("num", amountStr);
        params.set("packageid", opCode.split(":")[1]);
      } else {
        params.set("num", amountStr);
        params.set("rasid", amountStr);
      }
    } else if (service === "wifi_bill") {
      endpointPath = "wifi";
      params.set("action", "bill");
      params.set("wifinetwork", String(rp.wifinetwork ?? ""));
      params.set("wifiunit", String(rp.wifiunit ?? opCode));
    } else if (service === "gameswcards") {
      endpointPath = "gameswcards";
      params.set("type", String(rp.type ?? ""));
      params.set("uniqcode", String(rp.uniqcode ?? opCode));
      params.set("playerid", String(rp.playerid ?? mobile));
      if (rp.playername) params.set("playername", String(rp.playername));
      if (rp.zoneid) params.set("zoneid", String(rp.zoneid));
      if (rp.email) params.set("email", String(rp.email));
    } else {
      const { data: fin } = await admin.rpc("_finalize_sanaacash_txn", {
        p_trans_id: transId,
        p_status: "failed",
        p_result_code: "unsupported",
        p_result_desc: `مسار الخدمة (${service}) غير مدعوم`,
        p_is_done: 0,
        p_is_ban: 0,
        p_seq: "",
        p_card_num: "",
        p_card_pass: "",
        p_raw: {},
      });
      return json({ ...(fin ?? {}), message: "مسار الخدمة غير مدعوم وتم إرجاع المبلغ" });
    }

    // تمرير رابط الـ Webhook وكلمة سر العملية الخاصة
    params.set("backurl", webhookUrl);
    params.set("backpass", String(scTxn.backpass ?? ""));

    const finalUrl = `${scCfg.base_url}/${endpointPath}?${params.toString()}`;
    let fetchRes: { okHttp: boolean; httpStatus: number; text: string; data: Record<string, unknown> | null };
    try {
      fetchRes = await fetchJsonGet(finalUrl, 30);
    } catch (_) {
      // انقطاع أو انتهاء مهلة: العملية تبقى معلّقة ليتم تتبعها عبر info?action=status أو Webhook
      await admin.rpc("_finalize_sanaacash_txn", {
        p_trans_id: transId,
        p_status: "pending",
        p_result_code: "-2",
        p_result_desc: "تعذّر تأكيد الاستجابة من صنعاء كاش، جاري تتبع العملية",
        p_is_done: 0,
        p_is_ban: 0,
        p_seq: "",
        p_card_num: "",
        p_card_pass: "",
        p_raw: {},
      });
      return json({
        status: "pending",
        trans_id: transId,
        message: "تعذّر تأكيد النتيجة فوراً من المزود، العملية معلّقة وسيتم تتبعها تلقائياً",
      });
    }

    if (fetchRes.httpStatus >= 500) {
      await admin.rpc("_finalize_sanaacash_txn", {
        p_trans_id: transId,
        p_status: "pending",
        p_result_code: "-2",
        p_result_desc: `خطأ خادم المزود (${fetchRes.httpStatus}) - قيد المتابعة`,
        p_is_done: 0,
        p_is_ban: 0,
        p_seq: "",
        p_card_num: "",
        p_card_pass: "",
        p_raw: fetchRes.data ?? { raw: fetchRes.text.slice(0, 500) },
      });
      return json({ status: "pending", trans_id: transId, message: "خطأ مؤقت من المزود، العملية معلّقة للمتابعة" });
    }

    const d = fetchRes.data ?? {};
    const rCode = String(d.resultCode ?? "").trim();
    const rDesc = String(d.resultDesc ?? d.message ?? d.msg ?? fetchRes.text.slice(0, 200)).trim();
    const seq = String(d.sequenceId ?? d.ref_id ?? "").trim();
    const cardNum = String(d.card_number ?? "").trim();
    const cardPass = String(d.card_password ?? "").trim();

    // قواعد معالجة الردود من مواصفات صنعاء كاش:
    // -2 أو "under process" => تبقى pending ليتم تتبعها بالويبهوك أو status
    // "0" => نجاح فوري
    // "10xx" أو أي خطأ صريح => فشل + إرجاع المبلغ تلقائياً لمحفظة المستخدم
    let nextStatus = "failed";
    if (isUnderProcess(rCode, rDesc)) {
      nextStatus = "pending";
    } else if (rCode === "0") {
      nextStatus = "success";
    }

    const { data: fin } = await admin.rpc("_finalize_sanaacash_txn", {
      p_trans_id: transId,
      p_status: nextStatus,
      p_result_code: rCode || String(fetchRes.httpStatus),
      p_result_desc: rDesc,
      p_is_done: nextStatus === "success" ? 1 : 0,
      p_is_ban: 0,
      p_seq: seq,
      p_card_num: cardNum,
      p_card_pass: cardPass,
      p_raw: d,
    });

    const msgOut = nextStatus === "success"
      ? (rDesc === "success" || !rDesc ? "تم التنفيذ بنجاح عبر صنعاء كاش" : rDesc)
      : nextStatus === "pending"
      ? (rDesc || "العملية قيد المعالجة لدى صنعاء كاش")
      : (rDesc || `فشل من المزود (${rCode || fetchRes.httpStatus})`);

    return json({ ...(fin ?? {}), trans_id: transId, resultCode: rCode, raw: d, message: msgOut });
  }

  // ---------------------------------------------------------------------------
  // F) المسار العام الاحتياطي (provider_gateway) للشركات غير المربوطة بصنعاء كاش
  // ---------------------------------------------------------------------------
  const finalizeGeneric = async (ok: boolean, ref: string, msg: string) => {
    const { data } = await admin.rpc("_finalize_topup", {
      p_txn: txnId,
      p_ok: ok,
      p_ref: ref,
      p_msg: msg,
    });
    return json({ ...(data ?? {}), message: msg });
  };

  const providerId = String(txn.details?.provider_id ?? "");
  const { data: gw } = await admin.from("provider_gateway").select("*").eq("provider_id", providerId).maybeSingle();
  if (!gw || gw.mode !== "live" || !gw.api_url) {
    return await finalizeGeneric(false, "", "الربط مع الشركة غير مفعّل");
  }

  const vars = {
    target: String(txn.target ?? ""),
    amount: String(txn.amount ?? ""),
    code: String(txn.details?.operator_code ?? ""),
    ref: txnId,
  };

  const method = String(gw.http_method ?? "POST").toUpperCase();
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  for (const [k, v] of Object.entries((gw.headers ?? {}) as Record<string, string>)) {
    headers[k] = fill(String(v), vars, "raw");
  }
  const endpoint = fill(String(gw.api_url), vars, "url");
  const reqBody = method === "GET" || method === "HEAD" ? undefined : fill(String(gw.body_template ?? ""), vars, "json");

  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), Math.max(5, Number(gw.timeout_sec ?? 25)) * 1000);
  let res: Response;
  try {
    res = await fetch(endpoint, { method, headers, body: reqBody, signal: ctrl.signal });
  } catch (_) {
    clearTimeout(timer);
    return json({ status: "pending", message: "تعذّر تأكيد النتيجة من الشركة، العملية معلّقة وستراجعها الإدارة" });
  }
  clearTimeout(timer);

  const text = await res.text();
  let parsed: unknown = null;
  try { parsed = JSON.parse(text); } catch (_) { /* ignore */ }
  if (res.status >= 500) {
    return json({ status: "pending", message: "خطأ مؤقت من الشركة، العملية معلّقة وستراجعها الإدارة" });
  }

  const ref = String(pick(parsed, gw.ref_path ?? "") ?? "");
  const errMsg = String(pick(parsed, gw.message_path ?? "") ?? "").slice(0, 200);
  const ok = gw.success_path
    ? res.ok && String(pick(parsed, gw.success_path)) === String(gw.success_value ?? "")
    : res.ok;

  return await finalizeGeneric(ok, ref, ok ? errMsg : (errMsg || `رفضت الشركة الطلب (${res.status})`));
});
