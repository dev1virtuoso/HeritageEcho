import SwiftUI
import MapKit
import CoreLocation
import Combine

struct GeoJSONCollection: Decodable {
    let type: String?
    let name: String
    let features: [HeritageFeature]?
}

struct HeritageFeature: Decodable, Identifiable {
    var id = UUID()
    let type: String?
    let geometry: GeometryData?
    let properties: MonumentProperties
    
    enum CodingKeys: String, CodingKey {
        case type, geometry, properties
    }
}

struct GeometryData: Decodable {
    let type: String?
    
    var centerCoordinate: CLLocationCoordinate2D {
        return parsedCoordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)
    }
    
    private var parsedCoordinate: CLLocationCoordinate2D?
    
    enum CodingKeys: String, CodingKey {
        case type, coordinates
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.type = try container.decodeIfPresent(String.self, forKey: .type)
        
        guard let type = type else { return }
        
        if type == "Point" {
            if let pointCoords = try container.decodeIfPresent([Double].self, forKey: .coordinates),
               pointCoords.count >= 2 {
                self.parsedCoordinate = CLLocationCoordinate2D(latitude: pointCoords[1], longitude: pointCoords[0])
            }
        } else if type == "Polygon" {
            if let polygonCoords = try container.decodeIfPresent([[[Double]]].self, forKey: .coordinates),
               let points = polygonCoords.first, !points.isEmpty {
                var totalLatitude: Double = 0
                var totalLongitude: Double = 0
                
                for point in points where point.count >= 2 {
                    totalLongitude += point[0]
                    totalLatitude += point[1]
                }
                
                self.parsedCoordinate = CLLocationCoordinate2D(
                    latitude: totalLatitude / Double(points.count),
                    longitude: totalLongitude / Double(points.count)
                )
            }
        }
    }
}

struct MonumentProperties: Decodable {
    let fileRef: String?
    let name: String
    let nameTC: String?
    let address: String?
    let addressTC: String?
    let district: String?
    let districtTC: String?
    let decYear: Int?
    let detailURL: String?
    let imageURL: String?
    
    enum CodingKeys: String, CodingKey {
        case fileRef = "FILE_REF"
        case name = "NAME"
        case nameTC = "NAME_TC"
        case address = "ADDRESS"
        case addressTC = "ADDRESS_TC"
        case district = "DISTRICT"
        case districtTC = "DISTRICT_TC"
        case decYear = "DEC_YEAR"
        case detailURL = "DETAIL"
        case imageURL = "URL_IMAGE"
    }
}

class GeoJSONParser {
    static func loadMonuments(fromFileName fileName: String) -> [HeritageFeature] {
        let url = Bundle.main.url(forResource: fileName, withExtension: nil) ??
                  Bundle.main.url(forResource: fileName, withExtension: "geojson") ??
                  Bundle.main.url(forResource: fileName, withExtension: "json")
        
        guard let fileURL = url else {
            print("Error: GeoJSON file not found in bundle: \(fileName)")
            return []
        }
        
        do {
            let data = try Data(contentsOf: fileURL)
            let collection = try JSONDecoder().decode(GeoJSONCollection.self, from: data)
            return collection.features ?? []
        } catch {
            print("GeoJSON Parsing Failed: \(error)")
            return []
        }
    }
}

class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var userLocation: CLLocation?
    
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        self.userLocation = location
    }
}

struct HeritageMapView: View {
    let geoJSONFileName: String
    
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    @State private var monuments: [HeritageFeature] = []
    @State private var selectedMonument: HeritageFeature?

    @State private var showNearbyMonumentsSheet: Bool = false
    @StateObject private var locationManager = LocationManager()
    
    @State private var position: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 22.2500, longitude: 114.2000),
            span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)
        )
    )
    
    private func getLocalizedName(for monument: HeritageFeature) -> String {
            if appLanguage == .cantonese {
                return monument.properties.nameTC ?? monument.properties.name
            }
            return monument.properties.name
        }
    
    var body: some View {
            ZStack(alignment: .bottom) {
                Map(position: $position) {
                    ForEach(monuments) { monument in
                        Annotation(getLocalizedName(for: monument), coordinate: monument.geometry?.centerCoordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)) {
                            Button {
                                selectedMonument = monument
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: "mappin.circle.fill")
                                        .font(.title)
                                        .foregroundStyle(.red)
                                        .background(Circle().fill(.white))
                                    
                                    Text(getLocalizedName(for: monument))
                                        .font(.caption2)
                                        .bold()
                                        .padding(4)
                                        .background(.white.opacity(0.9))
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                        .shadow(color: .black.opacity(0.15), radius: 3)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                    MapScaleView()
                }
                
                Button(action: {
                    showNearbyMonumentsSheet = true
                }) {
                    HStack {
                        Image(systemName: "location.magnifyingglass")
                        Text(appLanguage.localizedString(for: "map.explore_nearby"))
                            .font(.headline)
                    }
                    .padding(.vertical, 14)
                    .padding(.horizontal, 24)
                    .background(Color.blue)
                    .foregroundColor(.white)
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
                }
                .padding(.bottom, 30)
            }
            .onAppear {
                loadInitialData()
            }
            .sheet(item: $selectedMonument) { monument in
                MonumentDetailSheet(monument: monument)
            }
            .sheet(isPresented: $showNearbyMonumentsSheet) {
                NearbyMonumentsList(
                    monuments: monuments,
                    userLocation: locationManager.userLocation
                )
                .presentationDetents([.medium, .large])
            }
        }
    
    private func loadInitialData() {
            self.monuments = GeoJSONParser.loadMonuments(fromFileName: geoJSONFileName)
            
            if let firstMonument = monuments.first(where: { $0.geometry != nil }) {
                let region = MKCoordinateRegion(
                    center: firstMonument.geometry!.centerCoordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
                )
                self.position = .region(region)
            }
        }
}

