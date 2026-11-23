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
  const { data: ownMessages, error: listError } = await admin
    .from("messages")
    .select("id")
    .eq("author_id", userID);
  if (listError) {
    console.error(listError.message);
    return Response.json({ error: "Account deletion failed." }, { status: 500 });
  }

  const messageIDs = (ownMessages ?? []).map((row) => row.id as string);
  if (messageIDs.length > 0) {
    const { error: unlinkError } = await admin
      .from("messages")
      .update({ reply_to: null })
      .in("reply_to", messageIDs);
    if (unlinkError) {
      console.error(unlinkError.message);
      return Response.json({ error: "Account deletion failed." }, { status: 500 });
    }

    const { error: deleteMessagesError } = await admin
      .from("messages")
      .delete()
      .eq("author_id", userID);
    if (deleteMessagesError) {
      console.error(deleteMessagesError.message);
      return Response.json({ error: "Account deletion failed." }, { status: 500 });
    }
  }

  const { error: deleteError } = await admin.auth.admin.deleteUser(userID);
  if (deleteError) {
    console.error(deleteError.message);
    return Response.json({ error: "Account deletion failed." }, { status: 500 });
  }

  return Response.json({ deleted: true });
});
