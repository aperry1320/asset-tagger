// Asset Tagger: invite / create / assign / delete users. Runs server-side with the service role key
// (never shipped to the browser). Caller must be signed in; permissions are checked here:
//   god   – any role, any site, delete users
//   admin – may only add Techs (DB role 'user') to sites they administer, and remove them again
// (v2.2: the app shows role 'user' as "Tech").
import { createClient } from "npm:@supabase/supabase-js@2.118.0";

// v5 (security review): CORS limited to the app's own origin (+ localhost for testing), invite links may only point
// back into the app, ids/emails validated, and an Admin no longer learns another account's role.
// v6 (custom domain): the app is moving to https://asset-tagger.com (www redirects there). The old github.io address
// stays allowed so nothing breaks during and after the switch.
// v7 (homepage): the app moved to https://asset-tagger.com/app/ (the root is now the company homepage), so that is the
// default invite/reset destination. Any path on asset-tagger.com is still accepted; the CORS allow-list is unchanged.
const APP_ORIGIN = "https://aperry1320.github.io";
const APP_URL = "https://asset-tagger.com/app/";
const NEW_ORIGINS = ["https://asset-tagger.com", "https://www.asset-tagger.com"];
const LOCAL = /^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const SITE_ID = /^[A-Za-z0-9._:-]{1,100}$/;
const corsFor = (origin: string | null) => ({
  "Access-Control-Allow-Origin": origin && (origin === APP_ORIGIN || NEW_ORIGINS.includes(origin) || LOCAL.test(origin)) ? origin : APP_ORIGIN,
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
});
const safeRedirect = (r: unknown) => {
  if (r === undefined || r === null || r === "") return APP_URL;
  const s = String(r);
  try {
    const u = new URL(s);
    if (u.origin === APP_ORIGIN && u.pathname.startsWith("/asset-tagger/")) return s;
    if (NEW_ORIGINS.includes(u.origin)) return s; // served from the root of the custom domain
  } catch { /* fall through */ }
  return null;
};

Deno.serve(async (req) => {
  const cors = corsFor(req.headers.get("Origin"));
  const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "POST only" }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  const { data: u, error: ue } = await admin.auth.getUser(token);
  if (ue || !u?.user) return json({ error: "Not signed in" }, 401);
  const { data: me } = await admin.from("profiles").select("id,role").eq("id", u.user.id).single();
  if (!me || (me.role !== "god" && me.role !== "admin")) return json({ error: "Only God or Admin accounts can manage users" }, 403);
  const isGod = me.role === "god";

  let body: any; try { body = await req.json(); } catch { return json({ error: "Bad JSON" }, 400); }
  if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "Bad request" }, 400);
  const action = body.action || "invite";

  const adminsSite = async (sid: string) => {
    if (isGod) return true;
    const { data } = await admin.from("site_admins").select("site_id").eq("site_id", sid).eq("user_id", me.id).maybeSingle();
    return !!data;
  };

  if (action === "delete") {
    if (!isGod) return json({ error: "Only God can delete accounts" }, 403);
    if (!UUID.test(String(body.user_id || "")) || body.user_id === me.id) return json({ error: "Bad user" }, 400);
    const { error } = await admin.auth.admin.deleteUser(body.user_id);
    return error ? json({ error: error.message }, 400) : json({ ok: true });
  }

  if (action === "unassign") {
    const sid = String(body.site_id || ""), uid = String(body.user_id || "");
    if (!SITE_ID.test(sid) || !UUID.test(uid)) return json({ error: "Bad request" }, 400);
    if (!(await adminsSite(sid))) return json({ error: "You don't manage that site" }, 403);
    const { error } = await admin.from("site_members").delete().eq("site_id", sid).eq("user_id", uid);
    return error ? json({ error: error.message }, 400) : json({ ok: true });
  }

  if (action !== "invite") return json({ error: "Unknown action" }, 400);
  const email = String(body.email || "").trim().toLowerCase();
  const role = String(body.role || "user");
  const site = body.site_id ? String(body.site_id) : "";
  const fullName = String(body.full_name || "").trim().slice(0, 120);
  const password = body.password ? String(body.password) : "";
  if (email.length > 254 || !/^[^@\s<>"',;]+@[^@\s<>"',;]+\.[^@\s<>"',;]+$/.test(email)) return json({ error: "Enter a valid email" }, 400);
  if (site && !SITE_ID.test(site)) return json({ error: "Bad site" }, 400);
  const redirectTo = safeRedirect(body.redirect_to);
  if (!redirectTo) return json({ error: "Bad redirect" }, 400);
  if (!["god", "admin", "user"].includes(role)) return json({ error: "Bad role" }, 400);
  if (!isGod && role !== "user") return json({ error: "Admins can only add Techs" }, 403);
  if (!isGod && !site) return json({ error: "Choose one of your sites" }, 400);
  if (site && !(await adminsSite(site))) return json({ error: "You don't manage that site" }, 403);
  if (password && (password.length < 8 || password.length > 72)) return json({ error: "Temporary password must be 8 to 72 characters" }, 400);

  // Existing account?
  let { data: prof } = await admin.from("profiles").select("id,role,email").eq("email", email).maybeSingle();
  let created = false, emailed = false;
  if (!prof) {
    let res;
    if (password) res = await admin.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { full_name: fullName } });
    else res = await admin.auth.admin.inviteUserByEmail(email, { redirectTo, data: { full_name: fullName } });
    if (res.error) return json({ error: res.error.message }, 400);
    created = true; emailed = !password;
    const id = res.data.user!.id;
    await admin.from("profiles").upsert({ id, email, full_name: fullName, role: "user" }, { onConflict: "id" });
    prof = { id, role: "user", email };
  }
  // Role: god may set any role; nobody is ever downgraded by an admin's invite.
  const rank: Record<string, number> = { user: 0, admin: 1, god: 2 };
  let newRole = prof.role;
  if (isGod && body.set_role) newRole = role;
  else if (rank[role] > rank[prof.role]) newRole = role;
  if (newRole !== prof.role) {
    const { error } = await admin.from("profiles").update({ role: newRole }).eq("id", prof.id);
    if (error) return json({ error: error.message }, 400);
  }
  if (fullName) await admin.from("profiles").update({ full_name: fullName }).eq("id", prof.id).eq("full_name", "");
  if (site) {
    const table = role === "admin" ? "site_admins" : "site_members";
    const { error } = await admin.from(table).upsert({ site_id: site, user_id: prof.id }, { onConflict: "site_id,user_id", ignoreDuplicates: true });
    if (error) return json({ error: error.message }, 400);
  }
  // Only God is told an existing account's role; an Admin just learns the person was added.
  return json(isGod ? { ok: true, user_id: prof.id, created, emailed, role: newRole } : { ok: true, user_id: prof.id, created, emailed });
});
