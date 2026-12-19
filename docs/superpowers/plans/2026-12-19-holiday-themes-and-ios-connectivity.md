# Holiday Themes Round 2 and iOS Connectivity Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close GitHub issues #90, #92, #94, #95 and #96: add more holiday themes (fixed-date ones and Diwali), finish the iOS side of holiday themes, show cached matrix state while the iOS app reconnects, and detect missing Wi-Fi or Local Network permission before the app contacts the matrix.

**Architecture:** Holiday themes are data-driven. `docs/holidays.json` is the source of truth, with byte-identical copies in the web frontend and in MatrixKit. Two engines read it: `hdmi-matrix-ui/frontend/holidays.js` and `ios-app/MatrixKit/Sources/MatrixKit/Holidays.swift`. Both run the shared cases in that file. New holidays are mostly data. Diwali needs one new rule type (`table`) and one new overlap rule, added to both engines at once. The iOS work puts its testable logic in MatrixKit: a `ConnectionTracker` state machine, `NetworkIssue` classification and `MatrixStateCache`. Those run under `swift test`. The app target only wires them in, and XCUITests cover the wiring.

**Tech Stack:** Plain JavaScript run with `node --test` (no dependencies). Swift 5.10 / SwiftUI (iOS 17+, built with Xcode 26+), the `Network` framework (`NWPathMonitor`), XCTest and XCUITest.

