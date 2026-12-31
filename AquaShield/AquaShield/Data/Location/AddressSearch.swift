//
//  AddressSearch.swift
//  AquaShield
//
//  Address autocomplete (MKLocalSearchCompleter) and lookup (MKLocalSearch), biased to North Carolina.
//  The typed text goes to Apple only; the chosen address and its coordinates are stored on this phone.
//

import MapKit
import Observation

@MainActor
@Observable
final class AddressSearch: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var suggestions: [MKLocalSearchCompletion] = []
    private(set) var isSearching = false
    /// Why the last search or lookup didn't work, shown under the field. Nil when fine.
    private(set) var problem: Problem?

    nonisolated enum Problem: Equatable, Sendable {
        /// Apple Maps couldn't be reached (no connection, airplane mode, server busy).
        case offline
        /// Reached Apple Maps, but no matching address.
        case notFound

        var message: String {
            switch self {
            case .offline:
                String(localized: "Can't reach Apple Maps. Check your connection, or choose your county instead.")
            case .notFound:
                String(localized: "We couldn't find that address. Check the spelling, or choose your county instead.")
            }
        }

        var symbol: String {
            switch self {
            case .offline: "wifi.slash"
            case .notFound: "mappin.slash"
            }
        }

        /// Network-type errors (anywhere in the underlying-error chain) are "offline"; anything else is "not found".
        nonisolated static func classify(_ error: Error?) -> Problem {
            var current = error.map { $0 as NSError }
            while let nsError = current {
                if nsError.domain == NSURLErrorDomain { return .offline }
                if nsError.domain == MKError.errorDomain,
                   [MKError.Code.serverFailure, .loadingThrottled].map({ Int($0.rawValue) }).contains(nsError.code) {
                    return .offline
                }
                current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
            }
            return .notFound
        }
    }

    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    /// About North Carolina.
    static let ncRegion = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 35.5, longitude: -79.4),
                                             span: MKCoordinateSpan(latitudeDelta: 4, longitudeDelta: 9))

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
        completer.region = Self.ncRegion
    }

    var query: String = "" {
        didSet {
            let trimmed = query.trimmingCharacters(in: .whitespaces)
            problem = nil
            if trimmed.count < 3 { suggestions = [] } else { completer.queryFragment = trimmed }
        }
    }

    /// The coordinates and full address for a suggestion.
    func resolve(_ suggestion: MKLocalSearchCompletion) async -> (address: String, coordinate: CLLocationCoordinate2D)? {
        isSearching = true
        problem = nil
        defer { isSearching = false }
        let request = MKLocalSearch.Request(completion: suggestion)
        request.region = Self.ncRegion
        let item: MKMapItem
        do {
            guard let first = try await MKLocalSearch(request: request).start().mapItems.first else {
                problem = .notFound
                return nil
            }
            item = first
        } catch {
            problem = Problem.classify(error)
            return nil
        }
        let address = [suggestion.title, suggestion.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
        return (address, item.location.coordinate)
    }

    // The completer calls back on the main thread (it was created there), so assumeIsolated is safe.
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated {
            self.suggestions = Array(completer.results.prefix(5))
            self.problem = nil
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        let problem = Problem.classify(error)
        MainActor.assumeIsolated {
            self.suggestions = []
            self.problem = problem
        }
    }
}
