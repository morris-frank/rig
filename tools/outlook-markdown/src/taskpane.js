// Office glue: read the open message, render Markdown, copy it.
import { mailToMarkdown } from "./markdown.js";

const $ = (id) => document.getElementById(id);

function bodyHtml(item) {
  return new Promise((resolve, reject) => {
    item.body.getAsync(Office.CoercionType.Html, (r) =>
      r.status === Office.AsyncResultStatus.Succeeded ? resolve(r.value) : reject(r.error),
    );
  });
}

async function copy(text) {
  try {
    await navigator.clipboard.writeText(text);
  } catch {
    // Some Outlook hosts deny the async clipboard to the add-in iframe; the selection route still works there.
    const area = $("markdown");
    area.select();
    if (!document.execCommand("copy")) throw new Error("clipboard unavailable");
  }
}

function status(text) {
  $("status").textContent = text;
}

async function render() {
  const item = Office.context.mailbox.item;
  if (!item) return status("Select a message.");
  status("Reading…");
  try {
    const markdown = mailToMarkdown({
      subject: item.subject,
      from: item.from,
      to: item.to,
      cc: item.cc,
      date: item.dateTimeCreated,
      html: await bodyHtml(item),
      attachments: item.attachments,
    });
    $("markdown").value = markdown;
    // Opening the pane is a click, but hosts differ in whether that counts as a gesture here.
    await copy(markdown)
      .then(() => status("Copied to clipboard."))
      .catch(() => status("Ready. Press Copy."));
  } catch (e) {
    status(`Could not read the message: ${e.message}`);
  }
}

Office.onReady(() => {
  $("copy").addEventListener("click", () =>
    copy($("markdown").value)
      .then(() => status("Copied to clipboard."))
      .catch((e) => status(`Copy failed: ${e.message}`)),
  );
  // A pinned pane stays open while the user clicks through mails (Mailbox 1.5+).
  if (Office.context.requirements.isSetSupported("Mailbox", "1.5")) {
    Office.context.mailbox.addHandlerAsync(Office.EventType.ItemChanged, render);
  }
  render();
});
