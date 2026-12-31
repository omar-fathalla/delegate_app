// TAS-1187: the branch map picture for the photo stamp (pure part).
const test = require("node:test");
const assert = require("node:assert/strict");
const {geoapifyUrl, isMapPicture, mapSpotOf, parseStampMapRequest} = require("../lib/branch_stamp_map_logic");

function png(width, height, size = 400) {
  const b = Buffer.alloc(size);
  Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]).copy(b);
  b.writeUInt32BE(width, 16);
  b.writeUInt32BE(height, 20);
  return b;
}

test("the request needs two plain document ids", () => {
  assert.deepEqual(parseStampMapRequest({organizationId: " o1 ", branchId: "b1"}), {organizationId: "o1", branchId: "b1"});
  for (const bad of [null, {}, {organizationId: "o1"}, {organizationId: "o1", branchId: ""},
    {organizationId: "o1", branchId: "a/b"}, {organizationId: "..", branchId: "b"}, {organizationId: 1, branchId: "b"}]) {
    assert.equal(parseStampMapRequest(bad), null);
  }
});

test("close branches share one picture; no position means none", () => {
  const a = mapSpotOf({location: {latitude: 30.04442, longitude: 31.235712}});
  assert.deepEqual(a, {latitude: 30.0445, longitude: 31.2355, path: "branch_stamp_maps/z16_30.0445_31.2355.png"});
  assert.deepEqual(mapSpotOf({location: {latitude: 30.0446, longitude: 31.2356}}), a);
  for (const none of [undefined, {}, {location: {latitude: 0, longitude: 0}}, {location: {latitude: "30", longitude: 31}}]) {
    assert.equal(mapSpotOf(none), null);
  }
});

test("the provider is asked for the branch's rounded place", () => {
  const u = new URL(geoapifyUrl(mapSpotOf({location: {latitude: 30.04442, longitude: 31.235712}}), "fakekey"));
  assert.equal(u.origin, "https://maps.geoapify.com");
  assert.equal(u.searchParams.get("center"), "lonlat:31.2355,30.0445");
  assert.equal(u.searchParams.get("width"), "480");
  assert.equal(u.searchParams.get("height"), "500");
  assert.equal(u.searchParams.get("apiKey"), "fakekey");
});

test("only a PNG of the asked size is kept", () => {
  assert.equal(isMapPicture(png(480, 500)), true);
  assert.equal(isMapPicture(png(480, 480)), false);
  assert.equal(isMapPicture(Buffer.from("{\"error\":\"over the limit, try later\"}")), false);
  assert.equal(isMapPicture(png(480, 500, 3 * 1024 * 1024)), false);
});
