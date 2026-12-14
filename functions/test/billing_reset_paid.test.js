// TAS-877: "paid for the current period" for setDelegateHold (same rule as the web, TAS-821).
const test = require("node:test");
const assert = require("node:assert/strict");
const P = require("../lib/billing_reset_paid");
const {periodCodeAt} = require("../lib/billing_cycle");

const now = new Date("2027-02-10T10:00:00Z");
const code = periodCodeAt(now);

function fakeDb(docs, {fail = false} = {}) {
  const reads = [];
  return {
    reads,
    collection(c) {
      return {
        doc(id) {
          return {
            async get() {
              reads.push(`${c}/${id}`);
              if (fail) throw new Error("unavailable");
              const d = docs[`${c}/${id}`];
              return {exists: !!d, data: () => d};
            },
          };
        },
      };
    },
  };
}

test("coverage paid for the current period = paid", async () => {
  const db = fakeDb({[`subscription_coverage/${code}_u1`]: {status: "paid"}});
  assert.equal(await P.loadPaidForPeriod(db, "u1", now), true);
  assert.deepEqual(db.reads.sort(), [`delegate_requests/u1`, `subscription_coverage/${code}_u1`].sort());
});

for (const status of ["pending", "failed", "expired", ""]) {
  test(`coverage "${status}" = not paid`, async () => {
    const db = fakeDb({[`subscription_coverage/${code}_u1`]: {status}});
    assert.equal(await P.loadPaidForPeriod(db, "u1", now), false);
  });
}

test("paid only for the next period = not paid", async () => {
  const next = periodCodeAt(new Date("2027-08-10T10:00:00Z"));
  assert.notEqual(next, code);
  const db = fakeDb({
    [`subscription_coverage/${next}_u1`]: {status: "paid"},
    "delegate_requests/u1": {periodCode: next, paymentStatus: "paid", requestType: "new_delegate"},
  });
  assert.equal(await P.loadPaidForPeriod(db, "u1", now), false);
});

test("no coverage and no registration (a web delegate) = not paid", async () => {
  assert.equal(await P.loadPaidForPeriod(fakeDb({}), "u1", now), false);
});

test("a paid registration for the period counts (like the web)", async () => {
  const db = fakeDb({"delegate_requests/u1": {periodCode: code, paymentStatus: "paid"}});
  assert.equal(await P.loadPaidForPeriod(db, "u1", now), true);
});

test("waived counts only for a free-promotion period", () => {
  const freeNow = new Date("2026-10-10T10:00:00Z");
  const freeCode = periodCodeAt(freeNow);
  assert.equal(P.paidForPeriodFrom(null, {periodCode: freeCode, paymentStatus: "waived"}, freeCode), true);
  assert.equal(P.paidForPeriodFrom(null, {periodCode: code, paymentStatus: "waived"}, code), false);
});

test("a stamped subscription on the delegate doc is not read", async () => {
  const db = fakeDb({"organizations/o1/companies/c1/delegates/u1": {subscription: {paymentStatus: "paid", periodCode: code}}});
  assert.equal(await P.loadPaidForPeriod(db, "u1", now), false);
});

test("a failed read = not paid (fail closed), warned", async () => {
  const warns = [];
  const db = fakeDb({}, {fail: true});
  assert.equal(await P.loadPaidForPeriod(db, "u1", now, (m) => warns.push(m)), false);
  assert.equal(warns.length, 1);
});

test("empty uid reads nothing", async () => {
  const db = fakeDb({});
  assert.equal(await P.loadPaidForPeriod(db, " ", now), false);
  assert.equal(db.reads.length, 0);
});

test("the read happens only for a billing_cycle_reset remove by a non-super caller in a paid chain", () => {
  const base = {hold: "billing_cycle_reset", op: "remove", freeChain: false, uid: "u1", callerRole: "organization-admin"};
  assert.equal(P.needsPaidForPeriodRead(base), true);
  assert.equal(P.needsPaidForPeriodRead({...base, callerRole: "technical-support"}), true);
  assert.equal(P.needsPaidForPeriodRead({...base, callerRole: "super-admin"}), false);
  assert.equal(P.needsPaidForPeriodRead({...base, callerRole: "admin"}), false);
  assert.equal(P.needsPaidForPeriodRead({...base, callerRole: "hr"}), false);
  assert.equal(P.needsPaidForPeriodRead({...base, hold: "admin_suspend"}), false);
  assert.equal(P.needsPaidForPeriodRead({...base, op: "add"}), false);
  assert.equal(P.needsPaidForPeriodRead({...base, freeChain: true}), false);
  assert.equal(P.needsPaidForPeriodRead({...base, uid: ""}), false);
});
