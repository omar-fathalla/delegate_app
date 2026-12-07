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
