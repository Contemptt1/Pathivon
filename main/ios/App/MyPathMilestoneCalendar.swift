import Foundation

// MARK: - My Path milestone calendar (simulator remodel S4, plan §8)
//
// A generic US academic calendar expressed as hand-tuned named constants — NO
// per-school data (per-school calendars are explicitly out of scope, plan §12).
// It answers one question for the living dashboard: "is a milestone window open
// on this date, and which one?" — so the check-in card (§6·4) can surface.
//
// DETERMINISM: every function takes an injected `Date` and `Calendar`; nothing
// here ever calls `Date()` internally. Same date + same calendar → same result,
// always. The caller (AppSession / the UI slice) supplies "today" at the edge.
//
// HONEST PSYCHOLOGY: a window simply opens and closes. There is no streak, no
// "you missed it" state, no nag — a passed window just isn't open anymore.

/// One milestone window in the academic year (plan §8). Non-overlapping by
/// construction, so at most one window is open on any given date.
struct MyPathMilestoneWindow: Equatable, Identifiable {

    /// The six generic academic-calendar moments. Ranges are hand-tuned
    /// constants (month/day), deliberately generic across US institutions.
    enum Kind: String, CaseIterable, Codable, Equatable {
        case semesterStart        // late Aug – mid Sep
        case registrationFall     // Oct – Nov (register for spring)
        case semesterEndFall      // December
        case registrationSpring   // Mar – Apr (register for next fall)
        case semesterEndSpring    // May
        case summerMidpoint       // mid-summer reflection

        /// Stable slug used to build the deterministic `windowID`.
        var slug: String {
            switch self {
            case .semesterStart:      return "semester-start-fall"
            case .registrationFall:   return "registration-fall"
            case .semesterEndFall:    return "semester-end-fall"
            case .registrationSpring: return "registration-spring"
            case .semesterEndSpring:  return "semester-end-spring"
            case .summerMidpoint:     return "summer-midpoint"
            }
        }

        var displayName: String {
            switch self {
            case .semesterStart:      return "Start of semester"
            case .registrationFall:   return "Fall registration season"
            case .semesterEndFall:    return "End of the fall semester"
            case .registrationSpring: return "Spring registration season"
            case .semesterEndSpring:  return "End of the spring semester"
            case .summerMidpoint:     return "Mid-summer check-in"
            }
        }

        /// A terse label for the trend line's x-axis (plan §6·3), where full
        /// display names would crowd. Deliberately compact.
        var shortDisplayName: String {
            switch self {
            case .semesterStart:      return "Fall start"
            case .registrationFall:   return "Fall reg."
            case .semesterEndFall:    return "Fall end"
            case .registrationSpring: return "Spring reg."
            case .semesterEndSpring:  return "Spring end"
            case .summerMidpoint:     return "Summer"
            }
        }

        /// Inclusive first day of the window (month, day).
        fileprivate var start: (month: Int, day: Int) {
            switch self {
            case .semesterStart:      return (8, 20)
            case .registrationFall:   return (10, 15)
            case .semesterEndFall:    return (12, 1)
            case .registrationSpring: return (3, 15)
            case .semesterEndSpring:  return (5, 1)
            case .summerMidpoint:     return (7, 1)
            }
        }

        /// EXCLUSIVE end day of the window (month, day) — the day AFTER the last
        /// day the window is open. Kept within a single calendar year for every
        /// window (none wrap Dec 31).
        fileprivate var endExclusive: (month: Int, day: Int) {
            switch self {
            case .semesterStart:      return (9, 16)   // through Sep 15
            case .registrationFall:   return (11, 16)  // through Nov 15
            case .semesterEndFall:    return (12, 21)  // through Dec 20
            case .registrationSpring: return (4, 16)   // through Apr 15
            case .semesterEndSpring:  return (5, 21)   // through May 20
            case .summerMidpoint:     return (7, 16)   // through Jul 15
            }
        }

        /// True for windows that fall in the SPRING half of the academic year
        /// (calendar year = academic-start-year + 1). Fall-half windows use the
        /// academic-start-year directly.
        fileprivate var isSpringHalf: Bool {
            switch self {
            case .semesterStart, .registrationFall, .semesterEndFall:
                return false
            case .registrationSpring, .semesterEndSpring, .summerMidpoint:
                return true
            }
        }
    }

    let kind: Kind
    /// Deterministic identity from kind + calendar year, e.g. "registration-fall-2026".
    let windowID: String
    let displayName: String
    /// Inclusive start instant (00:00 of the first day).
    let start: Date
    /// EXCLUSIVE end instant (00:00 of the day after the last day).
    let end: Date

    var id: String { windowID }

    /// Whether the window is open on `date`: `start <= date < end`.
    func contains(_ date: Date) -> Bool {
        date >= start && date < end
    }

    /// Resolve a stored `windowID` (`"<kind-slug>-<year>"`) back to its `Kind` by
    /// matching the slug prefix. Deterministic; nil for an unrecognized id (the
    /// trend line then falls back to a neutral label rather than crashing).
    static func kind(forWindowID windowID: String) -> Kind? {
        Kind.allCases.first { windowID.hasPrefix($0.slug + "-") }
    }

