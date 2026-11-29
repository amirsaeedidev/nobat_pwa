-- Keep the platform-admin registry inaccessible to client roles.
-- Access is intentionally mediated only by trusted server-side functions.
ALTER TABLE private.platform_admins ENABLE ROW LEVEL SECURITY;

-- No client-facing policies are created for this registry.
-- Existing table privileges are postgres-only; keep them that way.
REVOKE ALL ON TABLE private.platform_admins FROM PUBLIC, anon, authenticated;
