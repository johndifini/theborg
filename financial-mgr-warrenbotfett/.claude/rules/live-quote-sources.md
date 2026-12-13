---
name: live-quote-sources
description: "When pricing several tickers live: Yahoo's chart API rate-limits a basket ('Edge: Too Many Requests'); read the Trade Orders sheet's Price Ref column first and cross-check on stockanalysis.com."
---
# Live quotes: sheet first, stockanalysis.com second, Yahoo last

On 2026-11-30 Yahoo's chart API (`query1` and `query2`) answered a
25-symbol loop with `Edge: Too Many Requests`, even with 3 s pauses, and
Stooq's CSV endpoint returned "page does not exist". For a live price:

- Read the Trade Orders sheet's Price Ref column (`GOOGLEFINANCE`, about
  20 minutes delayed).
- Cross-check with `.bin/fetch-page-text.sh
  https://stockanalysis.com/stocks/<ticker>/` (or `/etf/`): the lines after
  "Real-Time Price" give price, change and previous close.
- Use Yahoo only for a few symbols, a few seconds apart. On "Too Many
  Requests", stop rather than retry.
