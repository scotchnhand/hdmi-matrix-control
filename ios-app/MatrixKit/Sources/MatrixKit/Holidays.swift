import Foundation

// Holiday themes: which holiday (if any) holidays.json says is on for a
// given day and region, and the palette it carries. Pure value types with
// no UI. The web twin is hdmi-matrix-ui/frontend/holidays.js; both run the
// cases in docs/holidays.json, of which Resources/holidays.json is a copy.

/// A calendar day with no time or time zone.
public struct HolidayDate: Equatable, Sendable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day `date` falls on for the user.
    public init(_ date: Date, calendar: Calendar = .current) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Parses `YYYY-MM-DD`.
    public init?(iso: String) {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    /// Whole days since 1970-01-01 (proleptic Gregorian). All holiday math
    /// is done in day numbers so time zones and DST never come into it.
    var dayNumber: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    init(dayNumber: Int) {
        let z = dayNumber + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let mp = (5 * dayOfYear + 2) / 153
        let month = mp < 10 ? mp + 3 : mp - 9
        self.init(
            year: yearOfEra + era * 400 + (month <= 2 ? 1 : 0),
            month: month,
            day: dayOfYear - (153 * mp + 2) / 5 + 1
        )
    }
}

/// One holiday: when it falls, how long its theme shows, and its colors.
public struct Holiday: Decodable, Identifiable, Equatable, Sendable {
    /// When the holiday falls. `type` is `fixed` (month/day), `nth-weekday`
<<<<<<< Updated upstream
    /// (the n-th `weekday` of `month`, 0 = Sunday) or `offset` (`days`
    /// after the holiday `from`). Unknown types never match.
=======
    /// (the n-th `weekday` of `month`, 0 = Sunday), `offset` (`days` after
    /// the holiday `from`) or `hebrew-date` (a Hebrew month/day). Unknown
    /// types never match.
>>>>>>> Stashed changes
    public struct Rule: Decodable, Equatable, Sendable {
        public var type: String
        public var month: Int?
        public var day: Int?
        public var weekday: Int?
        public var n: Int?
        public var from: String?
        public var days: Int?
<<<<<<< Updated upstream
=======
        public var hebrewMonth: String?
        public var hebrewDay: Int?
>>>>>>> Stashed changes
    }

    /// Days around the holiday on which its theme shows.
    public struct Window: Decodable, Equatable, Sendable {
        public var before: Int
        public var after: Int
    }

    /// Hex colors per palette token, for dark and light appearance.
    public struct Palette: Decodable, Equatable, Sendable {
        public var dark: [String: String]
        public var light: [String: String]

        /// `0xRRGGBB` for a token such as `accent`, or nil if it is
        /// missing or not a `#rrggbb` color.
        public func color(_ token: String, dark isDark: Bool) -> UInt32? {
            guard let hex = (isDark ? dark : light)[token],
                  hex.count == 7, hex.hasPrefix("#")
            else { return nil }
            return UInt32(hex.dropFirst(), radix: 16)
        }
    }

    public var id: String
    public var name: String
    /// Regions the holiday is limited to; nil means everywhere.
    public var regions: [String]?
    public var rule: Rule
    public var window: Window
    public var palette: Palette
<<<<<<< Updated upstream
=======
    /// `winter` holidays can be blended or shown individually.
    public var season: String?
    /// Inclusive number of civil days in the holiday itself.
    public var duration: Int?
>>>>>>> Stashed changes
}

/// The decoded holidays.json.
public struct HolidayCatalog: Decodable, Sendable {
    public var tokens: [String]
    public var regions: [String]
    public var holidays: [Holiday]

    public init(tokens: [String] = [], regions: [String] = [], holidays: [Holiday] = []) {
        self.tokens = tokens
        self.regions = regions
        self.holidays = holidays
    }

    public init(data: Data) throws {
        self = try JSONDecoder().decode(HolidayCatalog.self, from: data)
    }

