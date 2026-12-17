import { createClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@6";

const admin = createClient(Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } });
const project = "tesou-eaf12";
let access = "";
let until = 0;

async function bearer(secret: string) {
  if (access && Date.now() < until) return access;
  const account = JSON.parse(secret);
  if (account.project_id !== project) throw Error("Wrong Firebase project");
  const key = await importPKCS8(account.private_key, "RS256");
  const endpoint = "https://oauth2.googleapis.com/token";
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  }).setProtectedHeader({ alg: "RS256" }).setIssuer(account.client_email)
    .setAudience(endpoint).setIssuedAt().setExpirationTime("10m").sign(key);
  const r = await fetch(endpoint, { method: "POST", body: new URLSearchParams({
    grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion,
  }) });
  if (!r.ok) throw Error("Google authentication failed");
  const data = await r.json();
  until = Date.now() + (data.expires_in - 120) * 1000;
  access = data.access_token;
  return access;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response(null, {status:405});
  const jwt = req.headers.get("authorization")?.match(/^Bearer (\S+)$/i)?.[1];
  if (!jwt) return new Response(null, {status:401});
  const {data:{user}, error} = await admin.auth.getUser(jwt);
  if (error || !user) return new Response(null, {status:401});
  const body = await req.json().catch(() => null);
  if (typeof body?.id !== "string" ||
      !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(body.id)) {
    return new Response(null, {status:400});
  }
  const secret = Deno.env.get("TESOU_FCM_SERVICE_ACCOUNT");
  if (!secret) return new Response(null, {status:503});
  const {data:token,error:failure} = await admin.rpc("claim_here_push",
    {p_id:body.id,p_sender:user.id});
  if (failure) return new Response(null, {status:503});
  if (token) {
    try {
      const result = await fetch("https://fcm.googleapis.com/v1/projects/"+project+"/messages:send", {
        method: "POST",
        headers: {Authorization:"Bearer "+await bearer(secret),"Content-Type":"application/json"},
        body: JSON.stringify({message:{
          token, notification:{title:"TesOu",body:"Un proche t’a envoyé un signe."},
          android:{priority:"high",ttl:"300s",notification:{visibility:"PRIVATE"}},
        }}),
      });
      if (!result.ok) {
        const err = await result.json();
        if (err.error?.details?.some((d:{errorCode:string})=>d.errorCode==="UNREGISTERED")) {
          await admin.from("push_devices").delete().eq("token",token);
        }
        console.warn("FCM refused notification",result.status);
      }
    } catch {
      console.warn("Push unavailable");
    }
  }
  return new Response(null,{status:202});
});
