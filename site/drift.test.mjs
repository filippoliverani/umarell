import { test } from "node:test";
import assert from "node:assert/strict";
import { missing } from "./drift.mjs";

test("every fact is in the README", () => {
  const facts = {
    packages: { work: "Add the mod at https://example.com/acme/shop/tree/main/work" },
    requirements: [["An agent CLI signed in", "Claude Code by default"]],
  };
  const readme = [
    "```",
    "Add the mod at https://example.com/acme/shop/tree/main/work",
    "```",
    "- An agent CLI signed in for the review: Claude Code by default, or another one",
  ].join("\n");

  assert.deepEqual(missing(readme, facts), []);
});

test("a lost line is named even when a longer line contains it", () => {
  const facts = {
    packages: {
      work: "Add the mod at https://example.com/acme/shop/tree/main/work",
      worktrees: "Add the mod at https://example.com/acme/shop/tree/main/worktrees",
    },
    requirements: [["`node` 22.15 or later"]],
  };
  const readme = [
    "Add the mod at https://example.com/acme/shop/tree/main/worktrees",
    "- For the plugins: `node` 24 or later",
  ].join("\n");

  assert.deepEqual(missing(readme, facts), [
    "Add the mod at https://example.com/acme/shop/tree/main/work",
    "`node` 22.15 or later",
  ]);
});