struct NearbyMonumentsList: View {
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    let monuments: [HeritageFeature]
    let userLocation: CLLocation?
    @Environment(\.dismiss) var dismiss
    
    private var nearbyMonuments: [(monument: HeritageFeature, distance: Double)] {
        guard let userLoc = userLocation else { return [] }
        
        return monuments.compactMap { monument in
            guard let geometry = monument.geometry else { return nil }
            let monumentLoc = CLLocation(latitude: geometry.centerCoordinate.latitude, longitude: geometry.centerCoordinate.longitude)
            let distanceInMeters = userLoc.distance(from: monumentLoc)
            
            if distanceInMeters <= 5000 {
                return (monument, distanceInMeters)
            }
            return nil
        }.sorted { $0.distance < $1.distance }
    }
    
    var body: some View {
        NavigationStack {
            Group {
                if userLocation == nil {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text(appLanguage.localizedString(for: "map.getting_location"))
                            .foregroundColor(.secondary)
                    }
                } else if nearbyMonuments.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "mappin.slash.circle.fill")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        Text(appLanguage.localizedString(for: "map.no_monuments_nearby"))
                            .font(.headline)
                    }
                } else {
                    List(nearbyMonuments, id: \.monument.id) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            let displayName = appLanguage == .cantonese ? (item.monument.properties.nameTC ?? item.monument.properties.name) : item.monument.properties.name
                            Text(displayName)
                                .font(.headline)
                            
                            let addressFallback = appLanguage.localizedString(for: "map.no_address")
                            let address = appLanguage == .cantonese ? (item.monument.properties.addressTC ?? item.monument.properties.address ?? addressFallback) : (item.monument.properties.address ?? addressFallback)
                            Text(address)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            
                            HStack {
                                Image(systemName: "figure.walk")
                                    .foregroundColor(.blue)
                                Text(String(format: appLanguage.localizedString(for: "map.distance"), Int(item.distance)))
                                    .font(.caption)
                                    .bold()
                                    .foregroundColor(.blue)
                            }
                            .padding(.top, 2)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle(appLanguage.localizedString(for: "map.nearby_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appLanguage.localizedString(for: "map.close")) { dismiss() }
                }
            }
        }
    }
}

struct MonumentDetailSheet: View {
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    let monument: HeritageFeature
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                if let imageURLString = monument.properties.imageURL, let imageUrl = URL(string: imageURLString) {
                    Section {
                        AsyncImage(url: imageUrl) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().aspectRatio(contentMode: .fill).frame(height: 180).clipped()
                            case .failure:
                                Image(systemName: "photo.fill").foregroundStyle(.secondary).frame(height: 120).frame(maxWidth: .infinity)
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .listRowInsets(EdgeInsets())
                    }
                }
                
                Section(header: Text(appLanguage.localizedString(for: "map.heritage_name"))) {
                    let mainName = appLanguage == .cantonese ? (monument.properties.nameTC ?? monument.properties.name) : monument.properties.name
                    let subName = appLanguage == .cantonese ? monument.properties.name : monument.properties.nameTC
                    
                    Text(mainName)
                        .font(.headline)
                    if let secondary = subName, secondary != mainName {
                        Text(secondary)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                
                if monument.properties.address != nil || monument.properties.addressTC != nil || monument.properties.district != nil {
                    Section(header: Text(appLanguage.localizedString(for: "map.location"))) {
                        let localizedAddress = appLanguage == .cantonese ? (monument.properties.addressTC ?? monument.properties.address) : monument.properties.address
                        if let address = localizedAddress {
                            Text(address)
                        }
                        
                        let localizedDistrict = appLanguage == .cantonese ? (monument.properties.districtTC ?? monument.properties.district) : monument.properties.district
                        if let district = localizedDistrict {
                            Text(String(format: appLanguage.localizedString(for: "map.district"), district))
                        }
                    }
                }
                
                if monument.properties.decYear != nil || monument.properties.fileRef != nil {
                    Section(header: Text(appLanguage.localizedString(for: "map.historical_ref"))) {
                        if let decYear = monument.properties.decYear {
                            Text(String(format: appLanguage.localizedString(for: "map.dec_year"), decYear))
                        }
                        if let fileRef = monument.properties.fileRef {
                            Text(String(format: appLanguage.localizedString(for: "map.file_ref"), fileRef))
                        }
                    }
                }
                
                if let detailURLString = monument.properties.detailURL, let url = URL(string: detailURLString) {
                    Section(header: Text(appLanguage.localizedString(for: "map.external_links"))) {
                        Link(destination: url) {
                            HStack {
                                Text(appLanguage.localizedString(for: "map.amo_page"))
                                Spacer()
                                Image(systemName: "arrow.up.forward.app")
                            }
                        }
                    }
                }
            }
            .navigationTitle(appLanguage.localizedString(for: "map.details_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(appLanguage.localizedString(for: "map.close")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    HeritageMapView(geoJSONFileName: "monuments.geojson")
}
