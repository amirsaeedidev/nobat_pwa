import test from "node:test";
import assert from "node:assert/strict";
import { handleRequest } from "./worker.mjs";

const validTenant = {
  status: "active",
  supabaseUrl: "https://project-ref.supabase.co",
  publishableKey: "sb_publishable_test_public_key_123456",
  businessId: "00000000-0000-4000-8000-000000000001",
  publicSlug: "salon-a",
};

function environment(tenant = validTenant) {
  return {
    TENANTS: {
      async get(key, type) {
        assert.equal(key, "tenant:salon-a.datetime.example");
        assert.equal(type, "json");
        return tenant;
      },
    },
    ASSETS: {
      async fetch(request) {
        return new Response("static asset: " + new URL(request.url).pathname);
      },
    },
  };
}

test("returns only the public configuration for the requested tenant", async () => {
  const response = await handleRequest(
    new Request("https://salon-a.datetime.example/__datetime/config"),
    environment(),
  );
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"), "no-store, max-age=0");
  assert.equal(response.headers.get("vary"), "Host");
  assert.deepEqual(await response.json(), {
    supabaseUrl: "https://project-ref.supabase.co",
    publishableKey: "sb_publishable_test_public_key_123456",
    businessId: "00000000-0000-4000-8000-000000000001",
    publicSlug: "salon-a",
  });
});

test("does not expose a secret Supabase key", async () => {
  const response = await handleRequest(
    new Request("https://salon-a.datetime.example/__datetime/config"),
    environment({ ...validTenant, publishableKey: "sb_secret_do_not_expose_this_key" }),
  );
  assert.equal(response.status, 404);
});

test("rejects inactive tenants", async () => {
  const response = await handleRequest(
    new Request("https://salon-a.datetime.example/__datetime/config"),
    environment({ ...validTenant, status: "suspended" }),
  );
  assert.equal(response.status, 404);
});

test("rejects non-HTTPS Supabase endpoints", async () => {
  const response = await handleRequest(
    new Request("https://salon-a.datetime.example/__datetime/config"),
    environment({ ...validTenant, supabaseUrl: "http://project-ref.supabase.co" }),
  );
  assert.equal(response.status, 404);
});

test("allows GET only for runtime configuration", async () => {
  const response = await handleRequest(
    new Request("https://salon-a.datetime.example/__datetime/config", { method: "POST" }),
    environment(),
  );
  assert.equal(response.status, 405);
});

test("serves static assets after resolving an active tenant", async () => {
  const response = await handleRequest(
    new Request("https://salon-a.datetime.example/book"),
    environment(),
  );
  assert.equal(response.status, 200);
  assert.equal(await response.text(), "static asset: /book");
});

test("does not serve app assets for unknown tenant hosts", async () => {
  const env = environment(null);
  const response = await handleRequest(
    new Request("https://unknown.datetime.example/"),
    { ...env, TENANTS: { async get() { return null; } } },
  );
  assert.equal(response.status, 404);
});
