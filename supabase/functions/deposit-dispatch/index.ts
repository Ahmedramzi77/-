// supabase/functions/deposit-dispatch/index.ts
// تم إيقاف التغذية التلقائية نهائياً — التطبيق يعتمد التغذية اليدوية الموثّقة بالإيصال (حوالة مالية / إيداع بنكي)

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve((req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  return new Response(
    JSON.stringify({
      status: "disabled",
      message: "تم إيقاف التغذية التلقائية نهائياً. يرجى استخدام التغذية اليدوية (حوالة مالية أو إيداع بنكي) وإرفاق صورة الإيصال.",
    }),
    {
      status: 410,
      headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
    },
  );
});
