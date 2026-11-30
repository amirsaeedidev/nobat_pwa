const CONFIG_PATH = "/__datetime/config";

function jsonResponse(payload, status = 200) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store, max-age=0",
      "x-content-type-options": "nosniff",
      "referrer-policy": "no-referrer",
      "vary": "Host",
    },
  });
}

function isSafePublishableKey(value) {
  if (typeof value !== "string" || value.length < 12) return false;
  if (/sb_secret_|service_role/i.test(value)) return false;
  if (value.startsWith("sb_publishable_")) return true;

  // Legacy Supabase anon keys are JWTs. Only expose a key whose role is anon.
  const parts = value.split(".");
  if (parts.length !== 3) return false;
  try {
    const payload = JSON.parse(atob(parts[1].replace(/-/g, "+").replace(/_/g, "/")));
    return payload.role === "anon";
  } catch {
    return false;
  }
}

function sanitizeTenant(raw) {
  if (!raw || raw.status !== "active") return null;
  if (typeof raw.supabaseUrl !== "string" || typeof raw.publishableKey !== "string") return null;

  let parsed;
  try {
    parsed = new URL(raw.supabaseUrl);
  } catch {
    return null;
  }
  if (parsed.protocol !== "https:" || parsed.username || parsed.password) return null;
  if (!isSafePublishableKey(raw.publishableKey)) return null;

  const result = {
    supabaseUrl: parsed.origin,
    publishableKey: raw.publishableKey,
  };
  if (typeof raw.businessId === "string" && raw.businessId.length <= 64) {
    result.businessId = raw.businessId;
  }
  if (typeof raw.publicSlug === "string" && /^[a-z0-9-]{1,80}$/.test(raw.publicSlug)) {
    result.publicSlug = raw.publicSlug;
  }
  return result;
}

export async function handleRequest(request, env) {
  const url = new URL(request.url);
  const hostname = url.hostname.toLowerCase();

  if (!env.TENANTS || !env.ASSETS) {
    return jsonResponse({ error: "deployment_not_configured" }, 503);
  }

  const rawTenant = await env.TENANTS.get(`tenant:${hostname}`, "json");
  const tenant = sanitizeTenant(rawTenant);
  if (!tenant) {
    return jsonResponse({ error: "tenant_not_found_or_inactive" }, 404);
  }

  if (url.pathname === CONFIG_PATH) {
    if (request.method !== "GET") {
      return jsonResponse({ error: "method_not_allowed" }, 405);
    }
    return jsonResponse(tenant);
  }

  return env.ASSETS.fetch(request);
}

export default {
  fetch(request, env) {
    return handleRequest(request, env);
  },
};
