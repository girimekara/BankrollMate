# BankrollMate: Poker Bankroll

Poker bankroll / session tracker for iOS. Log cash-game and
tournament sessions, run a live session timer with rebuys, and see
total profit, bankroll graph, hourly rate, and win rate.

**Record-keeping only:** no real-money play, no odds, no strategy
advice. Fully offline, no account; records live on the device.

Built as an improved alternative to the neglected Poker Income
Bankroll Tracker (last updated 2018-03-03): it launches on current
iOS, records are saved automatically after every change and never
depend on a server, long notes are fully readable, and **CSV
export/import is free** so your data is never locked in.

## Features

- Session logging: date, game (NLH / PLO / Limit / custom), stakes,
  buy-in, rebuys, cash-out, duration or start/end, location
  (saved list + custom), long notes; tournament mode with prize
  and finishing place
- Live session timer: start / pause / resume / finish, add rebuys;
  in-progress session persists and is restored after app restart
- Dashboard: total profit, cumulative bankroll graph (Swift
  Charts), hourly rate, win rate, session count / hours,
  best / worst session
- History with search, detail (notes in full), edit / delete
- CSV export (free, share sheet) and tolerant CSV import
  (bad rows skipped and counted)
- Selectable currency; amounts stored as integer minor units
  (no floating-point drift in totals)
- English / Japanese UI with in-app language switching

## Free / Pro

Free: session logging, live timer, dashboard, graph, full history
with search, CSV export/import.
Pro ($9.99 one-time, no subscription): multiple bankrolls,
breakdowns by game / stakes / location, advanced history filters.
Product ID: `com.bankrollmate.pro.unlock` (register in App Store
Connect; `BankrollMate.storekit` covers local testing).

## Build

SwiftUI, iOS 17+. Open `BankrollMate.xcodeproj` in Xcode, or use
the Codemagic workflow in `codemagic.yaml` (unsigned simulator
build check). The provisional app icon is restored from
`ci/AppIcon-1024.png.b64` in CI if the PNG is missing.

Bundle ID: `com.bankrollmate.app`. Display name:
"BankrollMate: Poker Bankroll" (provisional name, US prefix check
2026-12-17).

Spec: `~/workspace/research_notes/app-clone-candidates/bankrollmate-spec.md`
