//
//  AccessibilityTests.swift
//  AquaShieldTests
//
//  WCAG AA contrast for text colors (4.5:1) and icon colors (3:1) on every background, in light and dark,
//  and the spoken summary for the dashboard's mini trend line.
//

import XCTest
@testable import AquaShield

final class AccessibilityTests: XCTestCase {

    // MARK: Contrast

    /// WCAG 2.1 relative luminance of a 0xRRGGBB color.
    private func luminance(_ hex: UInt32) -> Double {
        func channel(_ value: UInt32) -> Double {
            let c = Double(value) / 255
            return c <= 0.039_28 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(hex >> 16 & 0xFF) + 0.7152 * channel(hex >> 8 & 0xFF) + 0.0722 * channel(hex & 0xFF)
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    // Light / dark values of the tokens (Assets.xcassets and DSTokens / Modernist).
    private let backgrounds: [(String, UInt32, UInt32)] = [
        ("ground", 0xE6DDCE, 0x17130E), ("surface", 0xF2ECE2, 0x231E19),
        ("surfaceRaised", 0xEBE3D6, 0x2B251F), ("tabBar", 0xDFD6C8, 0x130F0A),
    ]
    private let textColors: [(String, UInt32, UInt32)] = [
        ("textPrimary", 0x201E1D, 0xF1EDE6), ("textSecondary", 0x554B42, 0xB3A99E),
        ("statusSafe", 0x1B693F, 0x60BB83), ("statusWatch", 0x884F0C, 0xF2A65A),
        ("statusDanger / overText", 0xBA0C09, 0xFF7F6E), ("brandPrimary", 0x5B4330, 0xD9BF9F),
    ]
    private let iconColors: [(String, UInt32, UInt32)] = [
        ("excellent", 0x1B693F, 0x60BB83), ("good", 0x4F7330, 0x9EC773), ("fair", 0x8F6A00, 0xEEC05B),
        ("poor", 0xB35A00, 0xF59145), ("unsafe", 0xBA0C09, 0xFF7F6E), ("over", 0xCC291F, 0xF75F4F),
    ]

    func testTextColorsMeetAAOnEveryBackground() {
        for (fg, fgLight, fgDark) in textColors {
            for (bg, bgLight, bgDark) in backgrounds {
                XCTAssertGreaterThanOrEqual(contrast(fgLight, bgLight), 4.5, "\(fg) on \(bg), light")
                XCTAssertGreaterThanOrEqual(contrast(fgDark, bgDark), 4.5, "\(fg) on \(bg), dark")
            }
        }
    }

    func testIconColorsMeetNonTextContrast() {
        for (fg, fgLight, fgDark) in iconColors {
            for (bg, bgLight, bgDark) in backgrounds {
                XCTAssertGreaterThanOrEqual(contrast(fgLight, bgLight), 3, "\(fg) on \(bg), light")
                XCTAssertGreaterThanOrEqual(contrast(fgDark, bgDark), 3, "\(fg) on \(bg), dark")
            }
        }
    }

    // MARK: Chart summaries

    func testMiniTrendSummaryDescribesTheLine() throws {
        let older = LabResult(date: Date(timeIntervalSince1970: 1_700_000_000))
        older.arsenicPPB = 8
        let newer = LabResult(date: Date(timeIntervalSince1970: 1_750_000_000))
        newer.arsenicPPB = 12
        let summary = try XCTUnwrap(MiniTrend.summary(results: [newer, older]))
        XCTAssertTrue(summary.contains("Arsenic"), summary)
        XCTAssertTrue(summary.contains("12"), summary)
        XCTAssertTrue(summary.contains("above"), summary)
        XCTAssertTrue(summary.contains("up from 8"), summary)
    }

    func testMiniTrendSummaryIsNilWithNoResults() {
        XCTAssertNil(MiniTrend.summary(results: []))
    }
}
