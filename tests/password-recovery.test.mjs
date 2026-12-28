import test from "node:test";
import assert from "node:assert/strict";
import { resetPassword } from "../src/password-recovery.mjs";

const good = { tokenHash: "abc_123-x", password: "p".repeat(12), confirmation: "p".repeat(12) };
function fakeAuth({ verify = null, update = null } = {}) {
  const calls = [];
  return { calls,
    verifyOtp: async input => { calls.push(["verify", input.type]); return { error: verify }; },
    updateUser: async () => { calls.push(["update"]); return { error: update }; },
    signOut: async input => { calls.push(["signOut", input.scope]); return { error: null }; },
  };
}
test("invalid input never consumes the single-use token", async () => {
  for (const [override, result] of [[{ tokenHash: "" }, "link"], [{ tokenHash: "a b" }, "link"],
    [{ password: "short", confirmation: "short" }, "weak"], [{ confirmation: "q".repeat(12) }, "mismatch"]]) {
    const auth = fakeAuth();
    assert.equal(await resetPassword(auth, { ...good, ...override }), result);
    assert.deepEqual(auth.calls, []);
  }
});
test("an expired link never updates the password", async () => {
  const auth = fakeAuth({ verify: new Error("expired") });
  assert.equal(await resetPassword(auth, good), "link");
  assert.deepEqual(auth.calls, [["verify", "recovery"]]);
});
test("success revokes every session", async () => {
  const auth = fakeAuth();
  assert.equal(await resetPassword(auth, good), "updated");
  assert.deepEqual(auth.calls, [["verify", "recovery"], ["update"], ["signOut", "global"]]);
});
test("a rejected password does not leave the recovery session open", async () => {
  const auth = fakeAuth({ update: new Error("same password") });
  assert.equal(await resetPassword(auth, good), "rejected");
  assert.deepEqual(auth.calls.at(-1), ["signOut", "local"]);
});
