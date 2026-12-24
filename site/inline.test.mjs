import { test } from "node:test";
import assert from "node:assert/strict";
import { html } from "./inline.mjs";

test("a link whose label is a code span renders as a link around code", () => {
  assert.equal(
    html("`git`, [`gh`](https://cli.github.com) (logged in) and `wt` (worktrunk)"),
    '<code>git</code>, <a href="https://cli.github.com"><code>gh</code></a> (logged in) and <code>wt</code> (worktrunk)',
  );
});

test("characters HTML reads as markup are escaped", () => {
  assert.equal(html("a < b & c"), "a &lt; b &amp; c");
});
