const test = require("node:test");
const assert = require("node:assert/strict");
const {needsPrintFlag} = require("../lib/delegate_print_flag_logic");
const {setPrintFlagIfMissing} = require("../lib/stamp_delegate_source");

test("TAS-1158: the flag is needed only when a doc becomes active without it", () => {
  assert.equal(needsPrintFlag(undefined, {status: "active"}), true); // created active (super-admin)
  assert.equal(needsPrintFlag({status: "pending"}, {status: "active"}), true); // two-step approval
  for (const [before, after] of [
    [{status: "active"}, {status: "active"}], // an old active doc, any later write
    [undefined, {status: "pending"}],
    [{status: "pending"}, {status: "active", isPrinted: false}],
    [{status: "inactive"}, {status: "active", isPrinted: true}],
    [{status: "active"}, undefined],
  ]) {
    assert.equal(needsPrintFlag(before, after), false, JSON.stringify([before, after]));
  }
});

test("TAS-1158: the transaction reads the live doc, so true is never overwritten", async () => {
  const run = async (live) => {
    const writes = [];
    const db = {runTransaction: (fn) => fn({
      get: async () => ({data: () => live}),
      update: (_ref, d) => writes.push(d),
    })};
    return [await setPrintFlagIfMissing(db, {}), writes];
  };
  assert.deepEqual(await run({status: "active"}), [true, [{isPrinted: false}]]);
  assert.deepEqual(await run({status: "active", isPrinted: true}), [false, []]);
  assert.deepEqual(await run({status: "active", isPrinted: false}), [false, []]);
  assert.deepEqual(await run({status: "inactive"}), [false, []]);
  assert.deepEqual(await run(undefined), [false, []]);
});
