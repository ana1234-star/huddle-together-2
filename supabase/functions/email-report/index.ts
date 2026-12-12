// Emails one saved report to the Huddle review inbox.
// The signed-in student must be the person who filed that report.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "jsr:@supabase/server@^1";

const reviewInbox = "huddle.together.app@gmail.com";

export default {
  fetch: withSupabase({ auth: "user" }, async (request, context) => {
    if (request.method !== "POST") {
      return new Response("Method not allowed", { status: 405 });
    }

    const userID = context.userClaims?.id;
    if (!userID) {
      return new Response("Unauthorized", { status: 401 });
    }

    const body = await request.json().catch(() => null) as { report_id?: string } | null;
    const reportID = body?.report_id;
    if (!reportID) {
      return Response.json({ error: "Missing report." }, { status: 400 });
    }

    const { data, error } = await context.supabaseAdmin
      .from("reports")
      .select("id,subject,reason,created_at,reporter_id")
      .eq("id", reportID)
      .maybeSingle();
    if (error || !data) {
      return Response.json({ error: "Report not found." }, { status: 404 });
    }
    if (data.reporter_id !== userID) {
      return new Response("Forbidden", { status: 403 });
    }

    const subject = `Huddle report: ${data.subject}`;
    const message = [
      `Report id: ${data.id}`,
      `What was reported: ${data.subject}`,
      `Reason: ${data.reason}`,
      `Reporter id: ${data.reporter_id}`,
      `When: ${data.created_at}`,
    ].join("\n");

    const sent = await fetch(`https://formsubmit.co/ajax/${reviewInbox}`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
      },
      body: JSON.stringify({
        _subject: subject,
        _captcha: false,
        _template: "box",
        message,
      }),
    });
    if (!sent.ok) {
      console.error(await sent.text());
      return Response.json({ error: "Email failed." }, { status: 502 });
    }

    return Response.json({ emailed: true });
  }),
};
