import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.95.0";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const SLUG_RE = /^[a-z0-9-]{1,80}$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;
const MAX_QUERY_BYTES = 4096;
const DEFAULT_SLOT_INTERVAL_MINUTES = 30;

type JsonMap = Record<string, unknown>;
type RuntimeEnv = {
  SUPABASE_URL?: string;
  SUPABASE_SECRET_KEYS?: string;
  SUPABASE_SERVICE_ROLE_KEY?: string;
  SUPABASE_PUBLISHABLE_KEYS?: string;
  SUPABASE_ANON_KEY?: string;
};

const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, OPTIONS",
  "access-control-allow-headers": "apikey, authorization, x-client-info, content-type",
  "access-control-max-age": "86400",
  "vary": "Origin",
};

function json(data: unknown, status = 200, cache = "no-store"): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      ...corsHeaders,
      "content-type": "application/json; charset=utf-8",
      "cache-control": cache,
      "x-content-type-options": "nosniff",
      "referrer-policy": "no-referrer",
    },
  });
}

function readDefaultKey(raw: string | undefined): string | null {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed.default === "string") return parsed.default;
  } catch {
    return null;
  }
  return null;
}

function resolveKeys(env: RuntimeEnv) {
  const publishable = readDefaultKey(env.SUPABASE_PUBLISHABLE_KEYS) ?? env.SUPABASE_ANON_KEY ?? null;
  const secret = readDefaultKey(env.SUPABASE_SECRET_KEYS) ?? env.SUPABASE_SERVICE_ROLE_KEY ?? null;
  return { publishable, secret };
}

function getClient(env: RuntimeEnv): SupabaseClient {
  const url = env.SUPABASE_URL;
  const { secret } = resolveKeys(env);
  if (!url || !secret) throw new Error("PUBLIC_BOOKING_SERVER_NOT_CONFIGURED");
  return createClient(url, secret, {
    auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
    global: { headers: { "x-application-name": "datetime-public-booking" } },
  });
}

function asMap(value: unknown): JsonMap {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as JsonMap
    : {};
}

function asText(value: unknown): string {
  return typeof value === "string" ? value : "";
}

function asNumber(value: unknown, fallback: number): number {
  const parsed = typeof value === "number" ? value : typeof value === "string" ? Number(value) : NaN;
  return Number.isFinite(parsed) ? parsed : fallback;
}

