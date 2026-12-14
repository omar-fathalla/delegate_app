const test = require("node:test");
const assert = require("node:assert/strict");
const L = require("../lib/photo_permission_notify_logic");

test("notifies company admin/supervisor of the delegate company", () => {
  const users = [
    {id: "supA", role: "admin", companyUID: "coA"},
    {id: "supHyphen", role: "company-admin", companyUID: "coA"},
    {id: "supB", role: "admin", companyUID: "coB"},
    {id: "hr", role: "hr", companyUID: "coA"},
  ];
  assert.deepEqual(L.photoPermissionNotifyUserIds(users, "coA", "o1").sort(), ["supA", "supHyphen"]);
});

test("notifies org-admins of the delegate org and skips other orgs", () => {
  const users = [
    {id: "oaSame", role: "organization-admin", companyUID: "coB", organizationUID: "o1"},
    {id: "oaIds", role: "organizationAdmin", organizationUIDs: ["o2", "o1"]},
    {id: "oaOther", role: "organization-admin", organizationUID: "o2"},
  ];
  assert.deepEqual(L.photoPermissionNotifyUserIds(users, "coA", "o1").sort(), ["oaIds", "oaSame"]);
});

test("notifies marketing-promotion of the same company and global approvers", () => {
  const users = [
    {id: "mpA", role: "marketingPromotion", companyUID: "coA"},
    {id: "mpB", role: "marketing-promotion", companyUID: "coB"},
    {id: "sa", role: "superAdmin"},
    {id: "tech", role: "technicalSupport"},
    {id: "acc", role: "accountant", companyUID: "coA"},
  ];
  assert.deepEqual(
    L.photoPermissionNotifyUserIds(users, "coA", "o1").sort(),
    ["mpA", "sa", "tech"],
  );
});

test("org-wide marketing-promotion (no companyUID) is notified for its org only (TAS-270)", () => {
  const users = [
    {id: "mpOrg", role: "marketing_promotion", organizationUID: "o1"},
    {id: "mpOrgCompanyEmpty", role: "marketingPromotion", companyUID: "", organizationUID: "o1"},
    {id: "mpOtherOrg", role: "marketing_promotion", organizationUID: "o2"},
    {id: "mpOtherCo", role: "marketing_promotion", companyUID: "coB", organizationUID: "o1"},
  ];
  assert.deepEqual(
    L.photoPermissionNotifyUserIds(users, "coA", "o1").sort(),
    ["mpOrg", "mpOrgCompanyEmpty"],
  );
});

test("empty company yields no company-scoped recipients; global approvers still notify", () => {
  const users = [
    {id: "supA", role: "admin", companyUID: "coA"},
    {id: "sa", role: "super-admin"},
  ];
  assert.deepEqual(L.photoPermissionNotifyUserIds(users, "", "o1"), ["sa"]);
});

// TAS-910: a review notification never goes to a broadcast delegateUid.
test("photoReviewNotifyTarget refuses broadcast forms only", () => {
  for (const ok of ["d1", "AbC_9-x", "legacy.id+1", "x".repeat(129)]) {
    assert.equal(L.photoReviewNotifyTarget(ok), ok);
  }
  for (const bad of ["all", "delegates", "supervisor_co1", "phone_01000000000", "company_co1",
    "delegates_co1", "role_super_admin", "hr", "organizationAdmin", "admin", "", " d1", "a/b",
    null, undefined, 5, {id: "d1"}]) {
    assert.equal(L.photoReviewNotifyTarget(bad), null, String(bad));
  }
});
