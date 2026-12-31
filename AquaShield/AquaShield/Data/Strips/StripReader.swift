//
//  StripReader.swift
//  AquaShield
//
//  Feature 3: test-strip camera screening. The user photographs a dipped strip beside the color chart on its
//  bottle, taps a pad, then taps that row's chart squares. Matching happens in CIELAB (closer to how eyes see
//  color than RGB), so any brand works and no chart colors are guessed. Screening only, never a lab result.
//

import Foundation

nonisolated struct RGBColor: Codable, Sendable, Equatable {
    var r: Double, g: Double, b: Double  // 0...1, sRGB

    /// CIELAB (D65). Lab distance ≈ perceived difference; ~2.3 is just noticeable.
    var lab: (l: Double, a: Double, b: Double) {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (R, G, B) = (lin(r), lin(g), lin(self.b))
        let x = (0.4124 * R + 0.3576 * G + 0.1805 * B) / 0.95047
        let y = (0.2126 * R + 0.7152 * G + 0.0722 * B) / 1.0
        let z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16 / 116 }
        let (fx, fy, fz) = (f(x), f(y), f(z))
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    func distance(to other: RGBColor) -> Double {
        let p = lab, q = other.lab
        return ((p.l - q.l) * (p.l - q.l) + (p.a - q.a) * (p.a - q.a) + (p.b - q.b) * (p.b - q.b)).squareRoot()
    }
}

nonisolated enum StripParameter: String, CaseIterable, Codable, Sendable, Identifiable {
    case pH, hardness, freeChlorine, totalChlorine, nitrate, nitrite, lead, copper, iron, alkalinity
    var id: String { rawValue }

    var name: String {
        switch self {
        case .pH: String(localized: "pH")
        case .hardness: String(localized: "Hardness")
        case .freeChlorine: String(localized: "Free chlorine")
        case .totalChlorine: String(localized: "Total chlorine")
        case .nitrate: String(localized: "Nitrate")
        case .nitrite: String(localized: "Nitrite")
        case .lead: String(localized: "Lead")
        case .copper: String(localized: "Copper")
        case .iron: String(localized: "Iron")
        case .alkalinity: String(localized: "Alkalinity")
        }
    }

    var unit: String {
        switch self {
        case .pH: ""
        case .hardness, .alkalinity: "mg/L"
        case .freeChlorine, .totalChlorine, .nitrate, .nitrite, .copper, .iron: "mg/L"
        case .lead: "ppb"
        }
    }

    /// A screening reading at or past this means "get a lab test". Half the limit for nitrate/nitrite (strips are
    /// imprecise), any lead, outside 6.5–8.5 for pH.
    func isHigh(_ value: Double) -> Bool {
        switch self {
        case .pH: value < 6.5 || value > 8.5
        case .hardness: value > 180
        case .freeChlorine, .totalChlorine: value > 4
        case .nitrate: value >= 5
        case .nitrite: value >= 0.5
        case .lead: value > 0
        case .copper: value >= 1.3
        case .iron: value > 0.3
        case .alkalinity: false
        }
    }
}

/// One chart square the user tapped, with the value printed under it.
nonisolated struct ChartSwatch: Codable, Sendable, Equatable {
    var value: Double
    var color: RGBColor
}

nonisolated struct StripReading: Codable, Sendable, Equatable {
    let parameter: StripParameter
    /// Interpolated between the two closest chart squares.
    let estimate: Double
    /// The single closest chart square's value.
    let nearestValue: Double
    /// Lab distance to the closest square. Over `unclearDistance` the pad didn't match the chart well.
    let distance: Double

    static let unclearDistance = 15.0
    var isUnclear: Bool { distance > Self.unclearDistance }
    var isHigh: Bool { parameter.isHigh(estimate) }
}

nonisolated enum StripReader {
    /// Reads a pad against the chart squares for its row. Needs at least two squares.
    static func read(pad: RGBColor, chart: [ChartSwatch], parameter: StripParameter) -> StripReading? {
        let sorted = chart.sorted { $0.value < $1.value }
        guard sorted.count >= 2 else { return nil }
        let ranked = sorted.map { ($0, pad.distance(to: $0.color)) }.sorted { $0.1 < $1.1 }
        let nearest = ranked[0]
        // Interpolate along the chart between the nearest square and its closer neighbor.
        guard let i = sorted.firstIndex(of: nearest.0) else { return nil }
        let neighbors = [i - 1, i + 1].filter { sorted.indices.contains($0) }
        let other = neighbors.map { (sorted[$0], pad.distance(to: sorted[$0].color)) }.min { $0.1 < $1.1 }
        var estimate = nearest.0.value
        if let other, nearest.1 + other.1 > 0 {
            let weight = nearest.1 / (nearest.1 + other.1)  // 0 = exactly the nearest square
            estimate = nearest.0.value + (other.0.value - nearest.0.value) * weight
        }
        return StripReading(parameter: parameter, estimate: estimate, nearestValue: nearest.0.value, distance: nearest.1)
    }
}

/// Known samples read with the strip reader, to measure accuracy honestly before claiming any.
nonisolated struct StripValidationSample: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    let parameter: StripParameter
    let knownValue: Double
    let readValue: Double
    /// Within one chart square of the known value.
    let withinOneStep: Bool
}

nonisolated enum StripValidation {
    static let requiredSamples = 20
    static let storageKey = "stripValidationSamples"

    /// "Within one step" uses the chart squares around the known value.
    static func withinOneStep(known: Double, read: Double, chartValues: [Double]) -> Bool {
        let values = chartValues.sorted()
        guard let k = values.indices.min(by: { abs(values[$0] - known) < abs(values[$1] - known) }),
              let r = values.indices.min(by: { abs(values[$0] - read) < abs(values[$1] - read) }) else { return false }
        return abs(k - r) <= 1
    }

    /// The honest accuracy line shown in the UI.
    static func statement(_ samples: [StripValidationSample]) -> String {
        if samples.count < requiredSamples {
            return String(localized: "Not yet validated: checked against \(samples.count) of \(requiredSamples) known samples. Treat any reading as a rough guess.")
        }
        let hits = samples.filter(\.withinOneStep).count
        let percent = Int((Double(hits) / Double(samples.count) * 100).rounded())
        return String(localized: "Matched the known value within one chart square in \(hits) of \(samples.count) test samples (\(percent)%).")
    }

    static var screeningLabel: String {
        String(localized: "Screening only — this is not a lab result. If anything reads high, get a lab test.")
    }

    static var cannotDetect: String {
        String(localized: "Strips can't detect PFAS, VOCs (solvents and fuels), radon, uranium or other radioactivity. Only a lab can.")
    }
}
