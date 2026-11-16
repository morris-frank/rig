---
name: send
description: Finish the task, write the result up as a vault note, and send it to me on Telegram with telegram-send as a short summary plus a cappy audio explainer or a Typst PDF. Only when invoked as /send.
disable-model-invocation: true
---

I'm away and can't answer questions. Never ask; pick a sensible default, record it in the note, and carry on.

1. Finish the task first.
2. Write the result up as a note in the vault, private or team depending on the content (the `obsidian-note` skill decides where and how).
3. Send it to me on Telegram with the `telegram-send` CLI: a short text summary (`telegram-send --markdown "…"`) plus one attachment:
   - **Audio (default):** narrate the note with `cappy speech narrate <note>` as a podcast-style explainer, keep the audio in the vault inbox, and send it with `telegram-send --audio <file>`.
   - **PDF instead**, if the content depends on tables, figures, commands or links, or if I wrote "pdf": render the note via Typst (the `soilytix-document` skill), send it with `telegram-send <file.pdf>`, and don't file the PDF in the vault.

If there's nothing worth a note, just send the text summary. If a send fails, say so in the final reply; never claim it was delivered.
