/** TAS-1192: invite channel, phone and server-only send state. npm run test:rules:tas1192 */
const test = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("@firebase/rules-unit-testing");
const {doc, setDoc, updateDoc, getDoc, Timestamp} = require("firebase/firestore");

let env;
test.before(async () => {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080").split(":");
  env = await initializeTestEnvironment({projectId: "demo-tas1192-rules", firestore: {host, port: Number(port),
    rules: fs.readFileSync(path.join(__dirname, "../../firestore.rules"), "utf8")}});
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, "organizations/o1"), {name: "o"});
    await setDoc(doc(db, "organizations/o1/companies/c1"), {name: "c"});
    await setDoc(doc(db, "users/org"), {role: "organization-admin", organizationUID: "o1"});
    await setDoc(doc(db, "users/sa"), {role: "super-admin"});
  });
});
test.after(async () => { await env.cleanup(); });

const as = (uid, claims) => env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}, ...claims}).firestore();
const org = () => as("org", {role: "organization-admin", orgId: "o1"});
const sa = () => as("sa", {role: "super-admin"});
const base = (o = {}) => ({email: "", channel: "sms", phoneNumber: "01012345678", roleToAssign: "company-admin", organizationId: "o1",
  companyId: "c1", invitedByUid: "org", status: "pending", expiresAt: Timestamp.fromMillis(Date.now() + 6 * 86400000), ...o});
let n = 0;
const create = (data, db = org()) => setDoc(doc(db, `invites/i${++n}`), data);

test("create: each channel, and the older shape without one", async () => {
  await assertSucceeds(create(base()));
  await assertSucceeds(create(base({channel: "whatsapp", phoneNumber: "0501234567"})));
  await assertSucceeds(create(base({channel: "email", email: "a@b.co"})));
  const {channel, ...old} = base({email: "a@b.co", phoneNumber: null});
  await assertSucceeds(create(old));
});

test("create: bad channel, bad phone, mixed email, org-admin by phone, client send state", async () => {
  await assertFails(create(base({channel: "fax"})));
  await assertFails(create(base({phoneNumber: null})));
  await assertFails(create(base({phoneNumber: "+201012345678"})));
  await assertFails(create(base({email: "a@b.co"})));
  await assertFails(create(base({delivery: {state: "sent"}})));
  const orgAdmin = {roleToAssign: "org-admin", companyId: null};
  await assertFails(create(base(orgAdmin), sa()));
  await assertSucceeds(create(base({...orgAdmin, channel: "email", email: "a@b.co"}), sa()));
});

test("update: cancel works; phone, email, channel and send state are server-only", async () => {
  const ref = doc(org(), "invites/u1");
  await setDoc(ref, base());
  for (const patch of [{phoneNumber: "01112345678"}, {email: "x@y.co"}, {channel: "whatsapp"}, {delivery: {state: "sent"}}]) {
    await assertFails(updateDoc(ref, patch));
  }
  await assertSucceeds(updateDoc(ref, {status: "cancelled"}));
});

test("codes, the send queue and fake messages are closed to everyone", async () => {
  for (const p of ["phone_codes/a", "outbound_messages/a", "fake_outbound_messages/a"]) {
    for (const db of [sa(), org()]) {
      await assertFails(getDoc(doc(db, p)));
      await assertFails(setDoc(doc(db, p), {a: 1}));
    }
  }
});
