import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type" };
const escapeHtml = (value: string) => value.replace(/[&<>"']/g, (char) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[char]!);
const html = (token: string, gymName: string) => `<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><title>Join ${escapeHtml(gymName)}</title><style>body{font-family:Arial;background:#080d0b;color:#f4fff7;padding:24px;max-width:480px;margin:auto}input,select,button{box-sizing:border-box;width:100%;padding:14px;margin:8px 0;border-radius:10px;border:1px solid #294333;background:#111a15;color:#fff}button{background:#39d98a;color:#080d0b;font-weight:bold;border:0}small{color:#8b9a90}</style></head><body><h2>${escapeHtml(gymName)}</h2><p>New member registration</p><form method="POST"><input type="hidden" name="token" value="${escapeHtml(token)}"><input name="name" placeholder="Full name" required maxlength="100"><input name="phone" placeholder="10-digit mobile number" required pattern="[0-9]{10}"><input name="age" type="number" placeholder="Age (optional)" min="13" max="100"><input name="address" placeholder="Address (optional)" maxlength="250"><select name="plan"><option>Monthly</option><option>Quarterly</option><option>Yearly</option></select><button type="submit">Submit registration</button></form><small>Your request will be sent to the gym owner for approval. Submitting does not activate a membership.</small></body></html>`;
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const url = new URL(req.url);
  const token = req.method === "GET" ? url.searchParams.get("token") : (await req.clone().formData()).get("token")?.toString();
  if (!token) return new Response("Registration link is invalid.", { status: 400, headers: cors });
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: gym, error } = await admin.from("gyms").select("id,name").eq("registration_token", token).maybeSingle();
  if (error || !gym) return new Response("Gym registration link not found.", { status: 404, headers: cors });
  if (req.method === "GET") return new Response(html(token, gym.name), {
    status: 200,
    headers: {
      "content-type": "text/html; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
    },
  });
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405, headers: cors });
  const form = await req.formData();
  const name = String(form.get("name") ?? "").trim(), phone = String(form.get("phone") ?? "").trim();
  const ageRaw = String(form.get("age") ?? "").trim(), age = ageRaw ? Number(ageRaw) : null;
  const address = String(form.get("address") ?? "").trim(), plan = String(form.get("plan") ?? "Monthly");
  if (!name || name.length > 100 || !/^\d{10}$/.test(phone) || address.length > 250 || (age !== null && (!Number.isInteger(age) || age < 13 || age > 100)) || !["Monthly","Quarterly","Yearly"].includes(plan)) return new Response("Please check your details and submit again.", { status: 400, headers: { ...cors, "content-type": "text/plain; charset=utf-8" } });
  const { error: insertError } = await admin.from("member_requests").insert({ gym_id: gym.id, name, phone, age, address: address || null, plan });
  if (insertError) return new Response("Could not submit your request. Please try again later.", { status: 500, headers: cors });
  return new Response("<!doctype html><meta name='viewport' content='width=device-width'><body style='font-family:Arial;background:#080d0b;color:#f4fff7;padding:28px'><h2>Request submitted</h2><p>Your registration request has been sent to the gym owner. Your membership starts only after approval.</p></body>", { headers: { ...cors, "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } });
});