/**
 * TAS-573 phase 1 (monitor): one structured line per call of the four public
 * callables, so the enforce decision can be read from the logs. Never a
 * phone, IP, uid or token: only the callable name, the App Check result and
 * whether the caller was signed in. A present but invalid token reaches v1
 * callables as `context.app === undefined`, so it counts as "missing".
 */
export type AppCheckStatus = "verified" | "missing";

export interface AppCheckLogLine {
  fn: string;
  appCheck: AppCheckStatus;
  authed: boolean;
}

export function appCheckLogLine(fn: string, context: {app?: unknown; auth?: unknown} | undefined): AppCheckLogLine {
  return {
    fn,
    appCheck: context && context.app ? "verified" : "missing",
    authed: Boolean(context && context.auth),
  };
}

export function logAppCheck(fn: string, context: {app?: unknown; auth?: unknown} | undefined): void {
  console.log("appCheck", appCheckLogLine(fn, context));
}

/**
 * TAS-1034 (phase 2, ready but off): per-callable App Check enforce switch.
 *
 * `enforceAppCheck` in v1 `runWith` is a plain boolean (no params
 * Expression), so the value is read from `process.env` when the module loads.
 * The Firebase CLI loads `.env` + `.env.<project>` at deploy discovery, so
 * turning it on (or off) is a line in `functions/.env.<project>` and a deploy
 * of that callable by name. The key must never live in the shared
 * `functions/.env`, which is loaded for every project (a guard test checks).
 *
 * On only for the exact value "enforce". Anything else, or no key, is off.
 */
export const APP_CHECK_ENFORCE_ON = "enforce";

export function appCheckEnforceKey(fn: string): string {
  const snake = fn
    .replace(/([A-Z]+)([A-Z][a-z])/g, "$1_$2")
    .replace(/([a-z0-9])([A-Z])/g, "$1_$2");
  return `APP_CHECK_ENFORCE_${snake.toUpperCase()}`;
}

export function appCheckEnforced(fn: string, env: Record<string, string | undefined> = process.env): boolean {
  return env[appCheckEnforceKey(fn)] === APP_CHECK_ENFORCE_ON;
}
