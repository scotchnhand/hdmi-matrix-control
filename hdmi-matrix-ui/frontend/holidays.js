'use strict';

// Holiday theme logic for the web app: which holiday (if any) holidays.json
// says is on for a given day and region, and the CSS that applies its
// palette. Pure functions with no DOM access, so the same file runs in the
// browser (as window.HolidayThemes) and under `node --test`
// (hdmi-matrix-ui/frontend-tests). The Swift twin is MatrixKit's
// Holidays.swift; both run the cases in docs/holidays.json.

(function (root) {
  const DAY_MS = 86400000;
  const HEX = /^#[0-9a-f]{6}$/i;
<<<<<<< Updated upstream
=======
  const hebrewFormatter = new Intl.DateTimeFormat('en-u-ca-hebrew', {
    day: 'numeric', month: 'long', timeZone: 'UTC',
  });
  const hebrewDateCache = new Map();
>>>>>>> Stashed changes

  // Whole days since 1970-01-01 for a civil date. Everything is done in
  // day numbers so time zones and DST never come into it.
  function dayNumber(year, month, day) {
    return Math.round(Date.UTC(year, month - 1, day) / DAY_MS);
  }

  function weekdayOf(dayNo) {
    return (((dayNo + 4) % 7) + 7) % 7; // 0 = Sunday; 1970-01-01 was a Thursday
  }

  function parseDate(iso) {
    const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso));
    return match ? { year: Number(match[1]), month: Number(match[2]), day: Number(match[3]) } : null;
  }

  function fromLocalDate(date) {
    return { year: date.getFullYear(), month: date.getMonth() + 1, day: date.getDate() };
  }

<<<<<<< Updated upstream
=======
  function hebrewOccurrence(year, monthName, day) {
    const key = `${year}:${monthName}:${day}`;
    if (hebrewDateCache.has(key)) return hebrewDateCache.get(key);
    // Kislev 24 is the civil evening when the first Hanukkah candle is lit.
    const start = dayNumber(year, 11, 20);
    const end = dayNumber(year + 1, 1, 6);
    let found = null;
    for (let dayNo = start; dayNo < end; dayNo += 1) {
      const parts = hebrewFormatter.formatToParts(new Date(dayNo * DAY_MS));
      const month = parts.find((part) => part.type === 'month')?.value;
      const date = Number(parts.find((part) => part.type === 'day')?.value);
      if (month === monthName && date === day) {
        found = dayNo;
        break;
      }
    }
    hebrewDateCache.set(key, found);
    return found;
  }

>>>>>>> Stashed changes
  // The day a holiday falls on in `year`, or null for a rule this version
  // doesn't understand (such a holiday is simply never active).
  function occurrence(catalog, holiday, year, depth) {
    const rule = holiday.rule || {};
    if (rule.type === 'fixed') {
      return dayNumber(year, rule.month, rule.day);
    }
    if (rule.type === 'nth-weekday') {
      const first = dayNumber(year, rule.month, 1);
      const shift = (rule.weekday - weekdayOf(first) + 7) % 7;
      return first + shift + (rule.n - 1) * 7;
    }
    if (rule.type === 'offset' && (depth || 0) < 4) {
      const base = (catalog.holidays || []).find((h) => h.id === rule.from);
      const baseDay = base ? occurrence(catalog, base, year, (depth || 0) + 1) : null;
      return baseDay === null ? null : baseDay + rule.days;
    }
<<<<<<< Updated upstream
=======
    if (rule.type === 'hebrew-date' && rule.hebrewMonth && rule.hebrewDay) {
      return hebrewOccurrence(year, rule.hebrewMonth, rule.hebrewDay);
    }
>>>>>>> Stashed changes
    return null;
  }

  function appliesTo(holiday, region) {
    return !Array.isArray(holiday.regions) || holiday.regions.includes(region);
  }

