//
//  AreaLookup.swift
//  AquaShield
//

import CoreLocation
import Foundation
import MapKit

/// A tract the user picked, by address, current location, or (later) the map.
struct AreaSelection: Identifiable, Hashable {
    let id = UUID()
    let tract: Tract
    let coordinate: CLLocationCoordinate2D
    /// What to call this place, e.g. "123 Main St, Monroe". Held in memory only until the user saves My Well.
    let placeName: String

    static func == (lhs: AreaSelection, rhs: AreaSelection) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum AreaLookupError: LocalizedError {
    case emptyAddress
    case addressNotFound
    case outsideNC
    case network
    case locationDenied
    case locationUnavailable

    var errorDescription: String? {
        switch self {
        case .emptyAddress:
            String(localized: "Type an address, city or ZIP code first.")
        case .addressNotFound:
            String(localized: "We couldn't find that address. Try including the town and \"NC\", for example \"123 Main St, Monroe, NC\".")
        case .outsideNC:
            String(localized: "That location is outside North Carolina. \(AppName.display) only has well data for North Carolina.")
        case .network:
            String(localized: "We couldn't look up that address. Check your internet connection and try again.")
        case .locationDenied:
            String(localized: "Location access is off for \(AppName.display). You can turn it on in Settings, or type an address instead.")
        case .locationUnavailable:
            String(localized: "We couldn't find your location right now. Try again, or type an address instead.")
        }
    }
}

enum AreaLookup {
    static func lookup(address: String, in db: TractDatabase) async throws -> AreaSelection {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AreaLookupError.emptyAddress }

        // MapKit geocoding, biased toward North Carolina.
        guard let request = MKGeocodingRequest(addressString: trimmed) else { throw AreaLookupError.emptyAddress }
        request.region = AddressSearch.ncRegion
        let items: [MKMapItem]
        do {
            items = try await request.mapItems
        } catch {
            throw AddressSearch.Problem.classify(error) == .offline ? AreaLookupError.network : AreaLookupError.addressNotFound
        }
        guard let item = items.first else { throw AreaLookupError.addressNotFound }
        return try await selection(at: item.location.coordinate, placeName: name(for: item) ?? trimmed, in: db)
    }

    static func lookupCurrentLocation(using fetcher: LocationFetcher, in db: TractDatabase) async throws -> AreaSelection {
        let location: CLLocation
        do {
            location = try await fetcher.currentLocation()
        } catch LocationFetcher.LocationError.denied {
            throw AreaLookupError.locationDenied
        } catch {
            throw AreaLookupError.locationUnavailable
        }
        return try await selection(at: location.coordinate, placeName: String(localized: "Your current location"), in: db)
    }

    /// The point-in-polygon test runs off the main thread.
    static func selection(at coordinate: CLLocationCoordinate2D, placeName: String,
                          in db: TractDatabase) async throws -> AreaSelection {
        guard let tract = await db.tractOffMain(containing: coordinate) else { throw AreaLookupError.outsideNC }
        return AreaSelection(tract: tract, coordinate: coordinate, placeName: placeName)
    }

    /// "123 Main St, Cary" style: the short address, else the place name.
    private static func name(for item: MKMapItem) -> String? {
        let short = item.address?.shortAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let short, !short.isEmpty { return short }
        return item.name
    }
}
