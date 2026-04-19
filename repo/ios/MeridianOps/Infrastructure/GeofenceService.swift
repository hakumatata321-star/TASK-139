import Foundation
import CoreLocation

// MARK: - GeofenceService

final class GeofenceService {
    static let shared = GeofenceService()
    private init() {}

    // MARK: - Haversine Distance

    /// Computes the great-circle distance between two coordinates using the
    /// Haversine formula. Returns the result in **feet**.
    func distanceFeet(from: CLLocationCoordinate2D,
                      to: CLLocationCoordinate2D) -> Double {
        let earthRadiusFeet: Double = 20_902_231  // mean Earth radius in feet

        let lat1 = from.latitude  * .pi / 180
        let lat2 = to.latitude    * .pi / 180
        let dLat = (to.latitude  - from.latitude)  * .pi / 180
        let dLon = (to.longitude - from.longitude) * .pi / 180

        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1) * cos(lat2)
            * sin(dLon / 2) * sin(dLon / 2)

        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadiusFeet * c
    }

    // MARK: - Site Validation

    /// Checks whether `coordinate` falls within any active site's geofence radius.
    ///
    /// - Parameters:
    ///   - coordinate: The coordinate to test.
    ///   - sites: The collection of `Site` objects to check against.
    /// - Returns: A tuple containing:
    ///   - `isWithin`: `true` if the coordinate is inside at least one site's radius.
    ///   - `nearestSite`: The `Site` whose centre is closest to `coordinate`, or
    ///     `nil` if `sites` is empty.
    ///   - `distanceFeet`: Distance to the nearest site's centre (feet).
    func validate(coordinate: CLLocationCoordinate2D,
                  sites: [Site]) -> (isWithin: Bool, nearestSite: Site?, distanceFeet: Double) {
        guard !sites.isEmpty else {
            return (isWithin: false, nearestSite: nil, distanceFeet: .greatestFiniteMagnitude)
        }

        var nearestSite: Site?
        var nearestDistance = Double.greatestFiniteMagnitude

        for site in sites where site.isActive {
            let siteCoord = CLLocationCoordinate2D(latitude: site.latitude,
                                                   longitude: site.longitude)
            let dist = distanceFeet(from: coordinate, to: siteCoord)
            if dist < nearestDistance {
                nearestDistance = dist
                nearestSite     = site
            }
        }

        // Determine containment using the nearest site's radius.
        let isWithin: Bool
        if let nearest = nearestSite {
            isWithin = nearestDistance <= nearest.radiusFeet
        } else {
            isWithin = false
        }

        return (isWithin: isWithin, nearestSite: nearestSite, distanceFeet: nearestDistance)
    }
}
