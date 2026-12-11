// Deletes the signed-in account. The user id comes from the verified token.
// Messages are removed first because a reply can point at another message.
// Forum cover photos live in Storage, which does not follow the database cascade.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@^1";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, context) => {
    if (request.method !== "POST") {
      return new Response("Method not allowed", { status: 405 });
    }

    const userID = context.userClaims?.id;
    if (!userID) {
      return new Response("Unauthorized", { status: 401 });
    }

    const admin = context.supabaseAdmin;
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

    const { data: covers, error: coverListError } = await admin.storage
      .from("forum-covers")
      .list(userID);
    if (coverListError) {
      console.error(coverListError.message);
      return Response.json({ error: "Account deletion failed." }, { status: 500 });
    }
    if (covers && covers.length > 0) {
      const paths = covers.map((file) => `${userID}/${file.name}`);
      const { error: removeError } = await admin.storage.from("forum-covers").remove(paths);
      if (removeError) {
        console.error(removeError.message);
        return Response.json({ error: "Account deletion failed." }, { status: 500 });
      }
    }

    const { error: deleteError } = await admin.auth.admin.deleteUser(userID);
    if (deleteError) {
      console.error(deleteError.message);
      return Response.json({ error: "Account deletion failed." }, { status: 500 });
    }

    return Response.json({ deleted: true });
  }),
};
