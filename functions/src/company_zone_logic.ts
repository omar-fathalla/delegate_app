/**
 * TAS-786: the civil time zone of a company, same rule as the app's
 * CompanyClock.zoneFor (lib/core/time/company_clock.dart, TAS-740):
 * 1. company_payroll_configs/{companyId}.timeZone when it is a supported zone;
 * 2. Asia/Dubai when that config's currency is AED (TAS-733);
 * 3. otherwise Africa/Cairo, so every Egyptian company is unchanged.
 * Pure logic, no Firebase imports.
 */
export const CAIRO_ZONE = "Africa/Cairo";
export const DUBAI_ZONE = "Asia/Dubai";
export const SUPPORTED_ZONES: ReadonlySet<string> = new Set([CAIRO_ZONE, DUBAI_ZONE]);

const HOUR_MS = 3600 * 1000;

/** The IANA zone of a company from its payroll config fields. */
export function zoneFor(config: {timeZone?: unknown; currency?: unknown} | null | undefined): string {
  const c = config || {};
  const explicit = typeof c.timeZone === "string" ? c.timeZone.trim() : "";
  if (SUPPORTED_ZONES.has(explicit)) return explicit;
  if (typeof c.currency === "string" && c.currency.trim().toUpperCase() === "AED") return DUBAI_ZONE;
  return CAIRO_ZONE;
}

function safeZone(zone: string): string {
  return SUPPORTED_ZONES.has(zone) ? zone : CAIRO_ZONE;
}

/** Wall clock of an instant in [zone]: calendar day "YYYY-MM-DD" and minutes from its midnight. */
export function zoneWall(ms: number, zone: string): {day: string; minutes: number} {
  const parts = new Intl.DateTimeFormat("en-CA", {timeZone: safeZone(zone), year: "numeric", month: "2-digit",
    day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23"}).formatToParts(new Date(ms));
  const get = (t: string) => parts.find((p) => p.type === t)?.value || "";
  return {day: `${get("year")}-${get("month")}-${get("day")}`,
    minutes: parseInt(get("hour"), 10) * 60 + parseInt(get("minute"), 10)};
}

/** Calendar day of [ms] in [zone], e.g. "2026-12-09". */
export function zoneDay(ms: number, zone: string): string {
  return zoneWall(ms, zone).day;
}

/** UTC offset (ms) of [zone] at instant [ms], to the minute. */
function offsetAt(ms: number, zone: string): number {
  const w = zoneWall(ms, zone);
  const [y, mo, d] = w.day.split("-").map((v) => parseInt(v, 10));
  const asUtc = Date.UTC(y, mo - 1, d) + w.minutes * 60000;
  return asUtc - Math.floor(ms / 60000) * 60000;
}

function parseDay(day: string): [number, number, number] | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
  if (!m) return null;
  const [y, mo, d] = [parseInt(m[1], 10), parseInt(m[2], 10), parseInt(m[3], 10)];
  const probe = new Date(Date.UTC(y, mo - 1, d));
  if (probe.getUTCFullYear() !== y || probe.getUTCMonth() !== mo - 1 || probe.getUTCDate() !== d) return null;
  return [y, mo, d];
}

/**
 * The instant of wall time [minutes] (0..1440) on [day] in [zone], or null
 * when the day is invalid. `gap` is true when that wall time does not exist
 * (the skipped hour of a spring-forward day); `ms` is then an instant near
 * the switch. On a fall-back day the repeated hour maps to its first
 * occurrence. 1440 is the start of the next day.
 */
export function zoneLocalMs(day: string, minutes: number, zone: string): {ms: number; gap: boolean} | null {
  const ymd = parseDay(day);
  if (!ymd) return null;
  const base = Date.UTC(ymd[0], ymd[1] - 1, ymd[2]) + minutes * 60000; // its UTC fields = the wanted wall time
  const u = new Date(base);
  const want = {day: `${u.getUTCFullYear()}-${String(u.getUTCMonth() + 1).padStart(2, "0")}-` +
    `${String(u.getUTCDate()).padStart(2, "0")}`, minutes: u.getUTCHours() * 60 + u.getUTCMinutes()};
  const offsets = [...new Set([offsetAt(base - 24 * HOUR_MS, zone), offsetAt(base, zone),
    offsetAt(base + 24 * HOUR_MS, zone)])];
  const hits = offsets.map((o) => base - o).filter((t) => {
    const w = zoneWall(t, zone);
    return w.day === want.day && w.minutes === want.minutes;
  });
  if (hits.length === 0) return {ms: base - Math.min(...offsets), gap: true};
  return {ms: Math.min(...hits), gap: false};
}

/** Start (ms) of calendar day "YYYY-MM-DD" in [zone], or null when invalid. */
export function zoneMidnightMs(day: string, zone: string): number | null {
  const r = zoneLocalMs(day, 0, zone);
  return r ? r.ms : null;
}
