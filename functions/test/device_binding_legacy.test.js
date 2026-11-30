// TAS-261: an old Build.ID binding moves once to the unique ANDROID_ID.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {decideDeviceBinding} = require("../lib/delegate_login_logic");

const base = {approvedRequestId: null, pendingRequestId: null};

describe("decideDeviceBinding with a legacy id", () => {
  test("old Build.ID binding + same legacy id -> moved to the new aid_ id", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, storedDeviceId: "TP1A.220624.014", requestedDeviceId: "aid_abc123", legacyDeviceId: "TP1A.220624.014"}),
      {action: "bind", deviceId: "aid_abc123", consumeRequestId: null},
    );
  });
  test("already on the new id -> allow", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, storedDeviceId: "aid_abc123", requestedDeviceId: "aid_abc123", legacyDeviceId: "TP1A.220624.014"}),
      {action: "allow", deviceId: "aid_abc123"},
    );
  });
  test("an aid_ binding is never moved by a legacy id", () => {
    const r = decideDeviceBinding({...base, storedDeviceId: "aid_other", requestedDeviceId: "aid_abc123", legacyDeviceId: "aid_other"});
    assert.equal(r.action, "mismatch");
  });
  test("a different legacy id is a mismatch", () => {
    const r = decideDeviceBinding({...base, storedDeviceId: "TP1A.220624.014", requestedDeviceId: "aid_abc123", legacyDeviceId: "UP1A.231005.007"});
    assert.equal(r.action, "mismatch");
  });
  test("the new id must be an aid_ id to move a binding", () => {
    const r = decideDeviceBinding({...base, storedDeviceId: "TP1A.220624.014", requestedDeviceId: "uuid_x", legacyDeviceId: "TP1A.220624.014"});
    assert.equal(r.action, "mismatch");
  });
  test("no legacy id keeps the old behaviour", () => {
    assert.equal(decideDeviceBinding({...base, storedDeviceId: "TP1A.220624.014", requestedDeviceId: "aid_abc123"}).action, "mismatch");
    assert.equal(decideDeviceBinding({...base, storedDeviceId: "", requestedDeviceId: "aid_abc123"}).action, "bind");
  });
});

// TAS-409: an iOS IDFV binding moves once to the Keychain id (ikc_<IDFV>).
describe("decideDeviceBinding on iOS (ikc_)", () => {
  const IDFV = "6F1C2D3E-4A5B-4C6D-8E9F-0A1B2C3D4E5F";
  const NEW_IDFV = "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE";
  const IKC = `ikc_${IDFV}`;

  test("IDFV binding + same IDFV as legacy -> moved to the ikc_ id", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, storedDeviceId: IDFV, requestedDeviceId: IKC, legacyDeviceId: IDFV}),
      {action: "bind", deviceId: IKC, consumeRequestId: null},
    );
  });
  test("IDFV binding + ikc_ made from it on an earlier install -> moved", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, storedDeviceId: IDFV, requestedDeviceId: IKC, legacyDeviceId: NEW_IDFV}),
      {action: "bind", deviceId: IKC, consumeRequestId: null},
    );
  });
  test("after a reinstall the ikc_ id still matches (new IDFV as legacy)", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, storedDeviceId: IKC, requestedDeviceId: IKC, legacyDeviceId: NEW_IDFV}),
      {action: "allow", deviceId: IKC},
    );
  });
  test("an ikc_ binding is never moved to another ikc_ id", () => {
    const r = decideDeviceBinding({...base, storedDeviceId: IKC, requestedDeviceId: `ikc_${NEW_IDFV}`, legacyDeviceId: IKC});
    assert.equal(r.action, "mismatch");
  });
  test("aid_, uuid_ and Build.ID bindings are never moved to ikc_", () => {
    for (const stored of ["aid_abc123", "uuid_" + IDFV, "TP1A.220624.014"]) {
      const r = decideDeviceBinding({...base, storedDeviceId: stored, requestedDeviceId: `ikc_${stored}`, legacyDeviceId: stored});
      assert.equal(r.action, "mismatch", stored);
    }
  });
  test("a different or empty legacy IDFV is a mismatch", () => {
    assert.equal(decideDeviceBinding({...base, storedDeviceId: IDFV, requestedDeviceId: `ikc_${NEW_IDFV}`, legacyDeviceId: NEW_IDFV}).action, "mismatch");
    assert.equal(decideDeviceBinding({...base, storedDeviceId: IDFV, requestedDeviceId: `ikc_${NEW_IDFV}`}).action, "mismatch");
  });
  test("old build (IDFV only) on the same install of an ikc_ binding -> allow, binding kept", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, storedDeviceId: IKC, requestedDeviceId: IDFV}),
      {action: "allow", deviceId: IKC},
    );
  });
  test("old build after a reinstall (new IDFV) on an ikc_ binding -> mismatch", () => {
    assert.equal(decideDeviceBinding({...base, storedDeviceId: IKC, requestedDeviceId: NEW_IDFV}).action, "mismatch");
  });
  test("an approved unbind request still rebinds to a new ikc_ id", () => {
    assert.deepEqual(
      decideDeviceBinding({...base, approvedRequestId: "req1", storedDeviceId: IKC, requestedDeviceId: `ikc_${NEW_IDFV}`}),
      {action: "bind", deviceId: `ikc_${NEW_IDFV}`, consumeRequestId: "req1"},
    );
  });
});
