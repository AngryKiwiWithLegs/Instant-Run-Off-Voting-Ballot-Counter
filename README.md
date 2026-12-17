# Instant Run-Off Ballot Counter

An iPhone app for counting ranked-choice (instant-runoff) votes by hand: add the candidates, enter each paper ballot by tapping names in order, then see the winner and every round of the count.

一个用来手工统计排序复选制（即时决选）选票的 iPhone App：先加候选人，再按顺序点名字录入每张纸质选票，最后看胜者和每一轮的计票过程。

## Features

- **Round-by-round results.** Each round shows every candidate's votes, how many are needed to win, who is eliminated, and where the eliminated candidate's ballots went (for example `Bob +2, Carol +1; 1 ballot had no next choice and stops counting`).
- **Fixed tie rule, stated in the result.** When several candidates are tied for fewest votes, earlier rounds are compared, most recent first, and whoever had fewer votes there is eliminated. If they were level in every round, the one added to the candidate list later is eliminated. The round says which rule decided it. The same ballots always give the same result.
- **No round limit.** Counting continues until someone has more than half of the ballots still counting, or one candidate is left.
- **Saved on the device.** Candidates and ballots are kept between launches (a JSON file in the app's Application Support folder). Nothing leaves the phone.
- **Review, edit and delete ballots.** Open the ballot list to change a ballot's ranking or delete it. Removing a candidate or clearing all ballots asks first.
- **English and Chinese.** The interface follows the device's preferred language.

## How counting works

1. Every ballot counts for its highest-ranked candidate still in the race.
2. If a candidate has more than half of the ballots that are counting, they win.
3. Otherwise the candidate with the fewest votes is eliminated (tie rule above), and their ballots move to the next candidate still in the race. A ballot with no such candidate is *exhausted* and stops counting.
4. Repeat.

## Project layout

| File | What it does |
| --- | --- |
| `IRVEngine.swift` | The counting rules. Foundation only, no UI. |
| `ElectionStore.swift` | Candidates and ballots, saved to disk after each change. |
| `Localization.swift` | `tr("中文", "English")` and small text helpers. |
| `ContentView.swift` | All screens: main, ballot entry, ballot list, results. |

## Building and testing

Open `Instant Run-Off Ballot Counter.xcodeproj` in Xcode 16 or later (iOS 18.2+). Unit tests use Swift Testing and cover the counting rules, tie-breaks, transfers, saving and editing. GitHub Actions builds the app and runs the unit tests on every push.

## Changelog

- **1.1** — Fixed tie rule shown in results; no round limit; vote transfers each round; ballots saved on the device; review, edit and delete ballots; confirmation before removing a candidate or clearing ballots; duplicate candidate names rejected; Chinese interface.
- **1.0** — First version.
