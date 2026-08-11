import Foundation

/// The user's hourly rate: where it is stored, and how it is shown and parsed.
enum HourlyRate {
    /// `UserDefaults` key backing the `@AppStorage` in ``HourlyRateField``.
    static let storageKey = "hourlyRate"

    /// Used until the user edits the rate.
    static let defaultValue: Double = 100

    /// The currency to display in — the user's locale, falling back to USD.
    static func currencyCode(for locale: Locale = .current) -> String {
        locale.currency?.identifier ?? "USD"
    }

    /// e.g. `$100/hr`, or `$97.50/hr` when the rate has cents.
    static func text(_ rate: Double, locale: Locale = .current) -> String {
        let amount = rate.formatted(
            .currency(code: currencyCode(for: locale))
                .precision(.fractionLength(rate == rate.rounded() ? 0 : 2))
                .locale(locale)
        )
        return "\(amount)/hr"
    }

    /// The plain number shown while editing, without a currency symbol.
    static func editableText(_ rate: Double, locale: Locale = .current) -> String {
        rate.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(locale))
    }

    /// Parses user input, tolerating a currency symbol, spaces, grouping
    /// separators, and either decimal separator.
    ///
    /// Returns `nil` for anything unparseable or negative, so callers can keep
    /// the previous rate rather than storing nonsense.
    static func parse(_ input: String, locale: Locale = .current) -> Double? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.isLenient = true

        let symbols = CharacterSet(charactersIn: "0123456789").union(
            CharacterSet(charactersIn: (locale.decimalSeparator ?? ".") + (locale.groupingSeparator ?? ","))
        )
        let digitsOnly = String(trimmed.unicodeScalars.filter { symbols.contains($0) })

        let value = formatter.number(from: digitsOnly)?.doubleValue
            ?? Double(digitsOnly.replacingOccurrences(of: ",", with: "."))
        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }
}

/// Money earned for a span of tracked time.
enum Earnings {
    /// `duration × rate`, rounded to cents.
    ///
    /// Uses `Decimal` so repeated totals do not drift the way binary floating
    /// point does, and rounds half-up the way an invoice would.
    static func amount(for duration: TimeInterval, hourlyRate: Double) -> Decimal {
        guard duration > 0, hourlyRate > 0 else { return 0 }
        let hours = Decimal(duration) / 3600
        var raw = hours * Decimal(hourlyRate)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .plain)
        return rounded
    }

    static func text(_ amount: Decimal, locale: Locale = .current) -> String {
        amount.formatted(.currency(code: HourlyRate.currencyCode(for: locale)).locale(locale))
    }

    /// Unformatted `0.00` string for CSV, so spreadsheets read it as a number.
    static func csvText(_ amount: Decimal) -> String {
        amount.formatted(
            .number.precision(.fractionLength(2)).grouping(.never)
                .locale(Locale(identifier: "en_US_POSIX"))
        )
    }
}
