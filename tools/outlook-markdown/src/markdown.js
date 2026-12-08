// Pure conversion from the fields Office.js gives us to one Markdown document.
// Kept free of Office globals so it runs under `node --test`.
import TurndownService from "turndown";

const turndown = new TurndownService({
  headingStyle: "atx",
  codeBlockStyle: "fenced",
  bulletListMarker: "-",
  emDelimiter: "_",
});
// Mail HTML carries its own <head> and inline <style> blocks; their text is never content.
turndown.remove(["head", "style", "script", "title", "meta"]);

export function address(a) {
  if (!a) return "";
  const name = a.displayName?.trim();
  const email = a.emailAddress?.trim();
  if (name && email && name !== email) return `${name} <${email}>`;
  return email || name || "";
}

const pad = (n) => String(n).padStart(2, "0");

// Local wall-clock time, minutes precision: what the reader saw in Outlook.
export function formatDate(d) {
  if (!(d instanceof Date) || Number.isNaN(d.getTime())) return "";
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function kb(bytes) {
  return bytes >= 1024 * 1024
    ? `${(bytes / 1024 / 1024).toFixed(1)} MB`
    : `${Math.ceil(bytes / 1024)} KB`;
}

export function mailToMarkdown({
  subject,
  from,
  to = [],
  cc = [],
  date,
  html = "",
  attachments = [],
}) {
  const header = [
    ["From", address(from)],
    ["To", to.map(address).join(", ")],
    ["Cc", cc.map(address).join(", ")],
    ["Date", formatDate(date)],
  ]
    .filter(([, value]) => value)
    .map(([key, value]) => `- **${key}:** ${value}`);

  const body = turndown
    .turndown(html)
    .replace(/ /g, " ")
    .replace(/\n{3,}/g, "\n\n")
    .trim();

  const parts = [`# ${subject?.trim() || "(no subject)"}`, header.join("\n"), body];

  // Inline attachments are the body's images; only real files are worth listing.
  const files = attachments.filter((a) => !a.isInline);
  if (files.length) {
    parts.push(`## Attachments\n\n${files.map((a) => `- ${a.name} (${kb(a.size)})`).join("\n")}`);
  }
  return `${parts.filter(Boolean).join("\n\n")}\n`;
}
