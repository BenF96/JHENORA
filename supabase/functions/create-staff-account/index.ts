// Supabase Edge Function: create-staff-account
//
// Lets an authenticated admin add a staff member or officer (Registrar, Guidance Counselor,
// SSC President, ...) with a role title the admin types and an access level the admin picks.
// Like create-display-account, this runs server-side with the service-role key so the new
// login is created without signing the admin out (client-side sign-up would switch the
// caller's session to the new account).
//
// Access levels:
//   "post_everyone" -> role 'staff', staff_can_post = true  (posts visible to everyone)
//   "view_only"     -> role 'staff', staff_can_post = false (reads like a student)
//   "faculty"       -> role 'faculty'; the title is stored as their profession
// Accounts are created already approved (an admin made them) with the email confirmed.
//
// Requires supabase/migrations/20261218000003_add_staff_accounts.sql to have been run first.
// Deploy (with default JWT verification, do NOT pass --no-verify-jwt):
//   supabase functions deploy create-staff-account
//
// Request body (JSON):
//   { "email", "password", "first_name", "middle_name"?, "last_name",
//     "department"?, "position", "access" }
// Response (JSON):
//   200 { "success": true, "uid": string }
//   4xx/5xx { "error": string }

import { createClient } from "npm:@supabase/supabase-js@2";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

const ACCESS_LEVELS = ["post_everyone", "view_only", "faculty"] as const;
type AccessLevel = typeof ACCESS_LEVELS[number];

const MAX_TEXT = 100;

function jsonResponse(body: Record<string, unknown>, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function clean(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return jsonResponse({ error: "Missing Authorization header" }, 401);
  }
  const callerJwt = authHeader.replace(/^Bearer\s+/i, "");

  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(supabaseUrl, serviceRoleKey);

  // 1. The caller must be an admin.
  const { data: callerData, error: callerError } = await admin.auth.getUser(callerJwt);
  if (callerError || !callerData?.user) {
    return jsonResponse({ error: "Invalid session" }, 401);
  }
  const { data: callerProfile, error: profileError } = await admin
    .from("users")
    .select("role, email")
    .eq("uid", callerData.user.id)
    .maybeSingle();
  if (profileError || !callerProfile || callerProfile.role !== "admin") {
    return jsonResponse({ error: "Forbidden: admin role required" }, 403);
  }

  // 2. Validate input.
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON body" }, 400);
  }

  const email = clean(body.email).toLowerCase();
  const password = typeof body.password === "string" ? body.password : "";
  const firstName = clean(body.first_name);
  const middleName = clean(body.middle_name);
  const lastName = clean(body.last_name);
  const department = clean(body.department);
  const position = clean(body.position);
  const access = clean(body.access) as AccessLevel;

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return jsonResponse({ error: "A valid email is required" }, 400);
  }
  if (password.length < 8) {
    return jsonResponse({ error: "Password must be at least 8 characters" }, 400);
  }
  if (!firstName || !lastName) {
    return jsonResponse({ error: "First and last name are required" }, 400);
  }
  if (!position) {
    return jsonResponse({ error: "Role is required" }, 400);
  }
  if ([firstName, middleName, lastName, position].some((v) => v.length > MAX_TEXT)) {
    return jsonResponse({ error: "Names and role must be at most 100 characters" }, 400);
  }
  if (!ACCESS_LEVELS.includes(access)) {
    return jsonResponse({ error: "Invalid access level" }, 400);
  }
  if (access === "faculty" && !department) {
    return jsonResponse({ error: "Faculty-level accounts need a department" }, 400);
  }
  if (department) {
    const { data: dept } = await admin
      .from("departments").select("name").eq("name", department).maybeSingle();
    if (!dept) {
      return jsonResponse({ error: "Unknown department" }, 400);
    }
  }

  // 3. Create the auth user (does not affect the caller's session).
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
  });
  if (createError || !created?.user) {
    const message = createError?.message ?? "Failed to create account";
    const status = /already.*registered|already.*exists/i.test(message) ? 409 : 500;
    return jsonResponse({ error: message }, status);
  }
  const uid = created.user.id;
  const now = Date.now();

  // 4. Insert the profile row (service role bypasses RLS).
  const isFaculty = access === "faculty";
  const { error: insertError } = await admin.from("users").insert({
    uid,
    email,
    role: isFaculty ? "faculty" : "staff",
    first_name: firstName,
    middle_name: middleName || null,
    last_name: lastName,
    department: department || null,
    profession: isFaculty ? position : null,
    position,
    staff_can_post: access === "post_everyone",
    status: "approved",
    email_verified: true,
    created_at: now,
  });
  if (insertError) {
    // Never leave a half-created account behind.
    await admin.auth.admin.deleteUser(uid);
    return jsonResponse({ error: insertError.message }, 500);
  }

  // 5. Audit (best effort: the account exists either way).
  await admin.from("audit_logs").insert({
    user_id: callerData.user.id,
    user_email: callerProfile.email,
    action: "create",
    target_type: "user",
    target_id: uid,
    details: `Staff account created: ${firstName} ${lastName} (${position}, ${access})`,
    timestamp: now,
  });

  return jsonResponse({ success: true, uid }, 200);
});
