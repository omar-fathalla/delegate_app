// TAS-485: one definition of an active staff account, shared by the
// supervisor cards, the supervisor broadcast push and the branch-location
// report notifications.
const test = require("node:test");
const assert = require("node:assert/strict");
const {isActiveStaff, INACTIVE_STAFF_STATUSES} = require("../lib/staff_status");
const {supervisorRecipientUids, staffUserFrom, loadSupervisorSources} = require("../lib/supervisor_broadcast_push");
const {companySupervisorDocs, cardsFrom} = require("../lib/supervisor_cards_logic");
const {activeStaffUids, COMPANY_SUPERVISOR_ROLES} = require("../lib/branch_location_report_notify_logic");

test("isActiveStaff: stopped statuses (any case) and isActive:false are inactive", () => {
  for (const s of INACTIVE_STAFF_STATUSES) {
    assert.equal(isActiveStaff({status: s}), false, s);
    assert.equal(isActiveStaff({status: s.toUpperCase()}), false, s.toUpperCase());
    assert.equal(isActiveStaff({status: ` ${s} `}), false, `padded ${s}`);
  }
  assert.equal(isActiveStaff({status: "Approved", isActive: false}), false);
  assert.equal(isActiveStaff({isActive: false}), false);
});

test("isActiveStaff: Approved / approved / active / empty / missing are active", () => {
  for (const s of ["Approved", "approved", "active", "", undefined, null, 5]) {
    assert.equal(isActiveStaff({status: s}), true, String(s));
  }
  assert.equal(isActiveStaff({}), true);
  assert.equal(isActiveStaff({status: "approved", isActive: true}), true);
});

// One fixture; the cards, the push and the report notifications agree.
const FIXTURE = [
  {uid: "invited-admin", role: "company-admin", status: "Approved"}, // claimStaffInvite
  {uid: "sup-active", role: "supervisor", status: "active"},
  {uid: "sup-nostatus", role: "supervisor"},
  {uid: "sup-flag-off", role: "supervisor", status: "approved", isActive: false},
  {uid: "sup-suspended", role: "supervisor", status: "SUSPENDED"},
  {uid: "admin-deleted", role: "admin", status: "deleted"},
  {uid: "hr", role: "hr", status: "active"},
];
const EXPECTED = ["invited-admin", "sup-active", "sup-nostatus"];

test("cards, push and report notifications pick the same active staff", () => {
  const docs = FIXTURE.map(({uid, ...data}) => ({id: uid, data: {...data, phoneNumber: `0100${uid}`}}));
  const cards = cardsFrom("caller", companySupervisorDocs(docs)).map((c) => c.uid).sort();
  const push = supervisorRecipientUids({staffUsers: FIXTURE}).sort();
  const report = activeStaffUids(FIXTURE, COMPANY_SUPERVISOR_ROLES).sort();
  assert.deepEqual(cards, EXPECTED);
  assert.deepEqual(push, EXPECTED);
  assert.deepEqual(report, EXPECTED);
});

test("staffUserFrom / loadSupervisorSources read isActive, so a flagged-off staff gets no push", async () => {
  const data = {role: "supervisor", status: "approved", isActive: false, phoneNumber: "x"};
  assert.deepEqual(staffUserFrom("u1", (k) => data[k]),
    {uid: "u1", role: "supervisor", status: "approved", isActive: false});

  const snap = (docs) => ({docs: docs.map(([id, d]) => ({id, get: (k) => d[k]}))});
  const db = {collection: () => ({where: (f) => ({get: async () => f === "companyUID" ?
    snap([["off", data], ["on", {role: "supervisor", status: "Approved"}]]) : snap([])})})};
  const src = await loadSupervisorSources(db, "co1");
  assert.deepEqual(supervisorRecipientUids(src), ["on"]);
});
