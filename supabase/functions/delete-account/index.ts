import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  const authorization = request.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return new Response("Unauthorized", { status: 401 });
  }

  const supabaseURL = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseURL || !anonKey || !serviceRoleKey) {
    return Response.json({ error: "Supabase credentials are missing." }, { status: 500 });
  }

  const caller = createClient(supabaseURL, anonKey, {
    global: { headers: { Authorization: authorization } },
  });
  const { data: userData, error: userError } = await caller.auth.getUser();
  const userID = userData.user?.id;
  if (userError || !userID) {
    return new Response("Unauthorized", { status: 401 });
  }

  const admin = createClient(supabaseURL, serviceRoleKey);
  const { data: profile, error: profileError } = await admin
    .from("profiles")
    .select("username")
    .eq("id", userID)
    .maybeSingle();
  if (profileError) {
    console.error(profileError.message);
    return Response.json({ error: "Account deletion failed." }, { status: 500 });
  }

  const { error: renameError } = await admin
    .from("messages")
    .update({ author_name: "Deleted member" })
    .eq("author_id", userID);
  if (renameError) {
    console.error(renameError.message);
    return Response.json({ error: "Account deletion failed." }, { status: 500 });
  }

  const { error: deleteError } = await admin.auth.admin.deleteUser(userID);
  if (deleteError) {
    console.error(deleteError.message);
    const username = profile?.username ?? "";
    const { error: restoreError } = await admin
      .from("messages")
      .update({ author_name: username })
      .eq("author_id", userID);
    if (restoreError) console.error(restoreError.message);
    return Response.json({ error: "Account deletion failed." }, { status: 500 });
  }

  return Response.json({ deleted: true });
});