<<<<<<< Updated upstream
  function isActive(catalog, holiday, dayNo, year) {
    const window = holiday.window || {};
    // The neighbouring years cover windows that straddle New Year.
    for (const y of [year - 1, year, year + 1]) {
      const day = occurrence(catalog, holiday, y);
      if (day !== null && dayNo >= day - (window.before || 0) && dayNo <= day + (window.after || 0)) {
        return true;
      }
    }
    return false;
  }

  // The holiday whose window contains `date` ({year, month, day}) for
  // `region`, or null. Earlier entries in the catalog win an overlap.
  function activeHoliday(catalog, date, region) {
    const dayNo = dayNumber(date.year, date.month, date.day);
    for (const holiday of catalog.holidays || []) {
      if (appliesTo(holiday, region) && isActive(catalog, holiday, dayNo, date.year)) return holiday;
    }
    return null;
  }

  // The holiday that is on now or comes up next -- the default preview.
  function upcomingHoliday(catalog, date, region) {
=======
  function occurrenceRecord(catalog, holiday, year) {
    const first = occurrence(catalog, holiday, year);
    if (first === null) return null;
    const last = first + Math.max(1, Number(holiday.duration) || 1) - 1;
    const window = holiday.window || {};
    return {
      holiday,
      first,
      last,
      start: first - (window.before || 0),
      end: last + (window.after || 0),
    };
  }

  function winterIDs(catalog) {
    return (catalog.holidays || []).filter((holiday) => holiday.season === 'winter').map((holiday) => holiday.id);
  }

  function blendOccurrence(occurrences) {
    if (!occurrences.length) return null;
    const stops = occurrences
      .map((item) => ({
        mid: item.first + Math.floor((item.last - item.first) / 2),
        holiday: item.holiday,
      }))
      .sort((a, b) => a.mid - b.mid);
    return {
      blend: true,
      first: Math.min(...occurrences.map((item) => item.first)),
      last: Math.max(...occurrences.map((item) => item.last)),
      start: Math.min(...occurrences.map((item) => item.start)),
      end: Math.max(...occurrences.map((item) => item.end)),
      stops,
    };
  }

  function candidatesFor(catalog, date, region, options = {}) {
    const dayNo = dayNumber(date.year, date.month, date.day);
    const ids = new Set(Array.isArray(options.winterHolidays) ? options.winterHolidays : winterIDs(catalog));
    const blendWinter = options.winterMode === 'blend';
    const candidates = [];

    for (const year of [date.year - 1, date.year, date.year + 1]) {
      const winter = [];
      for (const holiday of catalog.holidays || []) {
        if (!appliesTo(holiday, region)) continue;
        const isWinter = holiday.season === 'winter';
        if (isWinter && !ids.has(holiday.id)) continue;
        const occurrence = occurrenceRecord(catalog, holiday, year);
        if (!occurrence) continue;
        if (isWinter && blendWinter) winter.push(occurrence);
        else if (dayNo >= occurrence.start && dayNo <= occurrence.end) candidates.push(occurrence);
      }
      if (blendWinter && winter.length) {
        const blended = blendOccurrence(winter);
        if (dayNo >= blended.start && dayNo <= blended.end) candidates.push(blended);
      }
    }
    return candidates;
  }

  // A blended winter palette moves between selected holiday palettes at
  // their calendar midpoints, matching the original seasonal theme behavior.
  function blendTheme(candidate, dayNo) {
    const stops = candidate.stops;
    let from = stops[0];
    let to = stops[0];
    let amount = 0;
    for (let index = 0; index < stops.length; index += 1) {
      if (dayNo >= stops[index].mid) {
        from = stops[index];
        to = stops[index + 1] || stops[index];
      }
    }
    if (from !== to && to.mid > from.mid) amount = Math.max(0, Math.min(1, (dayNo - from.mid) / (to.mid - from.mid)));

    const palette = {};
    for (const scheme of ['dark', 'light']) {
      const a = from.holiday.palette[scheme];
      const b = to.holiday.palette[scheme];
      palette[scheme] = {};
      for (const token of Object.keys(a)) palette[scheme][token] = mixHex(a[token], b[token], amount);
      palette[scheme].accent = contrastSafeAccent(palette[scheme].accent, scheme === 'dark');
      palette[scheme]['accent-text'] = bestAccentText(palette[scheme].accent);
    }
    return { id: 'winter', name: 'Winter holidays', season: 'winter', palette };
  }

  function chooseCandidate(candidates, dayNo) {
    if (!candidates.length) return null;
    const inside = candidates.filter((candidate) => dayNo >= candidate.first && dayNo <= candidate.last);
    if (inside.length) return inside.reduce((latest, candidate) => candidate.first > latest.first ? candidate : latest);
    const upcoming = candidates.filter((candidate) => candidate.first >= dayNo).sort((a, b) => a.first - b.first);
    if (upcoming.length) return upcoming[0];
    return candidates.reduce((latest, candidate) => candidate.first > latest.first ? candidate : latest);
  }

  // The holiday whose theme is showing today, or null. A holiday in its
  // own span beats a lead-in; otherwise the next holiday wins.
  function activeHoliday(catalog, date, region, options = {}) {
    const dayNo = dayNumber(date.year, date.month, date.day);
    const chosen = chooseCandidate(candidatesFor(catalog, date, region, options), dayNo);
    return chosen ? (chosen.blend ? blendTheme(chosen, dayNo) : chosen.holiday) : null;
  }

  // The holiday that is on now or comes up next -- the default preview.
  function upcomingHoliday(catalog, date, region, options = {}) {
>>>>>>> Stashed changes
    const start = dayNumber(date.year, date.month, date.day);
    for (let offset = 0; offset <= 366; offset += 1) {
      const d = new Date((start + offset) * DAY_MS);
      const found = activeHoliday(
        catalog,
        { year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, day: d.getUTCDate() },
<<<<<<< Updated upstream
        region
=======
        region,
        options
>>>>>>> Stashed changes
      );
      if (found) return found;
    }
    return null;
  }

<<<<<<< Updated upstream
=======
  function blendedWinterTheme(catalog, date, selectedIDs) {
    const ids = new Set(Array.isArray(selectedIDs) ? selectedIDs : winterIDs(catalog));
    const year = date.month >= 6 ? date.year : date.year - 1;
    const winter = (catalog.holidays || [])
      .filter((holiday) => holiday.season === 'winter' && ids.has(holiday.id))
      .map((holiday) => occurrenceRecord(catalog, holiday, year))
      .filter(Boolean);
    const candidate = blendOccurrence(winter);
    return candidate ? blendTheme(candidate, dayNumber(date.year, date.month, date.day)) : null;
  }

>>>>>>> Stashed changes
  // "fr-CA" / "en_US" / "zh-Hans-CN" -> "CA" / "US" / "CN"; '' if the tag
  // carries no region.
  function regionFromLocale(locale) {
    const parts = String(locale || '').split(/[-_]/).slice(1);
    const region = parts.find((part) => /^[A-Za-z]{2}$/.test(part));
    return region ? region.toUpperCase() : '';
  }

  function rgba(hex, alpha) {
    const n = parseInt(hex.slice(1), 16);
    return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${alpha})`;
  }

<<<<<<< Updated upstream
=======
  function mixHex(a, b, amount) {
    const left = parseInt(a.slice(1), 16);
    const right = parseInt(b.slice(1), 16);
    const channels = [16, 8, 0].map((shift) => {
      const from = (left >> shift) & 255;
      const to = (right >> shift) & 255;
      return Math.round(from + (to - from) * amount);
    });
    return `#${channels.map((value) => value.toString(16).padStart(2, '0')).join('')}`;
  }

  function luminance(hex) {
    const n = parseInt(hex.slice(1), 16);
    const channels = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map((value) => {
      const channel = value / 255;
      return channel <= 0.03928 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2];
  }

  function contrast(a, b) {
    const [high, low] = [luminance(a), luminance(b)].sort((x, y) => y - x);
    return (high + 0.05) / (low + 0.05);
  }

  function bestAccentText(accent) {
    const ink = '#14100a';
    return contrast(accent, ink) >= contrast(accent, '#ffffff') ? ink : '#ffffff';
  }

  // Keep the interpolated accent at least as legible as the app's base
  // accent on its opaque surfaces: dark accents stay bright; light accents
  // stay dark. The correction only applies where interpolation needs it.
  function contrastSafeAccent(accent, dark) {
    const minimumLuminance = 0.405;
    const maximumLuminance = 0.1154;
    const current = luminance(accent);
    if ((dark && current >= minimumLuminance) || (!dark && current <= maximumLuminance)) return accent;
    const target = dark ? '#ffffff' : '#000000';
    let low = 0;
    let high = 1;
    for (let step = 0; step < 18; step += 1) {
      const middle = (low + high) / 2;
      const candidate = mixHex(accent, target, middle);
      const passes = dark
        ? luminance(candidate) >= minimumLuminance
        : luminance(candidate) <= maximumLuminance;
      if (passes) high = middle;
      else low = middle;
    }
    return mixHex(accent, target, high);
  }

>>>>>>> Stashed changes
  // Maps the shared palette tokens onto the stylesheet's custom
  // properties. Only palette tokens are touched: status colors (--on,
  // --danger), surfaces and text keep their values, so the
  // prefers-contrast / reduced-transparency fallbacks keep working.
  function cssVariables(palette, scheme) {
    const dark = scheme === 'dark';
    return {
      '--bg': palette.bg,
      '--accent': palette.accent,
      '--accent-text': palette['accent-text'],
      '--focus-ring': palette.accent,
      '--accent-surface': rgba(palette.accent, dark ? 0.14 : 0.1),
      '--accent-shadow': rgba(palette.accent, dark ? 0.2 : 0.16),
      '--ambient-a': rgba(palette['glow-a'], dark ? 0.18 : 0.12),
      '--ambient-b': rgba(palette['glow-b'], dark ? 0.12 : 0.1),
    };
  }

  function validPalette(palette, tokens) {
    return Boolean(palette) && tokens.every((token) => HEX.test(palette[token] || ''));
  }

  // A stylesheet that overrides the palette for both color schemes, using
  // the same selectors as styles.css so the light/dark toggle keeps
  // working. Returns '' if the holiday's palette is unusable.
  function themeCss(catalog, holiday) {
    const tokens = catalog.tokens || [];
    const palette = (holiday && holiday.palette) || {};
    if (!validPalette(palette.dark, tokens) || !validPalette(palette.light, tokens)) return '';
    const block = (scheme) =>
      Object.entries(cssVariables(palette[scheme], scheme))
        .map(([name, value]) => `${name}: ${value};`)
        .join(' ');
    return [
      `:root { ${block('dark')} }`,
      `:root[data-theme="light"] { ${block('light')} }`,
      `@media (prefers-color-scheme: light) { :root:not([data-theme="dark"]) { ${block('light')} } }`,
    ].join('\n');
  }

  const api = {
    activeHoliday,
    upcomingHoliday,
<<<<<<< Updated upstream
=======
    blendedWinterTheme,
    winterIDs,
>>>>>>> Stashed changes
    regionFromLocale,
    cssVariables,
    themeCss,
    parseDate,
    fromLocalDate,
  };

  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.HolidayThemes = api;
})(typeof self !== 'undefined' ? self : globalThis);
