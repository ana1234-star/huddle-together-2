import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { importPKCS8, SignJWT } from "https://esm.sh/jose@5.9.6";

type MessageRecord = {
  id: string;
  huddle_id: string;
  author_id: string;
  author_name: string;
  text: string;
};

type WebhookBody = {
  record?: MessageRecord;
};

type ProfileRow = {
  id: string;
  message_updates: boolean;
  messages_from: string;
  quiet_hours: boolean;
  quiet_start: number;
  quiet_end: number;
};

type TokenRow = {
  token: string;
  timezone_offset_minutes: number;
  user_id: string;
};

const apnsHost = Deno.env.get("APNS_HOST") ?? "https://api.sandbox.push.apple.com";

Deno.serve(async (request) => {
  const secret = Deno.env.get("WEBHOOK_SECRET");
  if (!secret || request.headers.get("x-huddle-webhook-secret") !== secret) {
    return new Response("Unauthorized", { status: 401 });
  }

  const body = (await request.json()) as WebhookBody;
  const record = body.record;
  if (!record?.huddle_id || !record.author_id) {
    return Response.json({ delivered: 0, reason: "Missing message record." }, { status: 400 });
  }

  const supabaseURL = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseURL || !serviceRoleKey) {
    return Response.json({ delivered: 0, reason: "Supabase service credentials are missing." }, { status: 500 });
  }

  const keyID = Deno.env.get("APNS_KEY_ID");
  const teamID = Deno.env.get("APNS_TEAM_ID");
  const privateKey = Deno.env.get("APNS_PRIVATE_KEY");
  const bundleID = Deno.env.get("APNS_BUNDLE_ID");
  if (!keyID || !teamID || !privateKey || !bundleID) {
    return Response.json({
      delivered: 0,
      reason: "Add APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY, and APNS_BUNDLE_ID to the function secrets.",
    });
  }

  const supabase = createClient(supabaseURL, serviceRoleKey);
  const { data: members, error: memberError } = await supabase
    .from("memberships")
    .select("user_id")
    .eq("huddle_id", record.huddle_id)
    .eq("status", "joined")
    .neq("user_id", record.author_id);
  if (memberError) {
    return Response.json({ delivered: 0, reason: memberError.message }, { status: 500 });
  }

  const recipientIDs = (members ?? []).map((member) => member.user_id as string);
  if (recipientIDs.length === 0) {
    return Response.json({ delivered: 0 });
  }

  const { data: profiles, error: profileError } = await supabase
    .from("profiles")
    .select("id, message_updates, messages_from, quiet_hours, quiet_start, quiet_end")
    .in("id", recipientIDs);
  if (profileError) {
    return Response.json({ delivered: 0, reason: profileError.message }, { status: 500 });
  }

  const eligible = new Set(
    ((profiles ?? []) as ProfileRow[])
      .filter((profile) => profile.message_updates && profile.messages_from !== "Nobody")
      .map((profile) => profile.id),
  );
  const quietByUser = new Map(((profiles ?? []) as ProfileRow[]).map((profile) => [profile.id, profile]));

  const { data: tokens, error: tokenError } = await supabase
    .from("device_tokens")
    .select("token, timezone_offset_minutes, user_id")
    .in("user_id", recipientIDs);
  if (tokenError) {
    return Response.json({ delivered: 0, reason: tokenError.message }, { status: 500 });
  }

  const jwt = await appleJWT(privateKey.replace(/\\n/g, "\n"), keyID, teamID);
  const preview = record.text.length > 120 ? `${record.text.slice(0, 117)}...` : record.text;
  let delivered = 0;

  for (const token of (tokens ?? []) as TokenRow[]) {
    const profile = quietByUser.get(token.user_id);
    if (!eligible.has(token.user_id) || !profile) continue;
    if (isQuiet(profile, token.timezone_offset_minutes)) continue;
    const response = await fetch(`${apnsHost}/3/device/${token.token}`, {
      method: "POST",
      headers: {
        authorization: `bearer ${jwt}`,
        "apns-topic": bundleID,
        "apns-push-type": "alert",
        "content-type": "application/json",
      },
      body: JSON.stringify({
        aps: {
          alert: { title: record.huddle_id, body: `${record.author_name}: ${preview}` },
          sound: "default",
        },
        huddle_id: record.huddle_id,
      }),
    });
    if (response.ok) delivered += 1;
  }

  return Response.json({ delivered });
});

function isQuiet(profile: ProfileRow, offsetMinutes: number): boolean {
  if (!profile.quiet_hours) return false;
  const shifted = new Date(Date.now() + offsetMinutes * 60 * 1000);
  const hour = shifted.getUTCHours();
  const start = profile.quiet_start;
  const end = profile.quiet_end;
  if (start === end) return false;
  if (start < end) return hour >= start && hour < end;
  return hour >= start || hour < end;
}

async function appleJWT(pem: string, keyID: string, teamID: string): Promise<string> {
  const key = await importPKCS8(pem, "ES256");
  return await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyID })
    .setIssuer(teamID)
    .setIssuedAt()
    .sign(key);
}
