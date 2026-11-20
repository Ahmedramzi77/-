// supabase/functions/sanaacash-webhook/index.ts
// يستقبل إشعارات Webhook (backurl) القادمة من بوابة صنعاء كاش:
// ?action=done|ban&backpass=xxx&transid=xxx&message=xxx
// عند action=done تُعتمد العملية؛ وعند action=ban تُلغى العملية ويُرجع المبلغ لمحفظة العميل تلقائياً.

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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });

  const u = new URL(req.url);
  let action = (u.searchParams.get("action") ?? "").trim().toLowerCase();
  let backpass = (u.searchParams.get("backpass") ?? "").trim();
  let transid = (u.searchParams.get("transid") ?? "").trim();
  let message = (u.searchParams.get("message") ?? "").trim();

  if (req.method === "POST") {
    try {
      const ct = req.headers.get("content-type") ?? "";
      if (ct.includes("application/json")) {
        const b = await req.json();
        action = action || String(b.action ?? "").trim().toLowerCase();
        backpass = backpass || String(b.backpass ?? "").trim();
        transid = transid || String(b.transid ?? "").trim();
        message = message || String(b.message ?? "").trim();
      } else if (ct.includes("application/x-www-form-urlencoded")) {
        const fd = await req.formData();
        action = action || String(fd.get("action") ?? "").trim().toLowerCase();
        backpass = backpass || String(fd.get("backpass") ?? "").trim();
        transid = transid || String(fd.get("transid") ?? "").trim();
        message = message || String(fd.get("message") ?? "").trim();
      }
    } catch (_) { /* ignore */ }
  }

  if (!transid || !action) {
    return json({ ok: false, message: "transid و action مطلوبان" }, 400);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(supabaseUrl, serviceKey);

  const { data: scTxn } = await admin
    .from("sanaacash_transactions")
    .select("trans_id, backpass, status")
    .eq("trans_id", transid)
    .maybeSingle();

  if (!scTxn) {
    return json({ ok: false, message: "العملية غير موجودة" }, 404);
  }

  // التحقق من مطابقة كلمة سر العملية المحفوظة قبل السماح بأي تحديث
  if (!backpass || backpass !== String(scTxn.backpass ?? "")) {
    return json({ ok: false, message: "backpass غير متطابق" }, 403);
  }

  if (action !== "done" && action !== "ban") {
    return json({ ok: false, message: "قيمة action غير صالحة" }, 400);
  }

  const nextStatus = action === "done" ? "success" : "failed";
  const { data: fin, error } = await admin.rpc("_finalize_sanaacash_txn", {
    p_trans_id: transid,
    p_status: nextStatus,
    p_result_code: action === "done" ? "0" : "ban",
    p_result_desc: message || (action === "done" ? "تم التنفيذ عبر Webhook" : "تم إلغاء العملية عبر Webhook"),
    p_is_done: action === "done" ? 1 : 0,
    p_is_ban: action === "ban" ? 1 : 0,
    p_seq: "",
    p_card_num: "",
    p_card_pass: "",
    p_raw: { webhook: true, action, transid, message },
  });

  if (error) {
    return json({ ok: false, message: error.message }, 500);
  }
  return json({ ok: true, ...(fin ?? {}) });
});
