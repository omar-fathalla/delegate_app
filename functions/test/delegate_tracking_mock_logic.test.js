// TAS-713: fake-GPS alert from the server (pure logic, no emulator).
const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/delegate_tracking_mock_logic");
const {Timestamp} = require("firebase-admin/firestore");

const ts = (iso) => Timestamp.fromDate(new Date(iso));

test("sameInstant compares by value, not by object", () => {
  const a = ts("2026-12-12T08:00:00Z");
  const b = Timestamp.fromMillis(a.toMillis());
  assert.notEqual(a, b);
  assert.equal(L.sameInstant(a, b), true);
  assert.equal(L.sameInstant(a, ts("2026-12-12T08:00:01Z")), false);
  assert.equal(L.sameInstant(null, undefined), true);
  assert.equal(L.sameInstant(a, null), false);
  // wrong types count as missing
  assert.equal(L.sameInstant("2026-12-12", 5), true);
  assert.equal(L.instantMs({toMillis: () => NaN}), null);
});

test("cheap filter: only a write that raises a new mockDetectedAt", () => {
  const t1 = ts("2026-12-12T08:00:00Z");
  const flagged = {isMockLocationDetected: true, mockDetectedAt: t1, lastLatitude: 30};
  // first detection on a doc without one, or a new doc
  assert.equal(L.newMockDetection({isMockLocationDetected: false}, flagged), t1.toMillis());
  assert.equal(L.newMockDetection(null, flagged), t1.toMillis());
  // a location point: same instant, new Timestamp object
  const point = {...flagged, mockDetectedAt: Timestamp.fromMillis(t1.toMillis()), lastLatitude: 31};
  assert.equal(L.newMockDetection(flagged, point), null);
  // an old flag (3 days) with no mockNotifiedAt, a new point: nothing
  const old = {isMockLocationDetected: true, mockDetectedAt: ts("2026-12-09T08:00:00Z")};
  assert.equal(L.newMockDetection(old, {...old, lastLatitude: 1}), null);
  // the trigger's own mockNotifiedAt / verified* writes: nothing
  assert.equal(L.newMockDetection(flagged, {...flagged, mockNotifiedAt: t1, verifiedAt: t1}), null);
  // a new detection on top of an old one
  const t2 = ts("2026-12-12T13:00:00Z");
  assert.equal(L.newMockDetection(flagged, {...flagged, mockDetectedAt: t2}), t2.toMillis());
  // flag not raised, no time, a delete
  assert.equal(L.newMockDetection(null, {isMockLocationDetected: false, mockDetectedAt: t1}), null);
  assert.equal(L.newMockDetection(null, {isMockLocationDetected: true}), null);
  assert.equal(L.newMockDetection(null, {isMockLocationDetected: true, mockDetectedAt: "x"}), null);
  assert.equal(L.newMockDetection(flagged, null), null);
});

test("once per day of the detection, in the company's zone", () => {
  const ms = (iso) => Date.parse(iso);
  const cairo = "Africa/Cairo";
  const dubai = "Asia/Dubai";
  assert.equal(L.shouldAlert(ms("2026-12-12T06:00:00Z"), null, cairo), true);
  // day 1 at 8 then a second shift at 3 pm: silent
  assert.equal(L.shouldAlert(ms("2026-12-12T13:00:00Z"), ms("2026-12-12T06:00:00Z"), cairo), false);
  // day 2: alert again
  assert.equal(L.shouldAlert(ms("2026-12-13T06:00:00Z"), ms("2026-12-12T13:00:00Z"), cairo), true);
  // 20:30 UTC is 00:30 next day in Dubai, 22:30 the same day in Cairo
  const first = ms("2026-12-12T19:30:00Z");
  const second = ms("2026-12-12T20:30:00Z");
  assert.equal(L.shouldAlert(second, first, dubai), true);
  assert.equal(L.shouldAlert(second, first, cairo), false);
  // a retry after midnight still uses the detection day: same detection, same day
  assert.equal(L.shouldAlert(first, first, cairo), false);
});

test("name and phone from the link doc (field names vary)", () => {
  assert.equal(L.delegateNameOf({fullName: " A B ", name: "x"}), "A B");
  assert.equal(L.delegateNameOf({firstName: "A", lastName: "C"}), "A C");
  assert.equal(L.delegateNameOf({name: "N"}), "N");
  assert.equal(L.delegateNameOf(null), "");
  assert.equal(L.delegatePhoneOf({phone: "0100", mobile: "0111"}), "0100");
  assert.equal(L.delegatePhoneOf({mobileNumber: "0122"}), "0122");
  assert.equal(L.delegatePhoneOf({}), "");
  assert.equal(L.branchNameOf({name: "فرع"}, "client"), "فرع");
  assert.equal(L.branchNameOf(null, "client"), "client");
});

const INPUT = {
  delegateId: "d1", organizationId: "o1", companyId: "c1",
  delegateName: "أحمد", delegatePhone: "0100", branchName: "فرع المعادي",
};

test("notification has every field the app wrote (title/body for the push)", () => {
  const n = L.mockNotification(INPUT, "SERVER_TS");
  assert.deepEqual(Object.keys(n).sort(), [
    "body", "branchName", "breachDistanceMeters", "companyId", "companyUID", "createdAt",
    "createdBy", "delegateUid", "deletedBy", "isRead", "organizationId", "organizationUID",
    "read", "targetDelegateId", "targetDelegateName", "targetDelegatePhone", "title", "type",
  ]);
  assert.equal(n.title, "🚨 تحذير أمني: رصد موقع وهمي (Mock Location)");
  assert.equal(n.body,
    "تم رصد استخدام برنامج تزييف موقع (Fake GPS) بواسطة المندوب أحمد في فرع (فرع المعادي).");
  assert.equal(n.type, "mock_location_alert");
  assert.equal(n.delegateUid, "supervisor_c1");
  assert.equal(n.createdBy, "server");
  assert.equal(n.companyUID, "c1");
  assert.equal(n.organizationUID, "o1");
  assert.equal(n.targetDelegateId, "d1");
  assert.equal(n.breachDistanceMeters, 0);
  assert.equal(n.isRead, false);
  assert.equal(n.read, false);
  assert.deepEqual(n.deletedBy, []);
  assert.equal(n.createdAt, "SERVER_TS");
});

test("audit log: the shape the HR attendance tab reads, timestamp = detection", () => {
  const detected = ts("2026-12-12T08:00:00Z");
  const a = L.mockAuditLog(INPUT, {latitude: 30, longitude: 31}, detected);
  assert.equal(a.action, "mock_location_detected_during_tracking");
  assert.equal(a.type, "security_violation");
  assert.equal(a.delegateUid, "d1");
  assert.equal(a.delegateId, "d1");
  assert.equal(a.companyUID, "c1");
  assert.equal(a.companyId, "c1");
  assert.equal(a.organizationUID, "o1");
  assert.equal(a.organizationId, "o1");
  assert.equal(a.timestamp, detected);
  assert.equal(a.latitude, 30);
  assert.equal(a.longitude, 31);
  assert.equal(a.createdBy, "server");
});