    /// The terse trend-axis label for a stored `windowID` (plan §6·3). Falls back
    /// to a neutral "Check-in" for any id that doesn't resolve to a known kind.
    static func shortLabel(forWindowID windowID: String) -> String {
        kind(forWindowID: windowID)?.shortDisplayName ?? "Check-in"
    }
}

/// The generic academic calendar. Stateless; all inputs injected.
struct MyPathMilestoneCalendar {

    /// The default calendar used when a caller does not inject one. Gregorian so
    /// month/day arithmetic is stable and reproducible in tests.
    static let defaultCalendar = Calendar(identifier: .gregorian)

    init() {}

    // MARK: Academic-year framing

    /// The academic-year START year for a date: an academic year runs from
    /// August of year Y through the following summer, so any date in Jan–Jul
    /// belongs to the academic year that began the previous August.
    private func academicStartYear(for date: Date, calendar: Calendar) -> Int {
        let comps = calendar.dateComponents([.year, .month], from: date)
        let year = comps.year ?? 0
        let month = comps.month ?? 1
        return month >= 8 ? year : year - 1
    }

    private func makeDate(year: Int, monthDay: (month: Int, day: Int), calendar: Calendar) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = monthDay.month
        comps.day = monthDay.day
        comps.hour = 0
        comps.minute = 0
        comps.second = 0
        // Fail-safe: an unconstructable date collapses to distantPast, which can
        // never contain a real "today" — the window simply never opens.
        return calendar.date(from: comps) ?? .distantPast
    }

    private func window(_ kind: MyPathMilestoneWindow.Kind, academicStartYear: Int, calendar: Calendar) -> MyPathMilestoneWindow {
        let year = kind.isSpringHalf ? academicStartYear + 1 : academicStartYear
        return MyPathMilestoneWindow(
            kind: kind,
            windowID: "\(kind.slug)-\(year)",
            displayName: kind.displayName,
            start: makeDate(year: year, monthDay: kind.start, calendar: calendar),
            end: makeDate(year: year, monthDay: kind.endExclusive, calendar: calendar)
        )
    }

    // MARK: Public API

    /// All six windows for the academic year containing `date`, ordered by start.
    /// Unfiltered — see `relevantWindows(...)` for graduation/standing refinement.
    func windows(forAcademicYearContaining date: Date, calendar: Calendar = MyPathMilestoneCalendar.defaultCalendar) -> [MyPathMilestoneWindow] {
        let startYear = academicStartYear(for: date, calendar: calendar)
        return MyPathMilestoneWindow.Kind.allCases
            .map { window($0, academicStartYear: startYear, calendar: calendar) }
            .sorted { $0.start < $1.start }
    }

    /// The window open on `date`, or nil (between windows). Applies the same
    /// graduation/standing refinement as `relevantWindows` so a window that does
    /// not matter for this student is never surfaced.
    func openWindow(
        on date: Date,
        calendar: Calendar = MyPathMilestoneCalendar.defaultCalendar,
        standing: String? = nil,
        graduationYear: Int? = nil
    ) -> MyPathMilestoneWindow? {
        relevantWindows(
            forAcademicYearContaining: date,
            calendar: calendar,
            standing: standing,
            graduationYear: graduationYear
        ).first { $0.contains(date) }
    }

    /// Windows for the academic year, filtered to those that actually matter for
    /// this student given `graduationYear` / `standing` (plan §8).
    ///
    /// REFINEMENT RULE (kept deliberately simple and honest):
    /// A *spring registration* window registers for the FOLLOWING fall term. If a
    /// student is graduating this spring, that fall never happens for them, so the
    /// spring-registration window does not matter and is dropped. We detect that
    /// case two ways, most-authoritative first:
    ///   1. `graduationYear` equals this academic year's spring calendar year, or
    ///   2. no `graduationYear` is known but `standing` names a final-year senior.
    /// Everything else (semester start/end, fall registration, summer midpoint)
    /// always matters and is kept. Absent both inputs, nothing is filtered — we
    /// never guess a student out of a window.
    func relevantWindows(
        forAcademicYearContaining date: Date,
        calendar: Calendar = MyPathMilestoneCalendar.defaultCalendar,
        standing: String? = nil,
        graduationYear: Int? = nil
    ) -> [MyPathMilestoneWindow] {
        let startYear = academicStartYear(for: date, calendar: calendar)
        let springYear = startYear + 1
        var windows = self.windows(forAcademicYearContaining: date, calendar: calendar)

        let graduatingThisSpring = graduationYear == springYear
        let finalYearSeniorWithoutGradYear = graduationYear == nil && Self.standingIsFinalYearSenior(standing)

        if graduatingThisSpring || finalYearSeniorWithoutGradYear {
            windows.removeAll { $0.kind == .registrationSpring }
        }
        return windows
    }

    /// Heuristic: does the standing string name a graduating-year senior? Matches
    /// the existing engine's standing checks (`Senior` / `Fifth-year`).
    private static func standingIsFinalYearSenior(_ standing: String?) -> Bool {
        guard let standing else { return false }
        return standing.contains("Senior") || standing.contains("Fifth-year")
    }
}
