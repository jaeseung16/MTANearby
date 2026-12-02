# 2026-12-02: Step 0 cleanup (C1, C2, C3, G6)

Step 0 of `docs/plans/favorites-and-app-intents.md`. One commit per item. C3 is logged in
`2026-12-02-claude-md.md`.

## Fix: CRLF rows in the bundled GTFS files

- Found while writing the replacement test for C1. `stops.txt` and `routes.txt` end rows with
  CRLF, and `CSVDecoder` used `\n` only. The last column kept a trailing `\r`, so
  `MTAStop.parentStation` was `"101\r"`, not `"101"`.
- Nothing reads `parentStation` today, but Step 1 (station → routes) and Step 2 (favorites) will.
- `ViewModel.read(from:type:)` now sets `delimiters.row = .standard` (`\n` or `\r\n`).
- Separate commit, before C1, so the new test passes at every commit.
