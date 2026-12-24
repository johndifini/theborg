---
name: patient-portal-reads-in-chrome
description: "When reading a patient portal (MyChart) in Chrome: check whose record is open, list every result instead of searching for expected ones, and read notes from the shadow root, because get_page_text and find return only part of the page."
---
# Reading a patient portal (MyChart) in Chrome

This file is public. Keep people, institutions and results out of it.

- Check whose record is showing first. An account with proxy access can open on
  either record ("You're viewing …" on Home, or the header). Switch to the right
  one, and tell the user you did.
- List every result, not the ones you expect. `find` returns only the 20
  closest matches and has missed a new result this way. Read the whole list with
  `javascript_tool` (the inner text of every `main a`, filtered by date) and go
  through each item.
- The page script cannot return hrefs (`[BLOCKED: Cookie/query string data]`).
  Open a result with
  `[...document.querySelectorAll('main a')].find(a => a.innerText.includes('<name>')).click()`,
  wait about 3 s, then read it.
- Long notes render inside a shadow root, so `get_page_text` shows only the
  header. Read the text from the `div` whose `shadowRoot` has the most text,
  joining `innerText` across `shadowRoot.children`. Save it in a `window.`
  variable and read it in slices.
- A connection drop mid-batch is safe to retry when the batch only reads.
  Take a screenshot first if it clicked anything.
- Opening a result clears its "New" flag in the user's portal. Say so.
- Do not guess when a result posted. Compare its "Collected on" time with the
  time you started reading, converting time zones, before saying it was not
  there yet.
