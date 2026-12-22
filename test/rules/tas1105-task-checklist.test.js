/**
 * TAS-1105: checklist steps on a field task. The sender owns the steps
 * (checklist, checklistIds, requireAllChecklistItems); the assigned delegate
 * ticks one step a write in checklistDone.{id} = {at: now, by: itself}, and
 * «تم» waits for every step when the sender asked for it. Fake data only.
 *
 * npm run test:rules:tas1105-checklist
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, updateDoc, serverTimestamp, deleteField, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas1105-org";
const CO = "seed-fake-tas1105-co";
const task = (id) => `organizations/${ORG}/tasks/${id}`;
const IDS = ["sa", "sb", "sc"];
const STEPS = IDS.map((id, i) => ({id, title: `خطوة ${i + 1}`}));
let env;

const base = {
  title: "زيارة", description: "d", status: "pending", companyId: CO, createdBy: "sup",
  assignedTo: "del-1", priority: "low", fake: true,
};

async function seed(id, extra = {}) {
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), task(id)), {...base, ...extra}));
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas1105",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/sup"), {role: "supervisor", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, "users/sup2"), {role: "supervisor", organizationUID: ORG, companyUID: CO, fake: true});
  });
});

after(async () => env && env.cleanup());

const asDel = (uid) => env.authenticatedContext(uid, {role: "delegate", orgId: ORG, companyId: CO, delegateId: uid})
  .firestore();
const asStaff = (uid) => env.authenticatedContext(uid).firestore();
const tick = (id, by = "del-1") => ({[`checklistDone.${id}`]: {at: serverTimestamp(), by}, checklistLastItem: id});
const untick = (id) => ({[`checklistDone.${id}`]: deleteField(), checklistLastItem: id});
const withSteps = (extra = {}) => ({checklist: STEPS, checklistIds: IDS, requireAllChecklistItems: true, ...extra});

describe("checklist ticks (TAS-1105)", () => {
  test("the assigned delegate ticks and unticks a step", async () => {
    await seed("t1", withSteps());
    const db = asDel("del-1");
    await assertSucceeds(updateDoc(doc(db, task("t1")), tick("sa")));
    await assertSucceeds(updateDoc(doc(db, task("t1")), tick("sb")));
    await assertSucceeds(updateDoc(doc(db, task("t1")), untick("sa")));
  });
  test("never another delegate's name, a past time, extra keys, or two steps at once", async () => {
    await seed("t2", withSteps());
    const db = asDel("del-1");
    await assertFails(updateDoc(doc(db, task("t2")), tick("sa", "del-9")));
    await assertFails(updateDoc(doc(db, task("t2")),
      {"checklistDone.sa": {at: Timestamp.fromDate(new Date(2020, 0, 1)), by: "del-1"}, checklistLastItem: "sa"}));
    await assertFails(updateDoc(doc(db, task("t2")),
      {"checklistDone.sa": {at: serverTimestamp(), by: "del-1", note: "x"}, checklistLastItem: "sa"}));
    await assertFails(updateDoc(doc(db, task("t2")), {...tick("sa"), "checklistDone.sb": {at: serverTimestamp(), by: "del-1"}}));
    await assertFails(updateDoc(doc(db, task("t2")), {"checklistDone.sa": {at: serverTimestamp(), by: "del-1"}}));
  });
  test("only ids the sender listed", async () => {
    await seed("t3", withSteps());
    await assertFails(updateDoc(doc(asDel("del-1"), task("t3")), tick("zz")));
  });
  test("a delegate never edits the steps, their titles, or the rule", async () => {
    await seed("t4", withSteps());
    const db = asDel("del-1");
    await assertFails(updateDoc(doc(db, task("t4")), {checklist: [{id: "sa", title: "غيّرتها"}, ...STEPS.slice(1)]}));
    await assertFails(updateDoc(doc(db, task("t4")), {checklistIds: [...IDS, "sd"]}));
    await assertFails(updateDoc(doc(db, task("t4")), {requireAllChecklistItems: false}));
  });
  test("a delegate never changes the sender's image or text (TAS-1103)", async () => {
    await seed("t5", withSteps({imagePath: "task_images/co/sup/task_sup_a", imagePaths: ["task_images/co/sup/task_sup_a"]}));
    const db = asDel("del-1");
    await assertFails(updateDoc(doc(db, task("t5")), {imagePath: deleteField(), imagePaths: deleteField()}));
    await assertFails(updateDoc(doc(db, task("t5")), {title: "x"}));
  });
  test("an unassigned delegate cannot tick", async () => {
    await seed("t6", withSteps());
    await assertFails(updateDoc(doc(asDel("del-2"), task("t6")), tick("sa", "del-2")));
  });
});

describe("«تم» waits for the steps (TAS-1105)", () => {
  test("blocked until every step is ticked, then allowed", async () => {
    await seed("d1", withSteps());
    const db = asDel("del-1");
    await assertFails(updateDoc(doc(db, task("d1")), {status: "completed", completedBy: null}));
    await updateDoc(doc(db, task("d1")), tick("sa"));
    await updateDoc(doc(db, task("d1")), tick("sb"));
    await assertFails(updateDoc(doc(db, task("d1")), {status: "completed", completedBy: null}));
    await updateDoc(doc(db, task("d1")), tick("sc"));
    await assertSucceeds(updateDoc(doc(db, task("d1")), {status: "completed", completedBy: null}));
  });
  test("not required: «تم» any time", async () => {
    await seed("d2", withSteps({requireAllChecklistItems: false}));
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("d2")), {status: "completed", completedBy: null}));
  });
  test("an old task with no steps completes as before", async () => {
    await seed("d3");
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("d3")), {status: "inProgress"}));
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("d3")), {status: "completed", completedBy: null}));
  });
});

describe("the sender owns the steps (TAS-1105)", () => {
  test("the sender creates up to 20 steps, never more, never with ticks", async () => {
    const db = asStaff("sup");
    const ids = Array.from({length: 20}, (_, i) => `s${i}`);
    const now = Timestamp.now();
    const create = {...base, createdAt: now, dueDate: now};
    await assertSucceeds(setDoc(doc(db, task("c1")),
      {...create, checklist: ids.map((id) => ({id, title: id})), checklistIds: ids, requireAllChecklistItems: true}));
    await assertFails(setDoc(doc(db, task("c2")),
      {...create, checklist: [...ids, "s20"].map((id) => ({id, title: id})), checklistIds: [...ids, "s20"]}));
    await assertFails(setDoc(doc(db, task("c3")),
      {...create, ...withSteps(), checklistDone: {sa: {at: now, by: "del-1"}}}));
  });
  test("the sender edits the steps; another supervisor does not", async () => {
    await seed("e1", withSteps());
    const edit = {checklist: STEPS.slice(0, 2), checklistIds: IDS.slice(0, 2), requireAllChecklistItems: false};
    await assertFails(updateDoc(doc(asStaff("sup2"), task("e1")), edit));
    await assertSucceeds(updateDoc(doc(asStaff("sup"), task("e1")), edit));
  });
});

// TAS-1109 (Grok review of TAS-1105): staff never forge a tick, and the
// ticks freeze once the task is done or cancelled.
describe("ticks belong to the delegate, and freeze when the task ends (TAS-1109)", () => {
  const now = Timestamp.fromDate(new Date(2026, 11, 22));
  test("staff never add or change a tick, nor checklistLastItem", async () => {
    await seed("s1", withSteps({checklistDone: {sa: {at: now, by: "del-1"}}}));
    for (const uid of ["sup", "sup2"]) {
      const db = asStaff(uid);
      await assertFails(updateDoc(doc(db, task("s1")), tick("sb", "del-1")));
      await assertFails(updateDoc(doc(db, task("s1")), {"checklistDone.sa": {at: serverTimestamp(), by: "del-1"}}));
      await assertFails(updateDoc(doc(db, task("s1")), {checklistLastItem: "sb"}));
    }
    // Staff still move the status of a task with ticks.
    await assertSucceeds(updateDoc(doc(asStaff("sup2"), task("s1")), {status: "inProgress"}));
  });
  test("the sender drops the ticks of the steps it removed", async () => {
    await seed("s2", withSteps({checklistDone: {sa: {at: now, by: "del-1"}, sc: {at: now, by: "del-1"}}}));
    await assertSucceeds(updateDoc(doc(asStaff("sup"), task("s2")), {
      checklist: STEPS.slice(0, 2), checklistIds: IDS.slice(0, 2), "checklistDone.sc": deleteField(),
    }));
  });
  test("no tick or untick on a completed or cancelled task", async () => {
    const all = {sa: {at: now, by: "del-1"}, sb: {at: now, by: "del-1"}, sc: {at: now, by: "del-1"}};
    await seed("s3", withSteps({status: "completed", checklistDone: all}));
    await assertFails(updateDoc(doc(asDel("del-1"), task("s3")), untick("sa")));
    await seed("s4", withSteps({status: "cancelled"}));
    await assertFails(updateDoc(doc(asDel("del-1"), task("s4")), tick("sa")));
  });
  test("checklistLastItem alone, with no tick change, is refused", async () => {
    await seed("s5", withSteps());
    await assertFails(updateDoc(doc(asDel("del-1"), task("s5")), {checklistLastItem: "sa"}));
  });
});

// TAS-1108: finishing from the details screen now sends the server time.
describe("the finish time from the assigned delegate (TAS-1108)", () => {
  const all = Object.fromEntries(IDS.map((id) => [id, {at: Timestamp.fromDate(new Date(2026, 11, 22)), by: "del-1"}]));
  const finish = {status: "completed", completedAt: serverTimestamp()};
  test("completes a plain task and a task with every step ticked", async () => {
    await seed("f1", {status: "inProgress", completedAt: null, completedBy: null});
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("f1")), {...finish, notes: "تمام"}));
    await seed("f2", withSteps({status: "inProgress", checklistDone: all}));
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("f2")), finish));
    // A note after the finish leaves the time alone.
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("f2")), {notes: "بعدها"}));
  });
  test("the time does not get past a missing step", async () => {
    await seed("f3", withSteps({status: "inProgress"}));
    await assertFails(updateDoc(doc(asDel("del-1"), task("f3")), finish));
  });
  test("a delegate never writes a name in completedBy, even its own", async () => {
    await seed("f4", {status: "inProgress"});
    await assertFails(updateDoc(doc(asDel("del-1"), task("f4")), {...finish, completedBy: "del-1"}));
  });
  test("the sender finishes and reopens the task", async () => {
    await seed("f5", {status: "inProgress"});
    await assertSucceeds(updateDoc(doc(asStaff("sup"), task("f5")), finish));
    await assertSucceeds(updateDoc(doc(asStaff("sup"), task("f5")),
      {status: "pending", completedAt: null, completedBy: null}));
  });
});
