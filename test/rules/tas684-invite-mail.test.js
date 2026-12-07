/**
 * TAS-684 (user decision 2026-12-02): the chain / company admin's HR web invite
 * writes one invite email to `mail` (invite.service.ts sendInvitationEmail).
 * Only that exact shape is allowed; any other client mail stays denied.
 * Fake data only.
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {addDoc, collection, doc, setDoc} = require("firebase/firestore");

const STAFF = {firebase: {sign_in_provider: "password"}};
const users = {
  oa: {role: "organization-admin", organizationUID: "o1"},
  ca: {role: "company-admin", organizationUID: "o1", companyUID: "c1"},
  hr: {role: "hr", organizationUID: "o1", companyUID: "c1"},
  sa: {role: "super-admin"},
};
const link = "https://tashil.sw-point.com/finish-signup?inviteId=AbCdEfGhIjKlMnOpQrSt";
const invite = (extra = {}) => ({
  to: ["fake-tas684@example.com"],
  message: {subject: "You Are Invited to Tashil SW-Point!", html: `<html>\n<a href="${link}">Accept</a>\n</html>`},
  ...extra,
});

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();
const send = (uid, data) => addDoc(collection(as(uid), "mail"), data);

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas684",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    for (const [uid, u] of Object.entries(users)) await setDoc(doc(ctx.firestore(), `users/${uid}`), {...u, fake: true});
  });
});
after(async () => env && env.cleanup());

describe("invite email (TAS-684)", () => {
  test("chain admin and company admin send the web's invite email", async () => {
    await assertSucceeds(send("oa", invite()));
    await assertSucceeds(send("ca", invite()));
  });
  test("HR still cannot send mail", async () => {
    await assertDeniedByRule(send("hr", invite()));
  });
  test("other subject, no invite link, two recipients, extra keys are denied", async () => {
    await assertDeniedByRule(send("oa", invite({message: {subject: "Hi", html: link}})));
    await assertDeniedByRule(send("oa", invite({message: {subject: "You Are Invited to Tashil SW-Point!", html: "<p>x</p>"}})));
    await assertDeniedByRule(send("oa", invite({to: ["a@example.com", "b@example.com"]})));
    await assertDeniedByRule(send("oa", invite({cc: ["x@example.com"]})));
    await assertDeniedByRule(send("oa", invite({message: {subject: "You Are Invited to Tashil SW-Point!",
      html: "https://evil.example.com/finish-signup?inviteId=AbCdEfGhIjKlMnOpQrSt"}})));
  });
  test("super admin unchanged", async () => {
    await assertSucceeds(send("sa", {to: ["x@example.com"], message: {subject: "any", html: "any"}}));
  });
});
