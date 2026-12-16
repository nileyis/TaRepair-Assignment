import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const options = { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } };
const json = (status: number, message: string) => new Response(JSON.stringify({ message }), {
  status,
  headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
});

type StoredObject = { bucket_id: string; name: string; destination: string | null };
type Job = { token: string; objects: StoredObject[] };

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, "Method not allowed.");
  const bearer = req.headers.get("Authorization")?.match(/^Bearer (.+)$/i)?.[1];
  if (!bearer) return json(401, "Please sign in again.");
  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return json(503, "Account deletion is temporarily unavailable.");
  const verifier = createClient(url, anon, options);
  const admin = createClient(url, service, options);
  let userId: string | undefined;
  let jobToken: string | undefined;
  try {
    const { data: auth, error: authError } = await verifier.auth.getUser(bearer);
    if (authError || !auth.user?.email) return json(401, "Please sign in again.");
    userId = auth.user.id;
    const body = await req.json().catch(() => null);
    if (!body || body.confirmation !== "DELETE" || typeof body.password !== "string" ||
        !body.password || body.password.length > 1024) {
      return json(400, "Enter your current password and DELETE to confirm.");
    }
    const { data: profile, error: profileError } = await admin.from("profiles")
      .select("role,is_active").eq("id", userId).maybeSingle();
    if (profileError) return json(503, "Unable to check your account.");
    if (profile?.role !== "student" || !profile.is_active) {
      return json(403, "Only active student accounts can be deleted here.");
    }
    const { data: reauth, error: passwordError } = await verifier.auth.signInWithPassword({
      email: auth.user.email, password: body.password,
    });
    if (passwordError || reauth.user?.id !== userId) {
      if (passwordError?.status === 429) return json(429, "Too many attempts. Please try again later.");
      return json(403, "Password verification failed.");
    }
    if (reauth.user?.factors?.some((factor) => factor.status === "verified")) {
      await verifier.auth.signOut({ scope: "local" });
      return json(403, "Account deletion requires additional verification for MFA-enabled accounts.");
    }
    const { data: begin, error: beginError } = await admin.rpc("begin_student_account_deletion", { p_user: userId });
    if (beginError || !begin) return json(409, "Unable to start account deletion. Please try again later.");
    const job = begin as Job;
    jobToken = job.token;
    for (const object of job.objects) {
      if (!object.destination) continue;
      const { error } = await admin.storage.from(object.bucket_id).copy(object.name, object.destination);
      if (error) {
        const { data, error: existsError } = await admin.storage.from(object.bucket_id).exists(object.destination);
        if (existsError || !data) return json(503, "Unable to preserve report evidence. Your account has not been deleted.");
      }
    }
    const { data: relink, error: relinkError } = await admin.rpc("relink_student_account_media", { p_user: userId, p_token: jobToken });
    if (relinkError || !Array.isArray(relink)) return json(503, "Unable to preserve report evidence. Your account has not been deleted.");
    const objects = relink as StoredObject[];
    const buckets = new Map<string, string[]>();
    for (const object of objects) {
      const names = buckets.get(object.bucket_id) ?? [];
      names.push(object.name);
      buckets.set(object.bucket_id, names);
    }
    for (const [bucket, names] of buckets) {
      for (let i = 0; i < names.length; i += 100) {
        const { error } = await admin.storage.from(bucket).remove(names.slice(i, i + 100));
        if (error) return json(503, "File cleanup could not finish. Please try again.");
      }
    }
    const { error: finishError } = await admin.rpc("finish_student_account_deletion", { p_user: userId, p_token: jobToken });
    if (finishError) return json(503, "Account deletion could not finish. Please try again.");
    jobToken = undefined;
    return json(200, "Your account has been deleted.");
  } catch {
    return json(503, "Account deletion could not finish. Please try again.");
  } finally {
    if (userId && jobToken) {
      try {
        await admin.rpc("release_student_account_deletion", { p_user: userId, p_token: jobToken });
      } catch {}
    }
  }
});