    /// The catalog shipped with the package. Empty if the resource is
    /// missing or unreadable, which just means no holiday themes.
    public static let bundled: HolidayCatalog = {
        guard let url = Bundle.module.url(forResource: "holidays", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? HolidayCatalog(data: data)
        else { return HolidayCatalog() }
        return catalog
    }()

    public func holiday(id: String) -> Holiday? {
        holidays.first { $0.id == id }
    }

<<<<<<< Updated upstream
    /// The holiday whose window contains `date` for `region`, or nil.
    /// Earlier entries in the catalog win an overlap.
    public func activeHoliday(on date: HolidayDate, region: String) -> Holiday? {
        activeHoliday(onDay: date.dayNumber, year: date.year, region: region)
    }

    /// The holiday that is on now or comes up next -- the default preview.
    public func upcomingHoliday(from date: HolidayDate, region: String) -> Holiday? {
        let start = date.dayNumber
        for offset in 0...366 {
            let day = start + offset
            if let found = activeHoliday(onDay: day, year: HolidayDate(dayNumber: day).year, region: region) {
=======
    public var winterHolidays: [Holiday] {
        holidays.filter { $0.season == "winter" }
    }

    /// The holiday theme showing on `date`, or nil. A holiday in its own
    /// span wins a lead-in; otherwise the next holiday wins. Winter holidays
    /// can be returned as one blended theme or individually.
    public func activeHoliday(
        on date: HolidayDate,
        region: String,
        winterMode: String = "individual",
        includedWinterHolidayIDs: Set<String>? = nil
    ) -> Holiday? {
        let candidates = candidates(
            onDay: date.dayNumber,
            year: date.year,
            region: region,
            winterMode: winterMode,
            includedWinterHolidayIDs: includedWinterHolidayIDs
        )
        guard let chosen = chooseCandidate(candidates, onDay: date.dayNumber) else { return nil }
        return chosen.winter == nil ? chosen.holiday : blendedHoliday(chosen, onDay: date.dayNumber)
    }

    /// The holiday that is on now or comes up next -- the default preview.
    public func upcomingHoliday(
        from date: HolidayDate,
        region: String,
        winterMode: String = "individual",
        includedWinterHolidayIDs: Set<String>? = nil
    ) -> Holiday? {
        let start = date.dayNumber
        for offset in 0...366 {
            let day = start + offset
            let currentDate = HolidayDate(dayNumber: day)
            if let found = activeHoliday(
                on: currentDate,
                region: region,
                winterMode: winterMode,
                includedWinterHolidayIDs: includedWinterHolidayIDs
            ) {
>>>>>>> Stashed changes
                return found
            }
        }
        return nil
    }

<<<<<<< Updated upstream
=======
    /// A blended winter palette for the preview picker, independent of
    /// whether the current date is inside the winter theme window.
    public func blendedWinterHoliday(
        on date: HolidayDate,
        includedWinterHolidayIDs: Set<String>? = nil
    ) -> Holiday? {
        let ids = includedWinterHolidayIDs ?? Set(winterHolidays.map(\.id))
        let seasonYear = date.month >= 6 ? date.year : date.year - 1
        let records = winterHolidays
            .filter { ids.contains($0.id) }
            .compactMap { occurrenceRecord(of: $0, in: seasonYear) }
        guard let candidate = blendCandidate(records) else { return nil }
        return blendedHoliday(candidate, onDay: date.dayNumber)
    }

>>>>>>> Stashed changes
    /// `fr-CA` / `en_US` / `zh-Hans-CN` -> `CA` / `US` / `CN`; empty if
    /// the identifier carries no region.
    public static func region(fromLocaleIdentifier identifier: String) -> String {
        let parts = identifier.split(whereSeparator: { $0 == "-" || $0 == "_" }).dropFirst()
        let region = parts.first { $0.count == 2 && $0.allSatisfy { $0.isASCII && $0.isLetter } }
        return region.map { $0.uppercased() } ?? ""
    }

<<<<<<< Updated upstream
    private func activeHoliday(onDay dayNumber: Int, year: Int, region: String) -> Holiday? {
        holidays.first { holiday in
            guard holiday.regions?.contains(region) ?? true else { return false }
            // The neighbouring years cover windows that straddle New Year.
            return [year - 1, year, year + 1].contains { candidate in
                guard let day = occurrence(of: holiday, in: candidate) else { return false }
                return dayNumber >= day - holiday.window.before && dayNumber <= day + holiday.window.after
            }
        }
=======
    private struct OccurrenceRecord {
        var holiday: Holiday
        var first: Int
        var last: Int
        var start: Int
        var end: Int
    }

    private struct Candidate {
        var holiday: Holiday?
        var winter: [OccurrenceRecord]?
        var first: Int
        var last: Int
        var start: Int
        var end: Int
    }

    private func candidates(
        onDay dayNumber: Int,
        year: Int,
        region: String,
        winterMode: String,
        includedWinterHolidayIDs: Set<String>?
    ) -> [Candidate] {
        let ids = includedWinterHolidayIDs ?? Set(winterHolidays.map(\.id))
        let blendWinter = winterMode == "blend"
        var result: [Candidate] = []

        for candidateYear in (year - 1)...(year + 1) {
            var winterRecords: [OccurrenceRecord] = []
            for holiday in holidays {
                guard holiday.regions?.contains(region) ?? true else { continue }
                let isWinter = holiday.season == "winter"
                if isWinter && !ids.contains(holiday.id) { continue }
                guard let record = occurrenceRecord(of: holiday, in: candidateYear) else { continue }
                if isWinter && blendWinter {
                    winterRecords.append(record)
                } else if dayNumber >= record.start && dayNumber <= record.end {
                    result.append(Candidate(
                        holiday: holiday,
                        winter: nil,
                        first: record.first,
                        last: record.last,
                        start: record.start,
                        end: record.end
                    ))
                }
            }
            if blendWinter, let blend = blendCandidate(winterRecords),
               dayNumber >= blend.start && dayNumber <= blend.end {
                result.append(blend)
            }
        }
        return result
    }

    private func occurrenceRecord(of holiday: Holiday, in year: Int) -> OccurrenceRecord? {
        guard let first = occurrence(of: holiday, in: year) else { return nil }
        let last = first + max(1, holiday.duration ?? 1) - 1
        return OccurrenceRecord(
            holiday: holiday,
            first: first,
            last: last,
            start: first - holiday.window.before,
            end: last + holiday.window.after
        )
    }

    private func blendCandidate(_ records: [OccurrenceRecord]) -> Candidate? {
        guard let first = records.map(\.first).min(), let last = records.map(\.last).max(),
              let start = records.map(\.start).min(), let end = records.map(\.end).max()
        else { return nil }
        return Candidate(holiday: nil, winter: records, first: first, last: last, start: start, end: end)
    }

    private func chooseCandidate(_ candidates: [Candidate], onDay dayNumber: Int) -> Candidate? {
        let inside = candidates.filter { dayNumber >= $0.first && dayNumber <= $0.last }
        if let latest = inside.max(by: { $0.first < $1.first }) { return latest }
        let upcoming = candidates.filter { $0.first >= dayNumber }
        if let closest = upcoming.min(by: { $0.first < $1.first }) { return closest }
        return candidates.max(by: { $0.first < $1.first })
    }

    private func blendedHoliday(_ candidate: Candidate, onDay dayNumber: Int) -> Holiday? {
        guard let records = candidate.winter, let first = records.first else { return candidate.holiday }
        let ordered = records.sorted { midpoint($0) < midpoint($1) }
        var from = ordered[0]
        var to = ordered[0]
        for index in ordered.indices where dayNumber >= midpoint(ordered[index]) {
            from = ordered[index]
            to = index + 1 < ordered.count ? ordered[index + 1] : ordered[index]
        }
        let span = midpoint(to) - midpoint(from)
        let amount = from.holiday.id == to.holiday.id || span <= 0
            ? 0
            : max(0, min(1, Double(dayNumber - midpoint(from)) / Double(span)))
        let palette = Holiday.Palette(
            dark: blendedPalette(from.holiday.palette.dark, to.holiday.palette.dark, amount: amount, isDark: true),
            light: blendedPalette(from.holiday.palette.light, to.holiday.palette.light, amount: amount, isDark: false)
        )
        var holiday = first.holiday
        holiday.id = "winter"
        holiday.name = "Winter holidays"
        holiday.season = "winter"
        holiday.palette = palette
        return holiday
    }

    private func midpoint(_ record: OccurrenceRecord) -> Int {
        record.first + (record.last - record.first) / 2
    }

    private func blendedPalette(
        _ from: [String: String],
        _ to: [String: String],
        amount: Double,
        isDark: Bool
    ) -> [String: String] {
        var result: [String: String] = [:]
        for (token, fromHex) in from {
            guard let toHex = to[token], let a = UInt32(fromHex.dropFirst(), radix: 16),
                  let b = UInt32(toHex.dropFirst(), radix: 16)
            else { continue }
            result[token] = Self.hex(Self.mix(a, b, amount))
        }
        if let accent = result["accent"], let value = UInt32(accent.dropFirst(), radix: 16) {
            let safeAccent = Self.contrastSafeAccent(value, isDark: isDark)
            result["accent"] = Self.hex(safeAccent)
            let ink: UInt32 = 0x14100A
            let white: UInt32 = 0xFFFFFF
            result["accent-text"] = Self.hex(Self.contrast(safeAccent, ink) >= Self.contrast(safeAccent, white) ? ink : white)
        }
        return result
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ amount: Double) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { result, shift in
            let from = Double((a >> shift) & 0xFF)
            let to = Double((b >> shift) & 0xFF)
            return result | (UInt32((from + (to - from) * amount).rounded()) << shift)
        }
    }

    private static func hex(_ color: UInt32) -> String {
        String(format: "#%06x", color)
    }

    private static func luminance(_ color: UInt32) -> Double {
        let channels = [16, 8, 0].map { shift -> Double in
            let value = Double((color >> shift) & 0xFF) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
    }

    private static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let high = max(luminance(a), luminance(b))
        let low = min(luminance(a), luminance(b))
        return (high + 0.05) / (low + 0.05)
    }

    /// Interpolation can pass through a lower-contrast color even when both
    /// holiday endpoints pass. Keep the accent close to the blend while
    /// matching the web palette's surface contrast floor.
    private static func contrastSafeAccent(_ color: UInt32, isDark: Bool) -> UInt32 {
        let minimumLuminance = 0.405
        let maximumLuminance = 0.1154
        let current = luminance(color)
        if (isDark && current >= minimumLuminance) || (!isDark && current <= maximumLuminance) {
            return color
        }
        let target: UInt32 = isDark ? 0xFFFFFF : 0x000000
        var low = 0.0
        var high = 1.0
        for _ in 0..<18 {
            let middle = (low + high) / 2
            let candidate = Self.mix(color, target, middle)
            let passes = isDark
                ? Self.luminance(candidate) >= minimumLuminance
                : Self.luminance(candidate) <= maximumLuminance
            if passes { high = middle } else { low = middle }
        }
        return Self.mix(color, target, high)
>>>>>>> Stashed changes
    }

    /// The day number a holiday falls on in `year`, or nil for a rule this
    /// version doesn't understand.
    private func occurrence(of holiday: Holiday, in year: Int, depth: Int = 0) -> Int? {
        let rule = holiday.rule
        switch rule.type {
        case "fixed":
            guard let month = rule.month, let day = rule.day else { return nil }
            return HolidayDate(year: year, month: month, day: day).dayNumber
        case "nth-weekday":
            guard let month = rule.month, let weekday = rule.weekday, let n = rule.n else { return nil }
            let first = HolidayDate(year: year, month: month, day: 1).dayNumber
            let firstWeekday = ((first + 4) % 7 + 7) % 7 // 0 = Sunday; 1970-01-01 was a Thursday
            return first + (weekday - firstWeekday + 7) % 7 + (n - 1) * 7
        case "offset":
            guard depth < 4, let from = rule.from, let days = rule.days,
                  let base = self.holiday(id: from),
                  let baseDay = occurrence(of: base, in: year, depth: depth + 1)
            else { return nil }
            return baseDay + days
<<<<<<< Updated upstream
=======
        case "hebrew-date":
            guard rule.hebrewMonth == "Kislev", let day = rule.hebrewDay,
                  (1...30).contains(day)
            else { return nil }
            var hebrew = Calendar(identifier: .hebrew)
            let utc = TimeZone(secondsFromGMT: 0)!
            hebrew.timeZone = utc
            guard let date = hebrew.date(from: DateComponents(year: year + 3_761, month: 3, day: day))
            else { return nil }
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = utc
            let converted = HolidayDate(date, calendar: gregorian)
            return converted.year == year ? converted.dayNumber : nil
>>>>>>> Stashed changes
        default:
            return nil
        }
    }
}
