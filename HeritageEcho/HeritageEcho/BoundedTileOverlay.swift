import MapKit
import CoreLocation

class BoundedTileOverlay: MKTileOverlay {
    let centerCoordinate: CLLocationCoordinate2D
    let limitRadiusInMeters: Double = 2500.0
    
    init(urlTemplate: String, center: CLLocationCoordinate2D) {
        self.centerCoordinate = center
        super.init(urlTemplate: urlTemplate)
    }
    
    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let tileRect = rect(for: path)

        let centerMapPoint = MKMapPoint(centerCoordinate)
        let metersPerMapPoint = MKMetersPerMapPointAtLatitude(centerCoordinate.latitude)
        let limitSizeInMapPoints = limitRadiusInMeters * 2 / metersPerMapPoint
        
        let boundingMapRect = MKMapRect(
            x: centerMapPoint.x - (limitSizeInMapPoints / 2),
            y: centerMapPoint.y - (limitSizeInMapPoints / 2),
            width: limitSizeInMapPoints,
            height: limitSizeInMapPoints
        )
        
        if tileRect.intersects(boundingMapRect) {
            super.loadTile(at: path, result: result)
        } else {
            result(nil, nil)
        }
    }
    
    private func rect(for path: MKTileOverlayPath) -> MKMapRect {
        let maxSpace = MKMapRect.world.size.width
        let totalTilesAtZoom = pow(2.0, Double(path.z))
        let tileSize = maxSpace / totalTilesAtZoom
        
        let x = Double(path.x) * tileSize
        let y = Double(path.y) * tileSize
        
        return MKMapRect(x: x, y: y, width: tileSize, height: tileSize)
    }
}