function validDate(value: string): boolean {
  if (!DATE_RE.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(parsed.valueOf()) && parsed.toISOString().slice(0, 10) === value;
}

function localDateTimeToUtc(date: string, time: string, timeZone: string): Date {
  const [year, month, day] = date.split("-").map(Number);
  const [hour, minute] = time.slice(0, 5).split(":").map(Number);
  const target = Date.UTC(year, month - 1, day, hour, minute);
  let guess = target;

  for (let attempt = 0; attempt < 4; attempt++) {
    const parts = new Intl.DateTimeFormat("en-GB", {
      timeZone,
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    }).formatToParts(new Date(guess));
    const values = Object.fromEntries(parts.map((part) => [part.type, part.value]));
    const represented = Date.UTC(
      Number(values.year),
      Number(values.month) - 1,
      Number(values.day),
      Number(values.hour),
      Number(values.minute),
    );
    const correction = target - represented;
    guess += correction;
    if (correction === 0) break;
  }
  return new Date(guess);
}

function localDateBounds(date: string, timeZone: string) {
  const start = localDateTimeToUtc(date, "00:00", timeZone);
  const next = new Date(Date.parse(`${date}T00:00:00.000Z`) + 86_400_000)
    .toISOString().slice(0, 10);
  return { start, end: localDateTimeToUtc(next, "00:00", timeZone) };
}

function weekdayOf(date: string): number {
  return new Date(`${date}T00:00:00.000Z`).getUTCDay();
}

function activePrice(service: JsonMap, localDate: string): number {
  const price = asNumber(service.price_toman, 0);
  const discount = asNumber(service.discount_price_toman, Number.NaN);
  const from = asText(service.discount_starts_on);
  const until = asText(service.discount_ends_on);
  const inRange = (from === "" || localDate >= from) && (until === "" || localDate <= until);
  return Number.isFinite(discount) && discount >= 0 && discount < price && inRange
    ? discount
    : price;
}

function effectivePrice(service: JsonMap, employeeService: JsonMap, localDate: string): number {
  const custom = employeeService.custom_price_toman;
  const customPrice = asNumber(custom, Number.NaN);
  return Number.isFinite(customPrice) && customPrice >= 0 ? customPrice : activePrice(service, localDate);
}

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

export function clientIp(request: Request): string {
  const direct = request.headers.get("cf-connecting-ip") ?? request.headers.get("x-real-ip");
  if (direct && direct.length <= 64) return direct.trim();
  // The trusted edge proxy appends the socket peer to X-Forwarded-For.
  // Use the last hop, never the caller-controlled first value.
  const forwarded = request.headers.get("x-forwarded-for")?.split(",").at(-1)?.trim();
  return forwarded && forwarded.length <= 64 ? forwarded : "unknown";
}

async function enforceRateLimit(
  admin: SupabaseClient,
  request: Request,
  businessId: string,
  action: string,
): Promise<boolean> {
  const key = await sha256(`${clientIp(request)}:${businessId}:${action}`);
  const { data, error } = await admin.rpc("consume_public_booking_rate_limit", {
    p_key_hash: key,
    p_limit: action === "slots" ? 180 : 60,
    p_window_seconds: 300,
  });
  if (error) throw new Error("PUBLIC_BOOKING_RATE_LIMIT_UNAVAILABLE");
  return data === true;
}

async function resolveBusiness(admin: SupabaseClient, businessId: string, slug: string) {
  const [{ data: business, error: businessError }, { data: settingsRow, error: settingsError }] =
    await Promise.all([
      admin.from("businesses").select("id,name,timezone").eq("id", businessId).maybeSingle(),
      admin.from("business_settings").select("settings").eq("business_id", businessId).maybeSingle(),
    ]);

  if (businessError || settingsError) throw new Error("PUBLIC_BOOKING_DATA_UNAVAILABLE");
  if (!business || !settingsRow) return null;

  const settings = asMap(settingsRow.settings);
  const profile = asMap(settings.profile);
  if (asText(profile.public_slug) !== slug) return null;

  let timeZone = asText(business.timezone) || "Asia/Tehran";
  try {
    new Intl.DateTimeFormat("en-US", { timeZone }).format(new Date());
  } catch {
    timeZone = "Asia/Tehran";
  }

  return { business, profile, location: asMap(settings.location), timeZone };
}

function publicBusinessPayload(resolved: NonNullable<Awaited<ReturnType<typeof resolveBusiness>>>) {
  const p = resolved.profile;
  const l = resolved.location;
  return {
    id: resolved.business.id,
    name: asText(resolved.business.name),
    slogan: asText(p.slogan),
    description: asText(p.description),
    phone: asText(p.phone),
    mobile: asText(p.mobile),
    email: asText(p.email),
    instagram: asText(p.instagram),
    telegram: asText(p.telegram),
    whatsapp: asText(p.whatsapp),
    website: asText(p.website),
    public_slug: asText(p.public_slug),
    currency: asText(p.currency) || "تومان",
    logo_text: asText(p.logo_text),
    province: asText(l.province),
    city: asText(l.city),
    address: asText(l.address),
    latitude: typeof l.latitude === "number" ? l.latitude : null,
    longitude: typeof l.longitude === "number" ? l.longitude : null,
  };
}

async function getCatalog(admin: SupabaseClient, businessId: string, resolved: NonNullable<Awaited<ReturnType<typeof resolveBusiness>>>) {
  const { data: services, error: servicesError } = await admin
    .from("services")
    .select("id,title,category,description,duration_minutes,price_toman,discount_price_toman,discount_starts_on,discount_ends_on,prep_minutes,buffer_minutes,image_url,sort_order,requires_confirmation,advance_days")
    .eq("business_id", businessId)
    .eq("is_active", true)
    .is("archived_at", null)
    .order("sort_order", { ascending: true });

  if (servicesError) throw new Error("PUBLIC_BOOKING_CATALOG_UNAVAILABLE");
  const serviceRows = services ?? [];
  if (serviceRows.length === 0) return { business: publicBusinessPayload(resolved), services: [], employees: [] };

  const serviceIds = serviceRows.map((service) => service.id);
  const { data: assignments, error: assignmentError } = await admin
    .from("employee_services")
    .select("employee_id,service_id,custom_duration_minutes,custom_price_toman,is_active")
    .eq("business_id", businessId)
    .in("service_id", serviceIds)
    .eq("is_active", true);

  if (assignmentError) throw new Error("PUBLIC_BOOKING_CATALOG_UNAVAILABLE");
  const assignmentRows = assignments ?? [];
  const employeeIds = [...new Set(assignmentRows.map((item) => item.employee_id))];

  const { data: employees, error: employeeError } = employeeIds.length
    ? await admin.from("employees")
      .select("id,full_name,title,specialties,is_active,schedule_enabled,employment_status")
      .eq("business_id", businessId)
      .in("id", employeeIds)
      .eq("is_active", true)
      .eq("schedule_enabled", true)
      .eq("employment_status", "active")
    : { data: [], error: null };

  if (employeeError) throw new Error("PUBLIC_BOOKING_CATALOG_UNAVAILABLE");

  const validEmployees = employees ?? [];
  const validEmployeeIds = new Set(validEmployees.map((employee) => employee.id));
  const validAssignments = assignmentRows.filter((item) => validEmployeeIds.has(item.employee_id));

  const publicServices = serviceRows.map((service) => {
    const serviceAssignments = validAssignments.filter((item) => item.service_id === service.id);
    return {
      id: service.id,
      title: service.title,
      category: service.category,
      description: service.description,
      duration_minutes: service.duration_minutes,
      prep_minutes: service.prep_minutes,
      buffer_minutes: service.buffer_minutes,
      image_url: service.image_url,
      requires_confirmation: service.requires_confirmation,
      price_toman: activePrice(service, new Intl.DateTimeFormat("en-CA", { timeZone: resolved.timeZone }).format(new Date())),
      employees: serviceAssignments.map((assignment) => {
        const employee = validEmployees.find((item) => item.id === assignment.employee_id);
        return employee ? {
          id: employee.id,
          full_name: employee.full_name,
          title: employee.title,
          specialties: employee.specialties,
          duration_minutes: assignment.custom_duration_minutes ?? service.duration_minutes + service.prep_minutes + service.buffer_minutes,
          price_toman: effectivePrice(service, assignment, new Intl.DateTimeFormat("en-CA", { timeZone: resolved.timeZone }).format(new Date())),
        } : null;
      }).filter(Boolean),
    };
  }).filter((service) => service.employees.length > 0);

  const publicEmployees = validEmployees.map((employee) => ({
    id: employee.id,
    full_name: employee.full_name,
    title: employee.title,
    specialties: employee.specialties,
    service_ids: validAssignments.filter((item) => item.employee_id === employee.id).map((item) => item.service_id),
  }));

  return { business: publicBusinessPayload(resolved), services: publicServices, employees: publicEmployees };
}

async function getSlots(
  admin: SupabaseClient,
  businessId: string,
  resolved: NonNullable<Awaited<ReturnType<typeof resolveBusiness>>>,
  serviceId: string,
  employeeId: string,
  date: string,
) {
  if (!UUID_RE.test(serviceId) || !UUID_RE.test(employeeId) || !validDate(date)) {
    return { error: "invalid_slot_query" as const };
  }

  const { data: service, error: serviceError } = await admin.from("services")
    .select("id,duration_minutes,prep_minutes,buffer_minutes,advance_days,max_per_day,is_active,archived_at")
    .eq("business_id", businessId).eq("id", serviceId).eq("is_active", true)
    .is("archived_at", null).maybeSingle();
  if (serviceError) throw new Error("PUBLIC_BOOKING_SLOTS_UNAVAILABLE");
  if (!service) return { error: "service_not_found" as const };

  const { data: assignment, error: assignmentError } = await admin.from("employee_services")
    .select("employee_id,service_id,custom_duration_minutes,custom_price_toman,is_active")
    .eq("business_id", businessId).eq("service_id", serviceId).eq("employee_id", employeeId)
    .eq("is_active", true).maybeSingle();
  if (assignmentError) throw new Error("PUBLIC_BOOKING_SLOTS_UNAVAILABLE");
  if (!assignment) return { error: "employee_service_not_found" as const };

  const { data: employee, error: employeeError } = await admin.from("employees")
    .select("id,is_active,schedule_enabled,employment_status,buffer_minutes")
    .eq("business_id", businessId).eq("id", employeeId).eq("is_active", true)
    .eq("schedule_enabled", true).eq("employment_status", "active").maybeSingle();
  if (employeeError) throw new Error("PUBLIC_BOOKING_SLOTS_UNAVAILABLE");
  if (!employee) return { error: "employee_not_available" as const };

  const today = new Intl.DateTimeFormat("en-CA", { timeZone: resolved.timeZone }).format(new Date());
  const advanceDays = Math.min(90, Math.max(0, asNumber(service.advance_days, 30)));
  const lastDate = new Date(Date.parse(`${today}T00:00:00.000Z`) + advanceDays * 86_400_000)
    .toISOString().slice(0, 10);
  if (date < today || date > lastDate) return { error: "date_out_of_booking_range" as const };

  const { start: dayStart, end: dayEnd } = localDateBounds(date, resolved.timeZone);
  const weekday = weekdayOf(date);
  const [holidayResult, exceptionResult, hoursResult, leaveResult, appointmentResult, dailyResult, settingsResult] =
    await Promise.all([
      admin.from("business_holidays").select("id").eq("business_id", businessId).eq("holiday_date", date).limit(1),
      admin.from("employee_schedule_exceptions").select("is_available,starts_at,ends_at").eq("business_id", businessId).eq("employee_id", employeeId).eq("work_date", date),
      admin.from("employee_working_hours").select("starts_at,ends_at,break_starts_at,break_ends_at,valid_from,valid_until").eq("business_id", businessId).eq("employee_id", employeeId).eq("weekday", weekday).eq("is_active", true),
      admin.from("employee_leaves").select("starts_at,ends_at").eq("business_id", businessId).eq("employee_id", employeeId).eq("status", "approved").lt("starts_at", dayEnd.toISOString()).gt("ends_at", dayStart.toISOString()),
      admin.from("appointments").select("id,starts_at,ends_at,status").eq("business_id", businessId).eq("employee_id", employeeId).in("status", ["pending", "confirmed"]).is("deleted_at", null).lt("starts_at", dayEnd.toISOString()).gt("ends_at", dayStart.toISOString()),
      admin.from("appointments").select("id").eq("business_id", businessId).in("status", ["pending", "confirmed"]).is("deleted_at", null).gte("starts_at", dayStart.toISOString()).lt("starts_at", dayEnd.toISOString()),
      admin.from("app_records").select("payload").eq("business_id", businessId).eq("entity_type", "settings").eq("record_id", "business_settings").maybeSingle(),
    ]);

  for (const result of [holidayResult, exceptionResult, hoursResult, leaveResult, appointmentResult, dailyResult, settingsResult]) {
    if (result.error) throw new Error("PUBLIC_BOOKING_SCHEDULE_UNAVAILABLE");
  }
  if ((holidayResult.data ?? []).length > 0) return { date, time_zone: resolved.timeZone, slots: [] };

  const weeklyHolidays = asMap(settingsResult.data?.payload).holidays;
  // The legacy settings payload stores weekdays as Saturday=0..Friday=6,
  // while PostgreSQL extract(dow) uses Sunday=0..Saturday=6.
  const legacyWeekday = (weekday + 1) % 7;
  if (Array.isArray(weeklyHolidays) && weeklyHolidays.some((item) => Number(item) === legacyWeekday)) {
    return { date, time_zone: resolved.timeZone, slots: [] };
  }

  const exceptions = exceptionResult.data ?? [];
  let shifts = (hoursResult.data ?? [])
    .filter((row) =>
      (!row.valid_from || asText(row.valid_from) <= date) &&
      (!row.valid_until || asText(row.valid_until) >= date)
    )
    .map((row) => ({
    starts_at: asText(row.starts_at).slice(0, 5),
    ends_at: asText(row.ends_at).slice(0, 5),
    break_starts_at: row.break_starts_at ? asText(row.break_starts_at).slice(0, 5) : null,
    break_ends_at: row.break_ends_at ? asText(row.break_ends_at).slice(0, 5) : null,
  }));
  if (exceptions.length > 0) {
    if (exceptions.some((item) => item.is_available === false)) {
      return { date, time_zone: resolved.timeZone, slots: [] };
    }
    const availableExceptions = exceptions.filter((item) => item.is_available === true);
    if (availableExceptions.length > 0) {
      shifts = availableExceptions.map((row) => ({
        starts_at: asText(row.starts_at).slice(0, 5),
        ends_at: asText(row.ends_at).slice(0, 5),
        break_starts_at: null,
        break_ends_at: null,
      }));
    }
  }

  const duration = asNumber(assignment.custom_duration_minutes,
    asNumber(service.duration_minutes, 0) + asNumber(service.prep_minutes, 0) + asNumber(service.buffer_minutes, 0));
  const employeeBuffer = Math.max(0, Math.min(240, asNumber(employee.buffer_minutes, 0)));
  const interval = DEFAULT_SLOT_INTERVAL_MINUTES;
  const now = Date.now();

  const existing = appointmentResult.data ?? [];
  const dailyAppointments = dailyResult.data ?? [];
  const dailyAppointmentIds = dailyAppointments.map((item) => item.id);
  let serviceCount = 0;
  if (dailyAppointmentIds.length > 0) {
    const { data: bookedServices, error: bookedServicesError } = await admin.from("appointment_services")
      .select("appointment_id").eq("business_id", businessId).eq("service_id", serviceId)
      .in("appointment_id", dailyAppointmentIds);
    if (bookedServicesError) throw new Error("PUBLIC_BOOKING_CAPACITY_UNAVAILABLE");
    serviceCount = (bookedServices ?? []).length;
  }
  const capacityFull = service.max_per_day !== null && service.max_per_day !== undefined
    && serviceCount >= Number(service.max_per_day);

  const leaves = leaveResult.data ?? [];
  const slots: Array<{ starts_at: string; local_time: string; is_available: boolean; reason?: string }> = [];

  for (const shift of shifts) {
    if (!shift.starts_at || !shift.ends_at) continue;
    const [startHour, startMinute] = shift.starts_at.split(":").map(Number);
    const [endHour, endMinute] = shift.ends_at.split(":").map(Number);
    const shiftStart = startHour * 60 + startMinute;
    const shiftEnd = endHour * 60 + endMinute;

    for (let minute = shiftStart; minute + duration <= shiftEnd; minute += interval) {
      const localTime = `${String(Math.floor(minute / 60)).padStart(2, "0")}:${String(minute % 60).padStart(2, "0")}`;
      const startsAt = localDateTimeToUtc(date, localTime, resolved.timeZone);
      const endsAt = new Date(startsAt.getTime() + duration * 60_000);
      const candidateStart = startsAt.getTime();
      const candidateEndWithBuffer = endsAt.getTime() + employeeBuffer * 60_000;
      let reason: string | undefined;

      if (candidateStart <= now) reason = "past";
      if (!reason && capacityFull) reason = "daily_capacity_reached";
      if (!reason && shift.break_starts_at && shift.break_ends_at) {
        const breakStart = localDateTimeToUtc(date, shift.break_starts_at, resolved.timeZone).getTime();
        const breakEnd = localDateTimeToUtc(date, shift.break_ends_at, resolved.timeZone).getTime();
        if (candidateStart < breakEnd && endsAt.getTime() > breakStart) reason = "break";
      }
      if (!reason && leaves.some((leave) =>
        Date.parse(leave.starts_at) < endsAt.getTime() && Date.parse(leave.ends_at) > candidateStart
      )) reason = "employee_leave";
      if (!reason && existing.some((appointment) =>
        Date.parse(appointment.starts_at) < candidateEndWithBuffer &&
        Date.parse(appointment.ends_at) + employeeBuffer * 60_000 > candidateStart
      )) reason = "booked";

      slots.push({
        starts_at: startsAt.toISOString(),
        local_time: localTime,
        is_available: !reason,
        ...(reason ? { reason } : {}),
      });
    }
  }

  return {
    date,
    time_zone: resolved.timeZone,
    duration_minutes: duration,
    slot_interval_minutes: interval,
    price_toman: effectivePrice(service, assignment, date),
    slots,
  };
}

export async function handlePublicBooking(request: Request, env: RuntimeEnv): Promise<Response> {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "GET") return json({ error: "method_not_allowed" }, 405);

  const url = new URL(request.url);
  if (url.search.length > MAX_QUERY_BYTES) return json({ error: "query_too_large" }, 413);

  const action = url.searchParams.get("action") ?? "catalog";
  const businessId = url.searchParams.get("business_id") ?? "";
  const slug = url.searchParams.get("public_slug") ?? "";
  if (!UUID_RE.test(businessId) || !SLUG_RE.test(slug) || !["catalog", "slots"].includes(action)) {
    return json({ error: "invalid_request" }, 400);
  }

  const { publishable } = resolveKeys(env);
  if (!publishable || request.headers.get("apikey") !== publishable) {
    return json({ error: "unauthorized" }, 401);
  }

  try {
    const admin = getClient(env);
    if (!await enforceRateLimit(admin, request, businessId, action)) {
      return json({ error: "rate_limit_exceeded" }, 429, "no-store");
    }

    const resolved = await resolveBusiness(admin, businessId, slug);
    if (!resolved) return json({ error: "public_booking_not_found" }, 404);

    if (action === "catalog") {
      const payload = await getCatalog(admin, businessId, resolved);
      return json(payload, 200, "public, max-age=3600, s-maxage=3600, stale-while-revalidate=60");
    }

    const serviceId = url.searchParams.get("service_id") ?? "";
    const employeeId = url.searchParams.get("employee_id") ?? "";
    const date = url.searchParams.get("date") ?? "";
    const payload = await getSlots(admin, businessId, resolved, serviceId, employeeId, date);
    if ("error" in payload) return json({ error: payload.error }, 400);
    return json(payload, 200, "public, max-age=10, s-maxage=10");
  } catch (error) {
    console.error("public-booking request failed", error instanceof Error ? error.message : "unknown");
    return json({ error: "public_booking_unavailable" }, 503);
  }
}

if (import.meta.main) {
  Deno.serve((request) => handlePublicBooking(request, Deno.env.toObject()));
}
