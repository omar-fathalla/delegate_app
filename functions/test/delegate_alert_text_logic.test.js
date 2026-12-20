// TAS-1066: the server owns the words of a delegate's geofence alert.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {
  GEOFENCE_TITLES,
  cleanClientText,
  cleanMeters,
  geofenceAlertText,
  membershipName,
  membershipPath,
  needsServerText,
} = require("../lib/delegate_alert_text_logic");

const FAKE_WARNING = "🚨 تحذير أمني: موقع وهمي";

test("client geofence alerts need server text, function docs and other types do not", () => {
  for (const type of ["geofence_breach", "geofence_breach_offline_sync", "geofence_return"]) {
    assert.equal(needsServerText({type, createdBy: "d1"}), true, type);
    assert.equal(needsServerText({type}), true, `${type} without createdBy`);
    assert.equal(needsServerText({type, createdBy: "server"}), false, `${type} from a function`);
  }
  for (const type of ["mock_location_alert", "attendance_check_in", "leave_request", "", undefined, 5]) {
    assert.equal(needsServerText({type, createdBy: "d1"}), false, String(type));
  }
});

test("a forged fake-GPS title under geofence_breach is replaced by the fixed title", () => {
  const n = {
    type: "geofence_breach",
    title: FAKE_WARNING,
    body: "تم رصد برنامج تزييف موقع، كلم الإدارة فوراً",
    targetDelegateName: "أحمد علي",
    branchName: "فرع التجمع",
    breachDistanceMeters: 42,
  };
  const t = geofenceAlertText("geofence_breach", {serverName: "", notification: n});
  assert.equal(t.title, GEOFENCE_TITLES.geofence_breach);
  assert.equal(t.body, "المندوب أحمد علي خرج عن نطاق فرع (فرع التجمع) بـ 42 متر ومستمر خارج النطاق بعد فترة السماح.");
  assert.ok(!t.title.includes("🚨") && !t.body.includes("🚨"));
  assert.ok(!t.body.includes("تزييف"));
});

test("the membership name wins over the client's name", () => {
  const n = {type: "geofence_return", targetDelegateName: FAKE_WARNING, branchName: "ب1"};
  const t = geofenceAlertText("geofence_return", {serverName: "سارة محمود", notification: n});
  assert.equal(t.title, GEOFENCE_TITLES.geofence_return);
  assert.equal(t.body, "عاد المندوب سارة محمود إلى داخل نطاق فرع (ب1).");
});

test("client name and branch lose emoji, line breaks and length; empty ones get a default", () => {
  assert.equal(cleanClientText(FAKE_WARNING), "تحذير أمني موقع وهمي");
  assert.equal(cleanClientText("أحمد\n🚨\tعلي"), "أحمد علي");
  assert.equal(cleanClientText("Branch-1 (Mall) / A_2"), "Branch-1 (Mall) / A_2");
  assert.equal(Array.from(cleanClientText("ا".repeat(200))).length, 60);
  assert.equal(cleanClientText(42), "");
  const t = geofenceAlertText("geofence_breach_offline_sync", {serverName: "", notification: {branchName: "⚠️"}});
  assert.equal(t.title, GEOFENCE_TITLES.geofence_breach_offline_sync);
  assert.equal(t.body, "تم رصد مغادرة المندوب المندوب لنطاق فرع (غير محدد) أثناء انقطاع الاتصال.");
});

test("distance is a positive whole number, capped; anything else drops the phrase", () => {
  assert.equal(cleanMeters(12.6), 13);
  assert.equal(cleanMeters("30"), 30);
  assert.equal(cleanMeters(1e12), 100000);
  for (const v of [0, -5, NaN, "x", null, undefined, {}]) assert.equal(cleanMeters(v), 0, String(v));
  const t = geofenceAlertText("geofence_breach", {serverName: "م", notification: {breachDistanceMeters: "x", branchName: "ف"}});
  assert.equal(t.body, "المندوب م خرج عن نطاق فرع (ف) ومستمر خارج النطاق بعد فترة السماح.");
});

test("membership name and path", () => {
  assert.equal(membershipName({fullName: "  كامل  ", firstName: "x"}), "كامل");
  assert.equal(membershipName({firstName: "أ", lastName: "ب"}), "أ ب");
  assert.equal(membershipName({name: "ن"}), "ن");
  assert.equal(membershipName(null), "");
  assert.equal(membershipPath({organizationUID: "o1", createdBy: "d1"}, "c1"), "organizations/o1/companies/c1/delegates/d1");
  assert.equal(membershipPath({organizationId: "o1", createdBy: "d1"}, "c1"), "organizations/o1/companies/c1/delegates/d1");
  assert.equal(membershipPath({organizationUID: "o1", createdBy: "a/b"}, "c1"), null);
  assert.equal(membershipPath({organizationUID: "", createdBy: "d1"}, "c1"), null);
  assert.equal(membershipPath({organizationUID: "o1", createdBy: "d1"}, ""), null);
});
