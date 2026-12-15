// TAS-1033: tashil-dev password emails open the tashil-dev copy of the page;
// production keeps the default (tashil-account.web.app).
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {test} = require("node:test");

const root = path.join(__dirname, "..");

function env(file) {
  const out = {};
  for (const line of fs.readFileSync(path.join(root, file), "utf8").split("\n")) {
    const m = line.match(/^([A-Z_]+)=(.*)$/);
    if (m) out[m[1]] = m[2].trim();
  }
  return out;
}

test("tashil-dev points staff password links at the dev page", () => {
  assert.equal(env(".env.tashil-dev").PASSWORD_ACTION_PAGE_URL, "https://tashil-account-dev.web.app/auth/action/");
});

test("production and the shared .env keep the default page", () => {
  assert.equal(env(".env.practice-firebase-72df1").PASSWORD_ACTION_PAGE_URL, undefined);
  assert.equal(env(".env").PASSWORD_ACTION_PAGE_URL, undefined);
  const tpl = fs.readFileSync(path.join(root, "src/password_email_template.ts"), "utf8");
  assert.match(tpl, /DEFAULT_ACTION_PAGE_URL = "https:\/\/tashil-account\.web\.app\/auth\/action\/"/);
});

test("both staff password emails read the env URL first", () => {
  const src = fs.readFileSync(path.join(root, "src/staff_password_email.ts"), "utf8");
  assert.match(src, /process\.env\.PASSWORD_ACTION_PAGE_URL \|\| DEFAULT_ACTION_PAGE_URL/);
});
