/**
 * Emulator test (TAS-713): the fake-GPS alert from onDelegateTrackingWritten
 * against a real Firestore (transactions, ids, the day rule, the membership
 * check, failure handling). Fake ids only.
 *
 *   npm run test:e2e:tas713-mock-alert
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas713-org";
const CO = "seed-fake-tas713-co";
const CO_DXB = "seed-fake-tas713-dxb";

test("fake-GPS alert: once per company day, server-only, retried safely", {skip: !live}, async (t) => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas713"});
  const {handleTrackingWrite} = require("../lib/delegate_tracking_verify");
  const db = getFirestore();
  const at = (iso) => Timestamp.fromDate(new Date(iso));

  await db.doc(`organizations/${ORG}/branches/b1`).set({name: "فرع وهمي",
    location: {latitude: 30.0444, longitude: 31.2357}, geofenceRadius: 100});
  await db.doc(`company_payroll_configs/${CO_DXB}`).set({timeZone: "Asia/Dubai"});

  const base = (id, co = CO) => ({
    delegateId: id, delegateName: "client name", companyUID: co, companyId: co,
    organizationUID: ORG, organizationId: ORG, branchId: "b1", branchName: "client branch",
    currentStatus: "inside", lastLatitude: 30.0444, lastLongitude: 31.2357, isOnline: true,
  });
  const member = (id, co = CO, extra = {}) => db.doc(`organizations/${ORG}/companies/${co}/delegates/${id}`)
    .set({uid: id, status: "active", fullName: "مندوب وهمي", phoneNumber: "01000000000", ...extra});

  let seq = 0;
  // Write [after] to the doc and run the trigger body as the event would.
  const write = async (id, before, after, opts = {}) => {
    const ref = db.doc(`delegate_tracking/${id}`);
    await ref.set(after);
    const eventId = opts.eventId || `ev-${id}-${++seq}`;
    const r = await handleTrackingWrite(opts.db || db, {delegateId: id, ref, before, after, eventId,
      eventAgeMs: opts.eventAgeMs || 0});
    return {...r, eventId, doc: (await ref.get()).data()};
  };
  const alerts = async (id) => (await db.collection("notifications")
    .where("targetDelegateId", "==", id).where("type", "==", "mock_location_alert").get()).docs;
  const audits = async (id) => (await db.collection("security_audit_logs")
    .where("delegateId", "==", id).where("action", "==", "mock_location_detected_during_tracking").get()).docs;

  await t.test("new detection: one notification + audit with the event id, mockNotifiedAt", async () => {
    const id = "tas713-d1";
    await member(id);
    const before = {...base(id), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const detected = at("2026-12-12T06:00:00Z");
    const after = {...before, isMockLocationDetected: true, mockDetectedAt: detected};
    const r = await write(id, before, after);
    assert.equal(r.mock, "sent");
    const [n] = await alerts(id);
    assert.equal(n.id, `mock_${r.eventId}`);
    const nd = n.data();
    assert.equal(nd.title, "🚨 تحذير أمني: رصد موقع وهمي (Mock Location)");
    assert.match(nd.body, /مندوب وهمي/);
    assert.match(nd.body, /فرع وهمي/);
    assert.equal(nd.delegateUid, `supervisor_${CO}`);
    assert.equal(nd.organizationUID, ORG);
    assert.equal(nd.targetDelegatePhone, "01000000000");
    assert.equal(nd.createdBy, "server");
    assert.ok(nd.createdAt instanceof Timestamp);
    const [a] = await audits(id);
    assert.equal(a.id, `mock_${r.eventId}`);
    assert.equal(a.data().timestamp.toMillis(), detected.toMillis(), "audit time = detection time");
    assert.equal(a.data().companyUID, CO);
    assert.equal(a.data().delegateUid, id);
    assert.equal(r.doc.mockNotifiedAt.toMillis(), detected.toMillis());

    // Retry of the same event (after a successful commit): nothing new.
    const again = await handleTrackingWrite(db, {delegateId: id, ref: db.doc(`delegate_tracking/${id}`),
      before, after, eventId: r.eventId, eventAgeMs: 0});
    assert.equal(again.mock, "already_alerted");
    assert.equal((await alerts(id)).length, 1);
    assert.equal((await audits(id)).length, 1);

    // The trigger's own mockNotifiedAt write fires it again: filtered out.
    const self = await handleTrackingWrite(db, {delegateId: id, ref: db.doc(`delegate_tracking/${id}`),
      before: after, after: r.doc, eventId: "self", eventAgeMs: 0});
    assert.equal(self.mock, "no_detection");

    // Same day, a second shift detection (new mockDetectedAt): silent.
    const later = {...r.doc, mockDetectedAt: at("2026-12-12T13:00:00Z")};
    assert.equal((await write(id, r.doc, later)).mock, "already_alerted");
    // Five more detections the same day: still one alert.
    let prev = later;
    for (let h = 14; h < 19; h++) {
      const next = {...prev, mockDetectedAt: at(`2026-12-12T${h}:00:00Z`)};
      assert.equal((await write(id, prev, next)).mock, "already_alerted");
      prev = next;
    }
    assert.equal((await alerts(id)).length, 1);
    assert.equal((await audits(id)).length, 1);

    // Day 2: a location point without a new detection: nothing.
    const point = {...prev, lastLatitude: 30.0445, mockDetectedAt: Timestamp.fromMillis(prev.mockDetectedAt.toMillis())};
    assert.equal((await write(id, prev, point)).mock, "no_detection");
    // Day 2, a new detection: a second alert.
    const day2 = {...point, mockDetectedAt: at("2026-12-13T06:00:00Z")};
    assert.equal((await write(id, point, day2)).mock, "sent");
    assert.equal((await alerts(id)).length, 2);
    assert.equal((await audits(id)).length, 2);
  });

  await t.test("a point on an old flag (no mockNotifiedAt) reads nothing and alerts nothing", async () => {
    const id = "tas713-d2";
    const old = {...base(id), isMockLocationDetected: true, mockDetectedAt: at("2026-12-09T06:00:00Z"),
      verifiedAt: at("2026-12-09T06:00:00Z")};
    // Any read would throw: the cheap filter and the loop guard stop first.
    const noRead = new Proxy({}, {get: () => {
      throw new Error("no read expected");
    }});
    const point = {...old, mockDetectedAt: Timestamp.fromMillis(old.mockDetectedAt.toMillis())};
    const r = await handleTrackingWrite(noRead, {delegateId: id, ref: db.doc(`delegate_tracking/${id}`),
      before: old, after: point, eventId: "x", eventAgeMs: 0});
    assert.equal(r.mock, "no_detection");
    assert.equal((await alerts(id)).length, 0);
    assert.equal((await audits(id)).length, 0);
  });

  await t.test("company on the doc is not the delegate's: no alert, no audit, no write", async () => {
    const id = "tas713-d3";
    await member(id, CO, {status: "deleted"});
    const after = {...base(id), isMockLocationDetected: true, mockDetectedAt: at("2026-12-12T06:00:00Z"),
      verifiedAt: at("2026-12-12T05:00:00Z")};
    const r = await write(id, {...after, isMockLocationDetected: false, mockDetectedAt: null}, after);
    assert.equal(r.mock, "not_member");
    // A company where the delegate has no link doc at all.
    const other = {...after, companyUID: "seed-fake-tas713-other", companyId: "seed-fake-tas713-other"};
    assert.equal((await write(id, after, {...other, mockDetectedAt: at("2026-12-12T07:00:00Z")})).mock,
      "not_member");
    assert.equal((await alerts(id)).length, 0);
    assert.equal((await audits(id)).length, 0);
    assert.equal((await db.doc(`delegate_tracking/${id}`).get()).get("mockNotifiedAt"), undefined);
  });

  await t.test("the day follows the membership company's zone (Dubai)", async () => {
    const id = "tas713-d4";
    await member(id, CO_DXB);
    const b = {...base(id, CO_DXB), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const first = {...b, isMockLocationDetected: true, mockDetectedAt: at("2026-12-12T19:30:00Z")};
    assert.equal((await write(id, b, first)).mock, "sent");
    const fresh = (await db.doc(`delegate_tracking/${id}`).get()).data();
    // 20:30 UTC = 00:30 the next day in Dubai (22:30 the same day in Cairo).
    const second = {...fresh, mockDetectedAt: at("2026-12-12T20:30:00Z")};
    assert.equal((await write(id, fresh, second)).mock, "sent");
    assert.equal((await alerts(id)).length, 2);
  });

  await t.test("two runs at once for one detection: one alert", async () => {
    const id = "tas713-d5";
    await member(id);
    const before = {...base(id), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const after = {...before, isMockLocationDetected: true, mockDetectedAt: at("2026-12-12T06:00:00Z")};
    const ref = db.doc(`delegate_tracking/${id}`);
    await ref.set(after);
    const run = (eventId) => handleTrackingWrite(db, {delegateId: id, ref, before, after, eventId, eventAgeMs: 0});
    const rs = await Promise.all([run("p1"), run("p2")]);
    assert.deepEqual(rs.map((r) => r.mock).sort(), ["already_alerted", "sent"]);
    assert.equal((await alerts(id)).length, 1);
    assert.equal((await audits(id)).length, 1);
  });

  await t.test("alerts the delegate wrote before (any id) do not silence the server", async () => {
    const id = "tas713-d6";
    await member(id);
    await db.collection("notifications").add({type: "mock_location_alert", targetDelegateId: id,
      delegateUid: `supervisor_${CO}`, createdBy: id});
    await db.collection("security_audit_logs").add({action: "mock_location_detected_during_tracking",
      delegateId: id, delegateUid: id, companyUID: CO});
    const before = {...base(id), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const after = {...before, isMockLocationDetected: true, mockDetectedAt: at("2026-12-12T06:00:00Z")};
    assert.equal((await write(id, before, after)).mock, "sent");
    assert.equal((await alerts(id)).filter((d) => d.get("createdBy") === "server").length, 1);
    assert.equal((await audits(id)).filter((d) => d.get("createdBy") === "server").length, 1);
  });

  await t.test("detection + new position in one write: verdict and alert both written", async () => {
    const id = "tas713-d7";
    await member(id);
    const before = {...base(id), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const after = {...before, lastLatitude: 30.06, isMockLocationDetected: true,
      mockDetectedAt: at("2026-12-12T06:00:00Z")};
    const r = await write(id, before, after);
    assert.equal(r.mock, "sent");
    assert.equal(r.doc.verifiedStatus, "outside");
    assert.ok(r.doc.mockNotifiedAt);
    assert.equal((await alerts(id)).length, 1);
  });

  await t.test("mock path fails: the verdict is still written and the event is retried", async () => {
    const id = "tas713-d8";
    await member(id);
    const failing = new Proxy(db, {get: (target, prop) => {
      if (prop === "collection") {
        return (name) => {
          if (name === "company_payroll_configs") throw new Error("config read failed");
          return target.collection(name);
        };
      }
      const v = target[prop];
      return typeof v === "function" ? v.bind(target) : v;
    }});
    const before = {...base(id), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const after = {...before, lastLatitude: 30.06, isMockLocationDetected: true,
      mockDetectedAt: at("2026-12-12T06:00:00Z")};
    const ref = db.doc(`delegate_tracking/${id}`);
    await ref.set(after);
    await assert.rejects(handleTrackingWrite(failing, {delegateId: id, ref, before, after,
      eventId: "f1", eventAgeMs: 1000}), /config read failed/);
    let doc = (await ref.get()).data();
    assert.equal(doc.verifiedStatus, "outside", "verify ran despite the mock failure");
    assert.equal(doc.mockNotifiedAt, undefined);
    assert.equal((await alerts(id)).length, 0);

    // The retry of the same event succeeds: one alert, verdict untouched.
    const retry = await handleTrackingWrite(db, {delegateId: id, ref, before, after, eventId: "f1", eventAgeMs: 2000});
    assert.equal(retry.mock, "sent");
    assert.equal((await alerts(id)).length, 1);
    doc = (await ref.get()).data();
    assert.ok(doc.mockNotifiedAt);

    // A failing event older than an hour is dropped, not thrown.
    const next = {...doc, mockDetectedAt: at("2026-12-13T06:00:00Z")};
    await ref.set(next);
    const r = await handleTrackingWrite(failing, {delegateId: id, ref, before: doc, after: next,
      eventId: "f2", eventAgeMs: 2 * 3600 * 1000});
    assert.equal(r.mock, null);
  });

  await t.test("ids with a slash (delegate-written) match nothing and never throw", async () => {
    const id = "tas713-d10";
    await member(id);
    const before = {...base(id), isMockLocationDetected: false, verifiedAt: at("2026-12-12T05:00:00Z")};
    const after = {...before, branchId: "a/b", companyUID: `${CO}/x`, isMockLocationDetected: true,
      mockDetectedAt: at("2026-12-12T06:00:00Z")};
    const r = await write(id, before, after);
    assert.equal(r.mock, "not_member");
    assert.equal(r.doc.verifiedReason, "branch_not_found");
    assert.equal(r.doc.scopeMismatch, true);
    assert.equal((await alerts(id)).length, 0);
  });

  await t.test("delete: nothing", async () => {
    const r = await handleTrackingWrite(db, {delegateId: "tas713-d9", ref: db.doc("delegate_tracking/tas713-d9"),
      before: {isMockLocationDetected: true}, after: null, eventId: "del", eventAgeMs: 0});
    assert.equal(r.mock, null);
  });
});
