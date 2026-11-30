import { assertEquals, assertMatch } from "jsr:@std/assert@1.0.14";
import { clientIp, handlePublicBooking } from "./index.ts";

Deno.test("OPTIONS is answered without a database connection", async () => {
  const response = await handlePublicBooking(new Request("https://example.test", { method: "OPTIONS" }), {});
  assertEquals(response.status, 200);
  assertEquals(response.headers.get("access-control-allow-origin"), "*");
});

Deno.test("rejects methods other than GET", async () => {
  const response = await handlePublicBooking(new Request("https://example.test", { method: "POST" }), {});
  assertEquals(response.status, 405);
});

Deno.test("rejects malformed tenant and action before accessing secrets", async () => {
  const response = await handlePublicBooking(
    new Request("https://example.test?action=other&business_id=nope&public_slug=bad", {
      headers: { apikey: "not-a-key" },
    }),
    {},
  );
  assertEquals(response.status, 400);
});

Deno.test("requires the project's publishable API key, not an Authorization bearer value", async () => {
  const response = await handlePublicBooking(
    new Request("https://example.test?action=catalog&business_id=00000000-0000-4000-8000-000000000001&public_slug=sample", {
      headers: { authorization: "Bearer sb_publishable_example" },
    }),
    { SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: "sb_publishable_expected" }) },
  );
  assertEquals(response.status, 401);
});

Deno.test("error responses never include credentials", async () => {
  const response = await handlePublicBooking(
    new Request("https://example.test?action=catalog&business_id=00000000-0000-4000-8000-000000000001&public_slug=sample", {
      headers: { apikey: "sb_publishable_expected" },
    }),
    { SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: "sb_publishable_expected" }) },
  );
  const body = await response.text();
  assertMatch(body, /public_booking_unavailable|public_booking_not_found|rate_limit_exceeded/);
  if (body.includes("public_booking_unavailable")) assertEquals(body.includes("sb_publishable_expected"), false);
});

Deno.test("rate limit uses the last trusted forwarded hop, not the caller-supplied first hop", () => {
  const request = new Request("https://example.test", {
    headers: { "x-forwarded-for": "203.0.113.99, 198.51.100.25" },
  });
  assertEquals(clientIp(request), "198.51.100.25");
});

Deno.test("Cloudflare connecting IP takes precedence over forwarded headers", () => {
  const request = new Request("https://example.test", {
    headers: {
      "cf-connecting-ip": "192.0.2.44",
      "x-forwarded-for": "203.0.113.99",
    },
  });
  assertEquals(clientIp(request), "192.0.2.44");
});
