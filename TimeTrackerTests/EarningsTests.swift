import Foundation
import Testing
@testable import TimeTracker

@Suite("Earnings")
struct EarningsTests {
    @Test("Whole hours at the default rate")
    func wholeHours() {
        #expect(Earnings.amount(for: 8 * 3600, hourlyRate: 100) == Decimal(800))
    }

    @Test("Partial hours are rounded to cents")
    func partialHours() {
        // 1h20m at $95/hr = $126.6666… → $126.67
        #expect(Earnings.amount(for: 80 * 60, hourlyRate: 95) == Decimal(string: "126.67"))
    }

    @Test("Zero and negative inputs earn nothing")
    func degenerate() {
        #expect(Earnings.amount(for: 0, hourlyRate: 100) == 0)
        #expect(Earnings.amount(for: -3600, hourlyRate: 100) == 0)
        #expect(Earnings.amount(for: 3600, hourlyRate: 0) == 0)
    }

    @Test("Summing per-day earnings matches the week total within a cent")
    func perDayVersusTotal() {
        // Three days that each round, against the total of the same time.
        let days: [TimeInterval] = [80 * 60, 80 * 60, 80 * 60]
        let perDay = days.reduce(Decimal(0)) { $0 + Earnings.amount(for: $1, hourlyRate: 95) }
        let total = Earnings.amount(for: days.reduce(0, +), hourlyRate: 95)

        #expect(abs(perDay - total) <= Decimal(string: "0.02")!)
    }

    @Test("CSV text is an unformatted two-decimal number")
    func csvText() {
        #expect(Earnings.csvText(Decimal(string: "1234.5")!) == "1234.50")
        #expect(Earnings.csvText(0) == "0.00")
    }
}

@Suite("Hourly rate")
struct HourlyRateTests {
    @Test("Defaults to 100")
    func defaultRate() {
        #expect(HourlyRate.defaultValue == 100)
    }

    nonisolated static let inputs: [(text: String, expected: Double?)] = [
        ("120", 120),
        ("120.50", 120.5),
        ("$120.50", 120.5),
        ("  97.25  ", 97.25),
        ("1,250", 1250),
        ("", nil),
        ("abc", nil),
    ]

    @Test("Parses money-ish input and rejects junk", arguments: inputs)
    func parsing(text: String, expected: Double?) {
        let parsed = HourlyRate.parse(text, locale: Locale(identifier: "en_US"))
        if let expected {
            #expect(parsed == expected)
        } else {
            #expect(parsed == nil)
        }
    }

    @Test("A comma decimal separator is honoured in locales that use one")
    func germanSeparator() {
        #expect(HourlyRate.parse("120,50", locale: Locale(identifier: "de_DE")) == 120.5)
    }

    @Test("Display drops cents for whole rates and keeps them otherwise")
    func display() {
        let us = Locale(identifier: "en_US")
        #expect(HourlyRate.text(100, locale: us) == "$100/hr")
        #expect(HourlyRate.text(97.5, locale: us) == "$97.50/hr")
    }

    @Test("Editable text has no currency symbol or grouping")
    func editable() {
        let us = Locale(identifier: "en_US")
        #expect(HourlyRate.editableText(1250, locale: us) == "1250")
        #expect(HourlyRate.editableText(97.5, locale: us) == "97.5")
    }
}
