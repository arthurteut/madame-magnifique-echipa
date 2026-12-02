// Ghidul echipei Madame Magnifique · funcția Edge `calendar-evenimente`
//
// Fluxul iCalendar al evenimentelor B2B, pentru Google Calendar („Din adresă URL”):
//   GET /functions/v1/calendar-evenimente?t=CHEIA
// Cheia e adresa secretă din pagina Evenimente (tabela evenimente_flux). Fără cheia bună: 404.
// Funcția nu are nevoie de niciun secret: cheamă evenimente_ics() cu cheia publică a proiectului,
// iar baza de date verifică cheia fluxului. La publicare: dezactivează „Verify JWT”
// (Google nu trimite niciun antet de autentificare).
import { createClient } from "npm:@supabase/supabase-js@2";

// RFC 5545: un rând are cel mult 75 de octeți; continuarea începe cu un spațiu.
function impaturit(text: string): string {
  const enc = new TextEncoder();
  return text.split("\r\n").map((rand) => {
    if (enc.encode(rand).length <= 75) return rand;
    const parti: string[] = [];
    let bucata = "", octeti = 0;
    for (const ch of rand) {
      const n = enc.encode(ch).length, limita = parti.length ? 74 : 75;
      if (octeti + n > limita) { parti.push(bucata); bucata = ""; octeti = 0; }
      bucata += ch; octeti += n;
    }
    parti.push(bucata);
    return parti.join("\r\n ");
  }).join("\r\n");
}

Deno.serve(async (req) => {
  if (req.method !== "GET" && req.method !== "HEAD") return new Response("doar GET", { status: 405 });
  const cheie = new URL(req.url).searchParams.get("t") ?? "";
  if (cheie.length < 32) return new Response("negăsit", { status: 404 });
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { auth: { persistSession: false } });
  const { data, error } = await sb.rpc("evenimente_ics", { p_cheie: cheie });
  if (error) return new Response("eroare", { status: 500 });
  if (!data) return new Response("negăsit", { status: 404 });
  return new Response(impaturit(data as string), {
    headers: { "Content-Type": "text/calendar; charset=utf-8", "Cache-Control": "no-cache, max-age=0", "Content-Disposition": 'inline; filename="evenimente-madame.ics"' },
  });
});
