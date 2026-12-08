import assert from "node:assert/strict";
import { test } from "node:test";
import { mailToMarkdown } from "../src/markdown.js";

test("renders headers, body and real attachments as one Markdown document", () => {
  const md = mailToMarkdown({
    subject: "Trial results",
    from: { displayName: "Ana Ruiz", emailAddress: "ana@example.com" },
    to: [{ displayName: "b@example.com", emailAddress: "b@example.com" }],
    cc: [],
    date: new Date("2026-12-04T09:05:00Z"),
    html: `<html><head><style>p{color:red}</style></head><body>
      <p>Hi <b>team</b>,</p><ul><li>one</li><li>two</li></ul>
      <p>See <a href="https://example.com">the report</a>.</p></body></html>`,
    attachments: [
      { name: "logo.png", size: 2048, isInline: true },
      { name: "results.pdf", size: 1572864, isInline: false },
    ],
  });
  assert.equal(
    md,
    `# Trial results

- **From:** Ana Ruiz <ana@example.com>
- **To:** b@example.com
- **Date:** 2026-12-04 09:05

Hi **team**,

-   one
-   two

See [the report](https://example.com).

## Attachments

- results.pdf (1.5 MB)
`,
  );
});

test("an empty subject still yields a title", () => {
  assert.match(mailToMarkdown({ subject: "  ", html: "<p>x</p>" }), /^# \(no subject\)\n/);
});
