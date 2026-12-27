// Cloudflare Email Worker -> Plume Temp Mail Inbound Webhook
// Bind secrets: PLUME_WEBHOOK_URL (e.g. https://mail.example.com/api/tempmail/inbound)
//               PLUME_WEBHOOK_SECRET

export default {
  async email(message, env, ctx) {
    const raw = await new Response(message.raw).text();
    const res = await fetch(env.PLUME_WEBHOOK_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Plume-Webhook-Secret": env.PLUME_WEBHOOK_SECRET || "",
      },
      body: JSON.stringify({
        to: message.to,
        from: message.from,
        subject: message.headers.get("subject") || "(No Subject)",
        raw_rfc822: raw,
      }),
    });
    if (!res.ok) {
      message.setReject(`Plume temp mail ingest failed: ${res.status}`);
    }
  },
};