**Spec:** GitHub issues [#90](https://github.com/scotchnhand/hdmi-matrix-control/issues/90), [#92](https://github.com/scotchnhand/hdmi-matrix-control/issues/92), [#94](https://github.com/scotchnhand/hdmi-matrix-control/issues/94), [#95](https://github.com/scotchnhand/hdmi-matrix-control/issues/95) and [#96](https://github.com/scotchnhand/hdmi-matrix-control/issues/96). Also read [#89](https://github.com/scotchnhand/hdmi-matrix-control/issues/89), because #90, #92 and #94 require its status-color check. Read `docs/HOLIDAY_THEMES.md` (the shipped format) and `AGENTS.md`.

### How the issues map onto what is already shipped

PR #105 (v1.6.0) shipped the holiday engine after these issues were written. It changed some of their assumptions, and this plan follows the shipped code wherever the two disagree:

- **#90:** Valentine's Day already ships, with a Feb 8–14 window. This plan adds the other three holidays using the issue's exact windows and leaves Valentine's as it is.
- **#92:** The issue says the overlap rule is "inside a holiday's own days wins". The shipped rule is "earlier catalog entry wins". Task 3 adds a narrow version of the issue's rule: a holiday's own day beats another holiday's window.
- **#94:** Settings, persistence, the Swift engine, fixture tests and the UI test all shipped in #105. These parts of #94 are superseded and dropped because the shipped catalog has no such holidays: the winter blend, the per-winter-holiday toggles, and the Hebrew, Chinese and Islamic calendar rules. Task 5 does the remaining work: the status-color check (Task 1), guide screenshots and the roadmap.

### PR boundaries (trunk-based, each branch from `main`, Conventional-Commit PR titles)

| PR | Tasks | Branch | Title |
| --- | --- | --- | --- |
| 1 | 1–2 | `feat/holiday-fixed-dates` | `feat(themes): add St. Patrick's, Canada Day and Independence Day themes` |
| 2 | 3–4 | `feat/holiday-diwali` | `feat(themes): add Diwali theme from a date table` |
| 3 | 5 | `docs/ios-holiday-guide` | `docs(ios): document holiday themes in the iOS guide` |
| 4 | 6–7 | `feat/ios-network-check` | `feat(ios): detect missing Wi-Fi before contacting the matrix` |
| 5 | 8–9 | `feat/ios-cached-state` | `feat(ios): show last known state while reconnecting` |

PRs 1→2 and 4→5 must merge in order. PR 3 is independent.

## Global Constraints

- `docs/holidays.json` is the source of truth. After every edit, copy it over both shipped copies with `cp docs/holidays.json hdmi-matrix-ui/frontend/holidays.json` and `cp docs/holidays.json ios-app/MatrixKit/Sources/MatrixKit/Resources/holidays.json`. The tests fail if the three files drift.
- Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js` and `(cd ios-app/MatrixKit && swift test)` after any change to `holidays.json` or the engines.
- Themes override palette tokens only (`accent`, `accent-text`, `bg`, `glow-a`, `glow-b`). They never change `--on`, `--danger`, surfaces, text, or the iOS output 1/output 2 colors.
- Window rule for the #90 holidays: a 14-day lead-in before the day, through the day itself (`"window": {"before": 14, "after": 0}`).
- Accent-to-status distance: plain RGB Euclidean distance of at least **50** between every palette accent and `--on` / `--danger` in the same color scheme (#89).
- Engine changes must land in both `holidays.js` and `Holidays.swift` in the same task, and the shared cases must pass on both.
- An unknown rule type is never active. Older clients that meet the new `table` rule must keep working.
- iOS code needs no new dependencies. MatrixKit stays `swift-tools-version: 5.10` with platforms `.iOS(.v17), .macOS(.v14)`.
- The matrix's embedded HTTP server is fragile. Never add requests: the network check must replace a request, not add one.
- Commits use Conventional Commits and end with the `Co-Authored-By:` trailer for the model doing the work (for example `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`). PR descriptions end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Update `docs/ROADMAP.md` in the same PR that closes an item. Include screenshots for visible UI changes.

## Review Focus

1. **Demo mode with no network** (iOS, #96). Demo mode never contacts a device, so a missing Wi-Fi or cellular-only path must not block it or show a network message. → Task 7, `testDemoModeIgnoresNetworkIssues`.
2. **A cached state from another host** (iOS, #95). The user switches host or toggles demo mode, then relaunches. They must see the blank connecting screen, never the other matrix's names, and the old file must be gone. → Task 8, `testKeyMismatchReturnsNilAndDeletesFile`, plus `MatrixStateCache.key` tests.
3. **Corrupt or old-format cache file** (iOS, #95). For example, a crash mid-write from an earlier build. Expected: no crash, the blank connecting screen, and the file removed. → Task 8, `testCorruptFileReturnsNilAndDeletesFile`.
4. **The connecting screen's explanation disappears behind cached state** (iOS, #95 with #96). Once the cache shows, the connecting screen and its `lastError` text no longer appear. The banner must still show the reason, such as "isn't on Wi-Fi". → Task 9, `testCachedStateShowsWhileReconnecting` asserts the banner. The banner shows `store.lastError`.
5. **The Diwali date table runs out** (#92). The theme must not silently vanish in a future year. → Task 4, `table-rule holidays have at least a year of dates left`.

---

### Task 1: Accent vs. status-color distance check (#89, required by #90, #92 and #94)

**Files:**
- Modify: `hdmi-matrix-ui/frontend-tests/holidays.test.js`
- Modify: `docs/holidays.json` (the `halloween` light `accent` only), then copy it to both shipped copies

**Interfaces:**
- Produces: the test `accents stay clear of the status colors`. Every later palette must pass it.

- [ ] **Step 1: Write the failing test.** Add it after `themes keep the contrast baseline` and reuse the existing `BASE`:

```js
// Plain RGB distance; under ~50 reads as the same color at a glance (#89).
const MIN_STATUS_DISTANCE = 50;

function rgbDistance(a, b) {
  const [x, y] = [parseInt(a.slice(1), 16), parseInt(b.slice(1), 16)];
  return Math.hypot(((x >> 16) & 255) - ((y >> 16) & 255), ((x >> 8) & 255) - ((y >> 8) & 255), (x & 255) - (y & 255));
}

test('accents stay clear of the status colors', () => {
  for (const holiday of catalog.holidays) {
    for (const scheme of ['dark', 'light']) {
      for (const status of ['--on', '--danger']) {
        const d = rgbDistance(holiday.palette[scheme].accent, BASE[scheme][status]);
        assert.ok(d >= MIN_STATUS_DISTANCE, `${holiday.id} ${scheme}: accent is ${d.toFixed(0)} from ${status}, needs ${MIN_STATUS_DISTANCE}`);
      }
    }
  }
});
```

- [ ] **Step 2: Run it and confirm it fails.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js`. Expected: FAIL with `halloween light: accent is 49 from --danger, needs 50`.
- [ ] **Step 3: Fix the palette.** In `docs/holidays.json`, change the `halloween` light `accent` from `#923a00` to `#8a3a00`. That is distance 55 from `--danger`, and darkening it only raises its contrast on light surfaces. Copy the file to both shipped copies.
- [ ] **Step 4: Run both suites and confirm they pass.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js` (all pass) and `(cd ios-app/MatrixKit && swift test)` (all pass, including `testBundledCatalogMatchesDocs`).
- [ ] **Step 5: Commit.** `test(themes): keep holiday accents clear of status colors`, staging the test and all three `holidays.json` files.

---

### Task 2: Fixed-date holidays (#90)

**Files:**
- Modify: `docs/holidays.json`, then copy it to both shipped copies
- Modify: `docs/HOLIDAY_THEMES.md` (the Holidays table)
- Modify: `docs/ROADMAP.md`

**Interfaces:**
- Consumes: Task 1's distance test.
- Produces: holiday ids `st-patricks`, `canada-day` and `independence-day`.

- [ ] **Step 1: Write the failing cases.** All edits go in `docs/holidays.json`, in `cases`.
  - Change the existing active case `{ "date": "2026-07-04", "region": "US", "expect": null }` to `"expect": "independence-day"`.
  - Append these to `active`:

```json
{ "date": "2027-03-02", "region": "US", "expect": null },
{ "date": "2027-03-03", "region": "GB", "expect": "st-patricks" },
{ "date": "2027-03-17", "region": "CA", "expect": "st-patricks" },
{ "date": "2027-03-18", "region": "US", "expect": null },

{ "date": "2027-06-16", "region": "CA", "expect": null },
{ "date": "2027-06-17", "region": "CA", "expect": "canada-day" },
{ "date": "2027-07-01", "region": "CA", "expect": "canada-day" },
{ "date": "2027-07-02", "region": "CA", "expect": null },
{ "date": "2027-07-01", "region": "GB", "expect": null },

{ "date": "2027-06-19", "region": "US", "expect": null },
{ "date": "2027-06-20", "region": "US", "expect": "independence-day" },
{ "date": "2027-07-01", "region": "US", "expect": "independence-day" },
{ "date": "2027-07-04", "region": "US", "expect": "independence-day" },
{ "date": "2027-07-05", "region": "US", "expect": null },
{ "date": "2027-07-04", "region": "CA", "expect": null },
{ "date": "2027-07-04", "region": "GB", "expect": null }
```

  - In `upcoming`, change both `2027-02-15` cases (`CA` and `US`) to `"expect": "st-patricks"`, then append:

```json
{ "date": "2027-03-18", "region": "US", "expect": "independence-day" },
{ "date": "2027-03-18", "region": "CA", "expect": "canada-day" },
{ "date": "2027-03-18", "region": "GB", "expect": "halloween" }
```

- [ ] **Step 2: Copy the file to both shipped copies and confirm the tests fail.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js`. Expected: FAIL in `active-holiday cases`, for example `2026-07-04 US`.
- [ ] **Step 3: Add the three entries to `holidays`, directly after `valentines`, in this order.** The palette values below already pass both the contrast test and Task 1's distance test (checked against the current `styles.css`):

```json
{
  "id": "st-patricks",
  "name": "St. Patrick's Day",
  "rule": { "type": "fixed", "month": 3, "day": 17 },
  "window": { "before": 14, "after": 0 },
  "palette": {
    "dark": { "accent": "#f2c94c", "accent-text": "#2a2000", "bg": "#07100b", "glow-a": "#1fae5b", "glow-b": "#f2c94c" },
    "light": { "accent": "#6b5400", "accent-text": "#ffffff", "bg": "#eef5ef", "glow-a": "#1fae5b", "glow-b": "#d4a017" }
  }
},
{
  "id": "canada-day",
  "name": "Canada Day",
  "regions": ["CA"],
  "rule": { "type": "fixed", "month": 7, "day": 1 },
  "window": { "before": 14, "after": 0 },
  "palette": {
    "dark": { "accent": "#f4f4f4", "accent-text": "#1a1a1a", "bg": "#100809", "glow-a": "#e3242b", "glow-b": "#ffffff" },
    "light": { "accent": "#3a3a3a", "accent-text": "#ffffff", "bg": "#f7eff0", "glow-a": "#e3242b", "glow-b": "#b0b0b0" }
  }
},
{
  "id": "independence-day",
  "name": "Independence Day",
  "regions": ["US"],
  "rule": { "type": "fixed", "month": 7, "day": 4 },
  "window": { "before": 14, "after": 0 },
  "palette": {
    "dark": { "accent": "#8fb8ff", "accent-text": "#0a1a3a", "bg": "#070a14", "glow-a": "#3c6fd8", "glow-b": "#e0313d" },
    "light": { "accent": "#1d3f8f", "accent-text": "#ffffff", "bg": "#eff2f8", "glow-a": "#3c6fd8", "glow-b": "#e0313d" }
  }
}
```

  Red and green stay in the glows. The accents are gold, white/graphite and blue, as #89 asks.
- [ ] **Step 4: Copy the file to both shipped copies, then run both suites and confirm they pass.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js` and `(cd ios-app/MatrixKit && swift test)`. Expected: all pass.
- [ ] **Step 5: Update the docs.**
  - In the Holidays table of `docs/HOLIDAY_THEMES.md`, add these rows: `St. Patrick's Day | March 17 | March 3–17`, `Canada Day (CA) | July 1 | June 17 – July 1`, and `Independence Day (US) | July 4 | June 20 – July 4`.
  - In `docs/ROADMAP.md`, add a `### Holiday themes` subsection under Done. Give it `[x] Opt-in holiday themes in the web and iOS apps (#88)` and `[x] St. Patrick's Day, Canada Day and Independence Day (#90)`.
- [ ] **Step 6: Check it in a browser.** Run the web app against the demo matrix (see `docs/DEVELOPMENT.md`). Under Advanced → Appearance, set Holiday themes to **Always**. The Theme menu must list "St. Patrick's Day", "Canada Day (CA)" and "Independence Day (US)", because it is filled from the catalog. Take one screenshot of a new theme for the PR.
- [ ] **Step 7: Commit.** `feat(themes): add St. Patrick's, Canada Day and Independence Day themes`.

---

### Task 3: Engine support for date tables and the "own day wins" rule (#92, part 1)

**Files:**
- Modify: `hdmi-matrix-ui/frontend/holidays.js`
- Modify: `ios-app/MatrixKit/Sources/MatrixKit/Holidays.swift`
- Test: `hdmi-matrix-ui/frontend-tests/holidays.test.js`
- Test: `ios-app/MatrixKit/Tests/MatrixKitTests/HolidayFixtureTests.swift`
- Modify: `docs/HOLIDAY_THEMES.md` (the rule types and the overlap paragraph)

**Interfaces:**
- Produces:
  - Rule `{"type": "table", "dates": ["YYYY-MM-DD", ...]}`. A table holiday falls in a year only if one of its `dates` is in that year. Entries that don't parse are ignored.
  - Swift: `Holiday.Rule.dates: [String]?`.
  - New overlap rule, in both engines: if any applicable holiday's occurrence is exactly today, the first such holiday (in catalog order) wins. Otherwise the first applicable holiday whose window contains today wins, which is today's rule.

- [ ] **Step 1: Write the failing JavaScript tests.** Add them to `holidays.test.js`:

```js
test('a table rule falls only on its listed dates', () => {
  const t = { holidays: [{ id: 't', rule: { type: 'table', dates: ['2026-11-08', '2027-10-29', 'not-a-date'] }, window: { before: 2, after: 1 } }] };
  const on = (iso) => { const h = themes.activeHoliday(t, themes.parseDate(iso), 'US'); return h ? h.id : null; };
  assert.equal(on('2026-11-05'), null);
  assert.equal(on('2026-11-06'), 't');
  assert.equal(on('2026-11-09'), 't');
  assert.equal(on('2026-11-10'), null);
  assert.equal(on('2027-10-29'), 't');
  assert.equal(on('2028-10-17'), null); // no entry for 2028
  const empty = { holidays: [{ id: 'e', rule: { type: 'table' }, window: { before: 0, after: 0 } }] };
  assert.equal(themes.activeHoliday(empty, { year: 2026, month: 11, day: 8 }, 'US'), null);
});

test("a holiday's own day beats another holiday's window", () => {
  const c = { holidays: [
    { id: 'a', rule: { type: 'fixed', month: 10, day: 29 }, window: { before: 7, after: 2 } },
    { id: 'b', rule: { type: 'fixed', month: 10, day: 31 }, window: { before: 10, after: 0 } },
  ] };
  const on = (d) => themes.activeHoliday(c, { year: 2027, month: 10, day: d }, 'US').id;
  assert.equal(on(21), 'b'); // only b's window
  assert.equal(on(22), 'a'); // both windows: earlier entry wins
  assert.equal(on(30), 'a');
  assert.equal(on(31), 'b'); // b's own day beats a's window
});
```

  Also extend `every holiday is well formed`:
  - Accept `'table'` in the rule-type list.
  - For a table rule, assert that `dates` is a non-empty array. Each entry must match `/^\d{4}-\d{2}-\d{2}$/` and round-trip through `Date.UTC`, which rejects dates like `2026-13-01`. The entries must be strictly ascending, with at most one per year.

- [ ] **Step 2: Write the failing Swift tests.** Add `testTableRuleFallsOnlyOnListedDates` and `testOwnDayBeatsAnotherHolidaysWindow` to `HolidayFixtureTests.swift`. Build each catalog from a JSON string, as `testUnknownOrCircularRulesNeverMatch` does, using the same holidays, dates and expected ids as Step 1. Add `"palette": {"dark": {}, "light": {}}` and `"name"` to each holiday so the catalog decodes.
- [ ] **Step 3: Run both suites and confirm the new tests fail.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js` and `(cd ios-app/MatrixKit && swift test --filter HolidayFixtureTests)`. Expected: both fail. A table rule is currently unknown (never active), and on day 31 the earlier entry `a` wins.
- [ ] **Step 4: Implement both engines.**
  - **JavaScript, `occurrence`:** add a `rule.type === 'table'` branch. It returns the `dayNumber` of the first entry in `rule.dates` whose `parseDate` succeeds, whose year equals `year`, and whose `dayNumber` round-trips to the same y/m/d. Otherwise it returns `null`.
  - **JavaScript, `activeHoliday`:** first loop over applicable holidays and return the first one where `occurrence(catalog, h, date.year) === dayNo`. Then keep the existing window loop.
  - **Swift, `occurrence`:** add `case "table"`. It parses `rule.dates` with `HolidayDate(iso:)` and checks the round-trip with `HolidayDate(dayNumber: d.dayNumber) == d`.
  - **Swift, `activeHoliday(onDay:year:region:)`:** add the same own-day pre-pass.
- [ ] **Step 5: Run both suites and confirm everything passes.** Expected: all pass, including every existing shared case. No shipped windows overlap, so the new rule changes no existing result.
- [ ] **Step 6: Update `docs/HOLIDAY_THEMES.md`.**
  - Add `{"type": "table", "dates": [...]}` to the `rule` row, with: "for dates no calendar rule covers. Record `source` and `as_of` next to `dates`."
  - Replace "Order matters: when two windows overlap, the earlier entry wins." with: "A holiday's own day always shows that holiday. Otherwise, when two windows overlap, the earlier entry wins."
- [ ] **Step 7: Commit.** `feat(themes): support date-table rules and own-day priority`.

---

### Task 4: Diwali (#92, part 2)

**Files:**
- Modify: `docs/holidays.json`, then copy it to both shipped copies
- Test: `hdmi-matrix-ui/frontend-tests/holidays.test.js`
- Modify: `docs/HOLIDAY_THEMES.md`, `docs/ROADMAP.md`

**Interfaces:**
- Consumes: Task 3's `table` rule and own-day rule.
- Produces: holiday id `diwali`.

- [ ] **Step 1: Write the failing expiry test.** Add it to `holidays.test.js`. It uses the real clock on purpose:

```js
test('table-rule holidays have at least a year of dates left', () => {
  for (const holiday of catalog.holidays.filter((h) => h.rule.type === 'table')) {
    const last = themes.parseDate(holiday.rule.dates.at(-1));
    const cutoff = new Date(last.year - 1, last.month - 1, last.day);
    assert.ok(new Date() < cutoff, `${holiday.id}: dates end ${holiday.rule.dates.at(-1)}; extend the table`);
  }
});
```

  It passes trivially until a table holiday exists. Add an assertion that `diwali` exists, so this step fails: `assert.ok(catalog.holidays.some((h) => h.id === 'diwali'))`.
- [ ] **Step 2: Write the failing shared cases.** In `docs/holidays.json`:
  - Change the existing active case `{ "date": "2026-11-01", "region": "US", "expect": null }` to `"diwali"`.
  - Append to `active`. Diwali 2026 is Nov 8 (after Halloween). Diwali 2027 is Oct 29 (on top of Halloween). 2028 sits next to Canadian Thanksgiving.

```json
{ "date": "2026-10-31", "region": "US", "expect": "halloween" },
{ "date": "2026-11-08", "region": "GB", "expect": "diwali" },
{ "date": "2026-11-10", "region": "CA", "expect": "diwali" },
{ "date": "2026-11-11", "region": "US", "expect": null },
{ "date": "2027-10-21", "region": "US", "expect": "halloween" },
{ "date": "2027-10-22", "region": "US", "expect": "diwali" },
{ "date": "2027-10-29", "region": "CA", "expect": "diwali" },
{ "date": "2027-10-30", "region": "US", "expect": "diwali" },
{ "date": "2027-10-31", "region": "US", "expect": "halloween" },
{ "date": "2027-11-01", "region": "US", "expect": null },
{ "date": "2028-10-09", "region": "CA", "expect": "thanksgiving-ca" },
{ "date": "2028-10-10", "region": "CA", "expect": "diwali" },
{ "date": "2028-10-19", "region": "US", "expect": "diwali" },
{ "date": "2028-10-20", "region": "US", "expect": null }
```

  - Append to `upcoming`: `{ "date": "2028-10-01", "region": "US", "expect": "diwali" }`.
- [ ] **Step 3: Copy the file and run the tests to confirm they fail.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js`. Expected: FAIL (`diwali` missing; `2026-11-01 US`).
- [ ] **Step 4: Add the entry to `holidays`, between `thanksgiving-ca` and `halloween`.** It must come before Halloween so that Diwali's festival days win the overlap.
  - The table holds the Lakshmi Puja day. `before: 7` covers Dhanteras (2 days before) plus a 5-day lead-in. `after: 2` runs through Bhai Dooj.
  - All dates come from [Drik Panchang's Lakshmi Puja pages](https://www.drikpanchang.com/festivals/lakshmipuja/festivals-lakshmipuja-timings.html?year=2031) for New Delhi, looked up on 2026-12-19. Use them as written.
  - 2026–2033 agree across other sources ([National Day Calendar](https://www.nationaldaycalendar.com/pop-culture-lifestyle/diwali-changes-annually), [days.to](https://days.to/when-is/diwali/2033), [Testbook](https://testbook.com/articles/diwali-dates-for-next-20-years)). For 2034 and 2035, other sites give dates up to a day off (2034: Nov 9 or 10; 2035: Oct 29, 30 or 31). Diwali's date depends on location and on how the lunar day is counted. Keeping a single named source is deliberate, and the 9-day window absorbs a one-day difference.

```json
{
  "id": "diwali",
  "name": "Diwali",
  "rule": {
    "type": "table",
    "source": "Drik Panchang, New Delhi, Lakshmi Puja date",
    "as_of": "2026-12-19",
    "dates": ["2026-11-08", "2027-10-29", "2028-10-17", "2029-11-05", "2030-10-26", "2031-11-14", "2032-11-02", "2033-10-22", "2034-11-10", "2035-10-30"]
  },
  "window": { "before": 7, "after": 2 },
  "palette": {
    "dark": { "accent": "#ffc14d", "accent-text": "#2b1a00", "bg": "#100a06", "glow-a": "#ff8c1a", "glow-b": "#e0408a" },
    "light": { "accent": "#7a4a00", "accent-text": "#ffffff", "bg": "#f8f0e6", "glow-a": "#ff8c1a", "glow-b": "#e0408a" }
  }
}
```

  Both decoders ignore the extra `source` and `as_of` keys: the JavaScript engine never reads them, and Swift `Decodable` skips unknown keys. The palette passes the contrast and distance tests.
- [ ] **Step 5: Copy the file, then run both suites and confirm they pass.** Run `node --test hdmi-matrix-ui/frontend-tests/*.test.js` and `(cd ios-app/MatrixKit && swift test)`. Expected: all pass.
- [ ] **Step 6: Update the docs.**
  - Add a `HOLIDAY_THEMES.md` row: `Diwali | Lakshmi Puja (date table, 2026–2035) | a week before through Bhai Dooj`. Add a sentence: "the table must be extended before its last year; a test fails a year ahead."
  - Add a ROADMAP item: `[x] Diwali, from a published date table (#92)`.
- [ ] **Step 7: Commit.** `feat(themes): add Diwali theme from a date table`.

---

### Task 5: Close out iOS holiday themes (#94)

**Files:**
- Modify: `ios-app/scripts/capture_screenshots.sh`
- Modify: `docs/ios-guide/README.md`
- Create: `docs/ios-guide/images/12-holiday-theme.png` (generated)
- Modify: `docs/ROADMAP.md`

**Interfaces:**
- Consumes: the `snap("12-holiday-theme")` call in `HDMIMatrixUITests.testHolidayThemeIsOptIn`, which already exists.

- [ ] **Step 1: Capture the holiday screenshot too.** In `capture_screenshots.sh`, add `-only-testing:HDMIMatrixUITests/HDMIMatrixUITests/testHolidayThemeIsOptIn` next to the existing `-only-testing` line.
- [ ] **Step 2: Run the script.** Run `ios-app/scripts/capture_screenshots.sh "iPhone 17 Pro"`. Expected: `wrote 12 screenshots`, and `docs/ios-guide/images/12-holiday-theme.png` exists. The script rewrites all images; check `git diff --stat docs/ios-guide/images` for unintended changes.
- [ ] **Step 3: Document the setting.** Add an "Appearance" section to `docs/ios-guide/README.md`, after the Device section. It covers Holiday themes (Off / Auto / Always), Region, a link to `../HOLIDAY_THEMES.md`, and the new image.
- [ ] **Step 4: Update the roadmap.** In the iOS section of `docs/ROADMAP.md`, add `[x] Opt-in holiday themes (Device → Appearance), shared holidays.json and fixture tests (#94)`.
- [ ] **Step 5: Verify.** Run `(cd ios-app/MatrixKit && swift test)` and `xcodebuild test -project ios-app/HDMIMatrix.xcodeproj -scheme HDMIMatrix -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`. Expected: all pass.
- [ ] **Step 6: Commit.** `docs(ios): document holiday themes in the iOS guide`. In the PR, state which #94 items are superseded (see the top of this plan).

---

### Task 6: Extract `ConnectionTracker` into MatrixKit (refactor that enables #96)

The failure-counting logic in `MatrixStore` (app target) has no unit tests. Moving it into MatrixKit unchanged makes #96's "don't count this failure" rule testable.

**Files:**
- Create: `ios-app/MatrixKit/Sources/MatrixKit/ConnectionTracker.swift`
- Test: `ios-app/MatrixKit/Tests/MatrixKitTests/ConnectionTrackerTests.swift`
- Modify: `ios-app/HDMIMatrix/MatrixStore.swift`

**Interfaces:**
- Produces:

```swift
public struct ConnectionTracker: Equatable, Sendable {
    public enum Connection: Equatable, Sendable { case connecting, connected, lost(String) }
    public static let failuresBeforeLost = 3
    public private(set) var connection: Connection          // starts .connecting
    public private(set) var consecutiveFailures: Int
    public private(set) var lastError: String?
    public private(set) var expectOfflineUntil: ContinuousClock.Instant?
    public init()
    public mutating func reset()                                        // on connect; keeps expectOfflineUntil
    public mutating func recordSuccess()                                // poll/read succeeded
    public mutating func recordFailure(_ error: Error, now: ContinuousClock.Instant) // poll failed
    public mutating func actionFailed(_ error: Error)                   // perform() failed
    public mutating func expectOffline(for duration: Duration, now: ContinuousClock.Instant)
}
```

- `MatrixStore` keeps its public surface: `typealias Connection = ConnectionTracker.Connection`. `connection`, `consecutiveFailures` and `lastError` become read-only computed properties over `private var tracker`. `failuresBeforeLost` moves to the tracker.

- [ ] **Step 1: Write the failing tests.** They pin today's behavior, taken from `MatrixStore.refresh()` and `perform()`:
  - `testThirdFailureReportsLost`:
    - After two `recordFailure(MatrixError("x", isConnectivity: true), now:)` calls: `connection == .connecting`, `consecutiveFailures == 2`, `lastError == "x"`.
    - After the third: `connection == .lost("x")`.
  - `testSuccessResets`: after the failures, `recordSuccess()` gives `.connected`, `0`, `nil` and `expectOfflineUntil == nil`.
  - `testExpectedOfflineKeepsConnecting`:
    - `expectOffline(for: .seconds(30), now: t0)` sets `.connecting`.
    - Five failures at `t0` stay `.connecting`.
    - The next failure at `t0 + .seconds(31)` (`consecutiveFailures` already ≥ 3) gives `.lost`.
  - `testResetKeepsExpectedOffline`: `reset()` gives `.connecting`, `0` and `nil`, and `expectOfflineUntil` is unchanged.
  - `testActionFailure`:
    - A connectivity `MatrixError("down", isConnectivity: true)` gives `.lost("down")`.
    - `MatrixError("bad name")` leaves the connection unchanged.
    - A non-`MatrixError` (`URLError(.unknown)`) gives `.lost(...)`, matching today's `?? true`.
- [ ] **Step 2: Run the tests and confirm they fail.** Run `(cd ios-app/MatrixKit && swift test --filter ConnectionTrackerTests)`. Expected: a compile failure, because `ConnectionTracker` is not defined.
- [ ] **Step 3: Implement `ConnectionTracker`.** Lift the bodies from `MatrixStore` and use `error.localizedDescription` for messages, as the store does today.
- [ ] **Step 4: Run the tests and confirm they pass.** Run `(cd ios-app/MatrixKit && swift test)`. Expected: all pass.
- [ ] **Step 5: Make `MatrixStore` delegate to the tracker.**
  - `connect(to:)` calls `tracker.reset()`.
  - `refresh()` calls `recordSuccess()` / `recordFailure(_:now: .now)`.
  - In `perform()`, the expect-offline path calls `tracker.expectOffline(for:now:)`, and the catch calls `tracker.actionFailed(error)`.
  - A successful follow-up read calls `recordSuccess()`. Today that path only sets `.connected`, but also clearing the failure count is harmless and more correct.
  - Views compile unchanged.
- [ ] **Step 6: Run the UI tests and confirm nothing changed.** Run `xcodebuild test -project ios-app/HDMIMatrix.xcodeproj -scheme HDMIMatrix -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`. Expected: all pass.
- [ ] **Step 7: Commit.** `refactor(ios): move connection failure tracking into MatrixKit`.

---

### Task 7: Detect missing Wi-Fi and Local Network permission (#96)

**Files:**
- Create: `ios-app/MatrixKit/Sources/MatrixKit/NetworkStatus.swift`
- Modify: `ios-app/MatrixKit/Sources/MatrixKit/MatrixService.swift` (`MatrixError`)
- Modify: `ios-app/MatrixKit/Sources/MatrixKit/MatrixClient.swift` (`request` catch and `describe`)
- Modify: `ios-app/MatrixKit/Sources/MatrixKit/ConnectionTracker.swift`
- Test: `ios-app/MatrixKit/Tests/MatrixKitTests/NetworkStatusTests.swift`, `ConnectionTrackerTests.swift`, `MatrixClientResilienceTests.swift`
- Modify: `ios-app/HDMIMatrix/MatrixStore.swift`, `ios-app/HDMIMatrix/HDMIMatrixApp.swift`, `ios-app/HDMIMatrix/ContentView.swift`
- Modify: `docs/ROADMAP.md`

**Interfaces:**
- Consumes: Task 6's `ConnectionTracker`.
- Produces:

```swift
public enum NetworkIssue: Equatable, Sendable {
    case offline, cellularOnly, localNetworkDenied
    public var message: String
}
public struct NetworkPathSnapshot: Equatable, Sendable {
    public var isSatisfied, usesWiFi, usesWiredEthernet, usesCellular, localNetworkDenied: Bool
    public init(isSatisfied: Bool, usesWiFi: Bool = false, usesWiredEthernet: Bool = false,
                usesCellular: Bool = false, localNetworkDenied: Bool = false)
    public var issue: NetworkIssue?
}
public final class NetworkMonitor: Sendable {          // wraps NWPathMonitor
    public init()
    public var snapshots: AsyncStream<NetworkPathSnapshot> { get }
}
// MatrixError gains:
public var networkIssue: NetworkIssue?   // init(_:isConnectivity:networkIssue: = nil)
// ConnectionTracker gains:
public private(set) var pathIssue: NetworkIssue?
public var networkIssue: NetworkIssue? { get }   // pathIssue ?? the last failure's issue
public var shouldPoll: Bool { get }              // pathIssue == nil
public mutating func setPathIssue(_ issue: NetworkIssue?)
// MatrixStore gains:
var networkIssue: NetworkIssue? { get }
func updateNetwork(_ snapshot: NetworkPathSnapshot)
func connect(to service: any MatrixService, checksNetwork: Bool = false)
```

- **`NetworkIssue.message` copy:**
  - `.offline`: `"This device isn't on Wi-Fi. Connect to the same network as the matrix."` (today's text, unchanged).
  - `.cellularOnly`: `"This device is using cellular data. Join the Wi-Fi network the matrix is on."`
  - `.localNetworkDenied`: `"HDMI Matrix can't use your local network. Turn on Local Network access in Settings → Privacy & Security → Local Network."`

- [ ] **Step 1: Write the failing classification test.** `NetworkStatusTests.testIssueTable` asserts the full table:

| isSatisfied | wifi | wired | cellular | localDenied | `issue` |
| --- | --- | --- | --- | --- | --- |
| any | any | any | any | true | `.localNetworkDenied` |
| false | false | false | false | false | `.offline` |
| true | false | false | true | false | `.cellularOnly` |
| true | true | false | true | false | `nil` |
| true | false | true | false | false | `nil` |
| true | false | false | false | false | `nil` (VPN or other interface; don't block) |

- [ ] **Step 2: Write the failing client test.** Add `testNoWiFiIsTaggedAsNetworkIssue` to `MatrixClientResilienceTests`. Use `flaky.failNext(.notConnectedToInternet)`. The caught `MatrixError` must have `networkIssue == .offline` and `message == NetworkIssue.offline.message`. Also add an assertion that `.timedOut` gives `networkIssue == nil`.
- [ ] **Step 3: Write the failing tracker tests.**
  - `testNetworkIssueFailuresDoNotCountTowardLost`: three `recordFailure(MatrixError(NetworkIssue.offline.message, isConnectivity: true, networkIssue: .offline), now:)` calls give `consecutiveFailures == 0`, `connection == .connecting`, `networkIssue == .offline` and `lastError == NetworkIssue.offline.message`.
  - `testPathIssueStopsPolling`:
    - From `.connected`, `setPathIssue(.cellularOnly)` gives `shouldPoll == false`, `.connecting` and `lastError == NetworkIssue.cellularOnly.message`.
    - `setPathIssue(nil)` gives `shouldPoll == true` and `lastError == nil`.
  - `testSuccessClearsRequestIssue`: after an offline failure, `recordSuccess()` gives `networkIssue == nil`.
- [ ] **Step 4: Run the tests and confirm they fail.** Run `(cd ios-app/MatrixKit && swift test)`. Expected: compile failures, because the new types and members don't exist.
- [ ] **Step 5: Implement the MatrixKit side.**
  - `NetworkStatus.swift`: `NetworkIssue`, `NetworkPathSnapshot.issue` following the table, and `NetworkMonitor`. `NetworkMonitor` maps each `NWPath` with `usesInterfaceType(.wifi / .wiredEthernet / .cellular)`, `status == .satisfied` and `unsatisfiedReason == .localNetworkDenied`. It runs on its own `DispatchQueue` and finishes the stream on cancel.
  - `MatrixError`: add `networkIssue`.
  - `MatrixClient.request`'s generic catch:
    - A `URLError` with `.notConnectedToInternet` becomes `MatrixError(NetworkIssue.offline.message, isConnectivity: true, networkIssue: .offline)`.
    - A `URLError` whose `userInfo["_NSURLErrorNWPathKey"] as? NWPath` has `unsatisfiedReason == .localNetworkDenied` becomes `.localNetworkDenied`. This one adapter can only be checked on a real device (Step 9).
    - Remove the now-dead `.notConnectedToInternet` case from `describe`.
  - `ConnectionTracker`: implement the members and tests from Step 3.
- [ ] **Step 6: Run the tests and confirm they pass.** Run `(cd ios-app/MatrixKit && swift test)`. Expected: all pass, including the old `testNoWiFiIsDescribedInPlainLanguage`.
- [ ] **Step 7: Wire up the app.**
  - **`MatrixStore`:**
    - Store `checksNetwork` from `connect(to:checksNetwork:)`. `connect(using:)` passes `!settings.demoMode`.
    - `updateNetwork(_:)` does nothing when `!checksNetwork`. Otherwise it calls `tracker.setPathIssue(snapshot.issue)`, and when an issue clears it starts `Task { await refresh() }`.
    - `refresh()` starts with `guard tracker.shouldPoll`. No request goes out while the path has an issue.
  - **`HDMIMatrixApp`:** add `@State private var network = NetworkMonitor()` and `.task { for await s in network.snapshots { store.updateNetwork(s) } }`.
  - **`StateGate` placeholder in `ContentView`:**
    - Show the error block when `store.lastError != nil && (store.consecutiveFailures > 0 || store.networkIssue != nil)`.
    - When `networkIssue != nil`, replace "Retrying… attempt N" with `"Waiting for the network…"`.
    - When `networkIssue == .localNetworkDenied`, add an `"Open Settings"` button (`.buttonStyle(.glassProminent)`, `accessibilityIdentifier("open-settings")`) that opens `UIApplication.openSettingsURLString`.
- [ ] **Step 8: Write the demo-mode test (Review Focus 1).** Add `testDemoModeIgnoresNetworkIssues` to `HDMIMatrixUITests`:
  - Launch with `-ui-testing -ui-testing-network-issue cellular`.
  - Have `HDMIMatrixApp` feed `NetworkPathSnapshot(isSatisfied: true, usesCellular: true)` instead of the real monitor when that argument is present.
  - Assert that `route-1-3` loads and that `app.staticTexts[NetworkIssue.cellularOnly.message]` does not exist. Type the message as a string literal in the test target.
  - Run `xcodebuild test ...`. Expected: all pass.
- [ ] **Step 9: Check on a real device (it cannot be automated).** With Demo off and a real host set:
  - (a) Wi-Fi off and cellular on shows the cellular message. "Connection lost" never appears, and turning Wi-Fi back on reconnects within one poll.
  - (b) Deny Local Network under Settings → Privacy & Security → Local Network. This shows the denied message and **Open Settings**.
  - Record the results in the PR. If (b) doesn't trigger, say so in the PR; the `_NSURLErrorNWPathKey` adapter is the suspect.
- [ ] **Step 10: Update the roadmap.** In `docs/ROADMAP.md`, mark `[x] Detect missing Wi-Fi or Local Network permission before contacting the matrix (#96)`.
- [ ] **Step 11: Commit.** `feat(ios): detect missing Wi-Fi before contacting the matrix`. Add a screenshot of the message on the connecting screen to the PR.

---

### Task 8: Persist the last matrix state (#95, part 1)

**Files:**
- Modify: `ios-app/MatrixKit/Sources/MatrixKit/MatrixState.swift` (add `Codable`)
- Modify: `ios-app/MatrixKit/Sources/MatrixKit/MockMatrixClient.swift`
- Create: `ios-app/MatrixKit/Sources/MatrixKit/MatrixStateCache.swift`
- Test: `ios-app/MatrixKit/Tests/MatrixKitTests/MatrixStateCacheTests.swift`

**Interfaces:**
- Produces:

```swift
// MatrixState, .Device, .Input, .Output and AudioSource conform to Codable.
public struct MatrixStateCache: Sendable {
    public init(fileURL: URL)
    public static func key(host: String, demoMode: Bool) -> String // "demo" or "host:<lowercased host>"
    public func load(key: String) -> MatrixState?   // nil + deletes file on key mismatch, bad JSON, version != 1
    public func save(_ state: MatrixState, key: String) // atomic write of {"version":1,"key":…,"state":…}
    public func clear()
}
extension MockMatrixClient { public static func initialState() -> MatrixState } // the demo's starting state
```

- The cache never stores credentials. `MatrixState` holds the username (`device.account`) but no password.

- [ ] **Step 1: Write the failing tests.** Give each test its own file under `FileManager.default.temporaryDirectory` and remove it in `tearDown`.
  - `testRoundTrip`: `save(MockMatrixClient.initialState(), key: "demo")`, then `load(key: "demo")` returns an equal state.
  - `testMissingFileReturnsNil`.
  - `testKeyMismatchReturnsNilAndDeletesFile`: save under `"host:a.local"`, then `load(key: "host:b.local")` is `nil` and `FileManager.default.fileExists(atPath:)` is `false`.
  - `testCorruptFileReturnsNilAndDeletesFile`: write `Data("{not json".utf8)`, then `load` is `nil` and the file is gone.
  - `testWrongVersionReturnsNil`: write a valid JSON file with `"version": 2`.
  - `testSaveOverwrites`: save state A, then B (with `outputs[0].name = "B_Name"`), and `load` returns B.
  - `testKeyNormalizesHostAndDemo`:
    - `key(host: "Matrix.local", demoMode: false) == key(host: "matrix.local", demoMode: false)`.
    - `key(host: "anything", demoMode: true) == "demo"`.
    - `key(host: "a", demoMode: false) != key(host: "b", demoMode: false)`.
- [ ] **Step 2: Run the tests and confirm they fail.** Run `(cd ios-app/MatrixKit && swift test --filter MatrixStateCacheTests)`. Expected: a compile failure.
- [ ] **Step 3: Implement.**
  - Add `Codable` conformances; synthesis is enough.
  - Add `MockMatrixClient.initialState()`, built from the same seed values as `init`/`reset()`. Make `reset()` and `state()` use one shared source of those values so they cannot drift.
  - Write `MatrixStateCache` with `JSONEncoder` and `data.write(to:options: .atomic)`. It creates the parent directory on save.
- [ ] **Step 4: Run the tests and confirm they pass.** Run `(cd ios-app/MatrixKit && swift test)`. Expected: all pass.
- [ ] **Step 5: Commit.** `feat(ios): add a cache for the last matrix state`.

---

### Task 9: Show the cached state while reconnecting (#95, part 2)

**Files:**
- Modify: `ios-app/HDMIMatrix/MatrixStore.swift`, `ios-app/HDMIMatrix/ContentView.swift`, `ios-app/HDMIMatrix/DeviceView.swift`, `ios-app/HDMIMatrix/ConnectionSettings.swift`, `ios-app/HDMIMatrix/HDMIMatrixApp.swift`
- Test: `ios-app/HDMIMatrixUITests/HDMIMatrixUITests.swift`
- Modify: `docs/ROADMAP.md`

**Interfaces:**
- Consumes: Task 8's `MatrixStateCache` and `MockMatrixClient.initialState()`; Task 7's `store.lastError` and `networkIssue`.
- Produces:
  - `MatrixStore.init(cache: MatrixStateCache? = nil)`.
  - `private(set) var isShowingCachedState: Bool`.
  - `connect(to:cacheKey: String? = nil, checksNetwork:)`.
  - `static func MatrixStateCache.forLaunch() -> MatrixStateCache`, an app-side extension.

- [ ] **Step 1: Write the failing UI test.** Add to `HDMIMatrixUITests`:

```swift
func testCachedStateShowsWhileReconnecting() {
    app.terminate()
    app.launchArguments = ["-ui-testing", "-ui-testing-cached-state", "-ui-testing-slow-demo"]
    app.launch()
    // The cached copy shows at once, dimmed and read-only.
    XCTAssertTrue(app.staticTexts["Reconnecting…"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.staticTexts["Showing the last known state."].exists)
    expectLabel(app.buttons["output-1-name"], contains: "Cached_TV")
    XCTAssertFalse(app.buttons["route-1-2"].isEnabled)
    // Live data replaces it and re-enables the controls.
    let gone = expectation(for: NSPredicate(format: "exists == false"),
                           evaluatedWith: app.staticTexts["Reconnecting…"])
    wait(for: [gone], timeout: 15)
    expectLabel(app.buttons["output-1-name"], contains: "Left")
    XCTAssertTrue(app.buttons["route-1-2"].isEnabled)
}
```

- [ ] **Step 2: Run it and confirm it fails.** Run `xcodebuild test ... -only-testing:HDMIMatrixUITests/HDMIMatrixUITests/testCachedStateShowsWhileReconnecting`. Expected: FAIL, because "Reconnecting…" never appears.
- [ ] **Step 3: Implement the store side.**
  - `connect(to:cacheKey:checksNetwork:)`: set `state = cacheKey.flatMap { cache?.load(key: $0) }` (instead of `nil`) and `isShowingCachedState = state != nil`. Remember the key.
  - Add one private `applyLive(_ next: MatrixState)`. It sets `state`, saves to the cache when `next != previous || isShowingCachedState`, and sets `isShowingCachedState = false`. Use it from both `refresh()` and `perform()`'s follow-up read.
  - `perform()` returns immediately while `isShowingCachedState` is true, as a backstop to the disabled UI.
  - `connect(using:)` passes `MatrixStateCache.key(host: settings.host, demoMode: settings.demoMode)`.
  - Changing host or demo mode means a new key. `load` then returns `nil` and deletes the old file, which meets the issue's "discard the cache" requirement.
- [ ] **Step 4: Add launch support.**
  - `MatrixStateCache.forLaunch()`: production uses `<Caches>/HDMIMatrix/last-state.json`.
  - Under `-ui-testing` it uses `<tmp>/HDMIMatrix.UITests.last-state.json`. That file is deleted at launch, unless `-ui-testing-cached-state` is present. In that case it is seeded under key `"demo"` with `MockMatrixClient.initialState()` and `outputs[0].name = "Cached_TV"`.
  - `ConnectionSettings.forLaunch()` records `-ui-testing-slow-demo`, which makes `makeService()` return `MockMatrixClient(latency: .seconds(6))`.
  - `HDMIMatrixApp` creates `MatrixStore(cache: .forLaunch())`.
- [ ] **Step 5: Implement the UI side.**
  - **`StateGate`:** when `store.isShowingCachedState`, render `content(state)` with `.disabled(true)` and `.opacity(0.55)`. Overlay a top `ReconnectingBanner` in a `GlassCard` (`accessibilityIdentifier("reconnecting-banner")`). Its contents:
    - Title `"Reconnecting…"` while `.connecting`, or `"Can't reach the matrix"` while `.lost`.
    - The line `"Showing the last known state."`.
    - `store.lastError` when set (Review Focus 4).
    - A `"Connection Settings"` button when `.lost`.
  - **`DeviceView`:** apply `.disabled(store.isShowingCachedState)` to the network, credentials and Danger Zone sections. The connection row and Appearance stay enabled.
- [ ] **Step 6: Run the tests and confirm they pass.** Run `(cd ios-app/MatrixKit && swift test)` and the full `xcodebuild test ...`. Expected: all pass. The existing tests launch without `-ui-testing-cached-state`, so they see no cache.
- [ ] **Step 7: Update the roadmap.** In `docs/ROADMAP.md`, mark `[x] Show the last known state while reconnecting (#95)`.
- [ ] **Step 8: Commit.** `feat(ios): show last known state while reconnecting`. Add a screenshot of the dimmed state with the banner to the PR.
