// BERKALA — create-account Edge Function
// Required secrets: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY, ALLOWED_ORIGIN
// ALLOWED_ORIGIN is a comma-separated exact origin allow-list.
// Never expose the service-role key to the browser.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { resolveAccountRole } from "./roles.ts";

// Exact origins used by the hosted app and the Android WebViewAssetLoader.
const allowedOrigins = [
  "https://iyangoktavian-png.github.io",
  "https://appassets.androidplatform.net",
  ...(Deno.env.get("ALLOWED_ORIGIN") || "")
    .split(",").map((value) => value.trim()).filter(Boolean),
].filter((value, index, all) => all.indexOf(value) === index);

function corsFor(req: Request): Record<string, string> {
  const origin = req.headers.get("Origin") || "";
  const headers: Record<string, string> = {
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowedOrigins.includes(origin)) headers["Access-Control-Allow-Origin"] = origin;
  return headers;
}

function reply(status: number, body: Record<string, unknown>, req: Request) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsFor(req), "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  const origin = req.headers.get("Origin") || "";
  if (origin && !allowedOrigins.includes(origin)) {
    return new Response("Origin tidak diizinkan.", { status: 403 });
  }
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsFor(req) });
  if (req.method !== "POST") return reply(405, { error: "Method tidak diizinkan." }, req);

  const token = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return reply(401, { error: "Silakan login terlebih dahulu." }, req);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceKey) {
    return reply(500, { error: "Konfigurasi server belum lengkap." }, req);
  }

  const callerClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: authData, error: authError } = await callerClient.auth.getUser(token);
  if (authError || !authData.user) return reply(401, { error: "Sesi login tidak valid." }, req);

  const adminClient = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: caller, error: profileError } = await adminClient
    .from("profiles")
    .select("id, role, active, team_id")
    .eq("id", authData.user.id)
    .maybeSingle();

  if (profileError) return reply(500, { error: "Gagal memeriksa hak akses." }, req);
  if (!caller?.active || !["ADMIN", "KA_SPPG"].includes(caller.role)) {
    return reply(403, { error: "Hanya ADMIN dan KA SPPG aktif yang boleh membuat akun." }, req);
  }
  if (!caller.team_id) {
    return reply(409, { error: "Tim akun pengelola belum disiapkan oleh pemilik project." }, req);
  }

  let input: Record<string, unknown>;
  try { input = await req.json(); } catch {
    return reply(400, { error: "Format data tidak valid." }, req);
  }

  const fullName = String(input.full_name || "").trim();
  const email = String(input.email || "").trim().toLowerCase();
  const password = String(input.password || "");
  const requestedRole = String(input.role || "ASLAP").toUpperCase();

  if (fullName.length < 2 || fullName.length > 100) {
    return reply(400, { error: "Nama harus berisi 2–100 karakter." }, req);
  }
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return reply(400, { error: "Alamat email tidak valid." }, req);
  }
  if (password.length < 10 || password.length > 72) {
    return reply(400, { error: "Password awal harus 10–72 karakter." }, req);
  }
  // The helper enforces the five-role allow-list and KA_SPPG restriction.
  const assignedRole = resolveAccountRole(caller.role, requestedRole);
  if (!assignedRole) {
    return reply(400, { error: "Jabatan akun tidak dikenal atau tidak diizinkan." }, req);
  }
  const { data: created, error: createError } = await adminClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  });
  if (createError || !created.user) {
    return reply(400, { error: createError?.message || "Akun gagal dibuat." }, req);
  }

  const { error: profileUpdateError } = await adminClient.from("profiles")
    .update({
      role: assignedRole,
      full_name: fullName,
      team_id: caller.team_id,
      updated_at: new Date().toISOString(),
    })
    .eq("id", created.user.id);

  if (profileUpdateError) {
    await adminClient.auth.admin.deleteUser(created.user.id);
    return reply(500, { error: "Profil akun gagal disiapkan." }, req);
  }

  const { error: membershipError } = await adminClient.from("team_members").upsert({
    team_id: caller.team_id,
    user_id: created.user.id,
    team_role: "member",
  });
  if (membershipError) {
    await adminClient.auth.admin.deleteUser(created.user.id);
    return reply(500, { error: "Akun tidak dapat ditambahkan ke tim. Pembuatan akun dibatalkan." }, req);
  }

  const { error: auditError } = await adminClient.from("audit_logs").insert({
    actor_id: authData.user.id,
    action: "account.created",
    details: { created_user_id: created.user.id, assigned_role: assignedRole },
  });
  if (auditError) {
    // The account is already safely created and assigned; audit failure is logged server-side.
    console.error("BERKALA audit log insert failed", auditError.message);
  }

  return reply(200, {
    ok: true,
    user: { id: created.user.id, email: created.user.email, full_name: fullName, role: assignedRole },
  }, req);
});
