// BERKALA — create-account Edge Function
// Deploy: supabase functions deploy create-account
// Required secrets: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
// Never expose the service-role key to the browser.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const allowedOrigins = (Deno.env.get("ALLOWED_ORIGIN") || "")
  .split(",").map((value) => value.trim()).filter(Boolean);

function corsFor(req: Request): HeadersInit {
  const origin = req.headers.get("Origin") || "";
  const headers: HeadersInit = {
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
  if (origin && allowedOrigins.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

function reply(status: number, body: Record<string, unknown>, req: Request) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsFor(req), "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  const origin = req.headers.get("Origin") || "";\n  if (origin && !allowedOrigins.includes(origin)) return new Response("Origin tidak diizinkan.", { status: 403 });\n  if (req.method === "OPTIONS") return new Response("ok", { headers: corsFor(req) });
  if (req.method !== "POST") return reply(405, { error: "Method tidak diizinkan." });

  const authHeader = req.headers.get("Authorization") || "";
  const token = authHeader.replace(/^Bearer\s+/i, "");
  if (!token) return reply(401, { error: "Silakan login terlebih dahulu." });

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  if (!supabaseUrl || !anonKey || !serviceKey) {
    return reply(500, { error: "Konfigurasi server belum lengkap." });
  }

  const callerClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
  const { data: authData, error: authError } = await callerClient.auth.getUser(token);
  if (authError || !authData.user) return reply(401, { error: "Sesi login tidak valid." });

  const adminClient = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: caller, error: profileError } = await adminClient
    .from("profiles")
    .select("id, role, active, team_id")
    .eq("id", authData.user.id)
    .maybeSingle();

  if (profileError) return reply(500, { error: "Gagal memeriksa hak akses." });
  if (!caller?.active || !["ADMIN", "KA_SPPG"].includes(caller.role)) {
    return reply(403, { error: "Hanya ADMIN dan KA SPPG aktif yang boleh membuat akun." });
  }

  if (!caller.team_id) return reply(409, { error: "Tim akun pengelola belum disiapkan oleh pemilik project." });\n\n  let input: Record<string, unknown>;
  try { input = await req.json(); } catch { return reply(400, { error: "Format data tidak valid." }); }

  const fullName = String(input.full_name || "").trim();
  const email = String(input.email || "").trim().toLowerCase();
  const password = String(input.password || "");
  const requestedRole = String(input.role || "ASLAP").toUpperCase();
  const allowedRoles = ["ADMIN", "ASLAP", "KA_SPPG", "AG", "AK"];

  if (fullName.length < 2 || fullName.length > 100) {
    return reply(400, { error: "Nama harus berisi 2–100 karakter." });
  }
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return reply(400, { error: "Alamat email tidak valid." });
  }
  if (password.length < 10 || password.length > 72) {
    return reply(400, { error: "Password awal harus 10–72 karakter." });
  }
  if (!allowedRoles.includes(requestedRole)) {
    return reply(400, { error: "Jabatan akun tidak dikenal." });
  }

  // KA_SPPG can create accounts, but cannot assign elevated roles.
  const assignedRole = caller.role === "ADMIN" ? requestedRole : "ASLAP";

  const { data: created, error: createError } = await adminClient.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  });

  if (createError || !created.user) {
    return reply(400, { error: createError?.message || "Akun gagal dibuat." });
  }

  // The database trigger creates the profile with ASLAP. Only ADMIN may
  // promote it to another one of the five official roles.
  if (caller.role === "ADMIN" && assignedRole !== "ASLAP") {
    const { error: roleError } = await adminClient
      .from("profiles")
      .update({ role: assignedRole, full_name: fullName, team_id: caller.team_id, updated_at: new Date().toISOString() })
      .eq("id", created.user.id);
    if (roleError) {
      await adminClient.auth.admin.deleteUser(created.user.id);
      return reply(500, { error: "Akun tidak dapat diselesaikan karena jabatan gagal disimpan." });
    }
  } else {
    const { error: profileUpdateError } = await adminClient.from("profiles")
      .update({ full_name: fullName, team_id: caller.team_id, updated_at: new Date().toISOString() })
      .eq("id", created.user.id);
    if (profileUpdateError) {
      await adminClient.auth.admin.deleteUser(created.user.id);
      return reply(500, { error: "Profil akun gagal disiapkan." });
    }
  }

  const { error: membershipError } = await adminClient.from("team_members").upsert({\n    team_id: caller.team_id, user_id: created.user.id, team_role: "member"\n  });\n  if (membershipError) {\n    await adminClient.auth.admin.deleteUser(created.user.id);\n    return reply(500, { error: "Akun tidak dapat ditambahkan ke tim. Pembuatan akun dibatalkan." });\n  }\n\n  await adminClient.from("audit_logs").insert({
    actor_id: authData.user.id,
    action: "account.created",
    details: { created_user_id: created.user.id, assigned_role: assignedRole },
  });

  return reply(200, {
    ok: true,
    user: { id: created.user.id, email: created.user.email, full_name: fullName, role: assignedRole },
  });
});
