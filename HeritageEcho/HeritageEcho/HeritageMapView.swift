import SwiftUI
import MapKit
import CoreLocation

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
    let name: String // Keeping non-nullable as requested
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

struct HeritageMapView: View {
    let geoJSONFileName: String
    
    @State private var monuments: [HeritageFeature] = []
    @State private var selectedMonument: HeritageFeature?
    
    @State private var position: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 22.2500, longitude: 114.2000),
            span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)
        )
    )
    
    var body: some View {
        Map(position: $position) {
            ForEach(monuments) { monument in
                Annotation(monument.properties.name, coordinate: monument.geometry?.centerCoordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0)) {
                    Button {
                        selectedMonument = monument
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.title)
                                .foregroundStyle(.red)
                                .background(Circle().fill(.white))
                            
                            Text(monument.properties.name)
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
        .onAppear {
            loadInitialData()
        }
        .sheet(item: $selectedMonument) { monument in
            MonumentDetailSheet(monument: monument)
        }
    }
    
    private func loadInitialData() {
        self.monuments = GeoJSONParser.loadMonuments(fromFileName: geoJSONFileName)
        
        // Auto-focus camera on the first available record with geometry
        if let firstMonument = monuments.first(where: { $0.geometry != nil }) {
            let region = MKCoordinateRegion(
                center: firstMonument.geometry!.centerCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.03, longitudeDelta: 0.03)
            )
            self.position = .region(region)
        }
    }
}

struct MonumentDetailSheet: View {
    let monument: HeritageFeature
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                if let imageURLString = monument.properties.imageURL,
                   let imageUrl = URL(string: imageURLString) {
                    Section {
                        AsyncImage(url: imageUrl) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(height: 180)
                                    .clipped()
                            case .failure:
                                Image(systemName: "photo.fill")
                                    .foregroundStyle(.secondary)
                                    .frame(height: 120)
                                    .frame(maxWidth: .infinity)
                            @unknown default:
                                EmptyView()
                            }
                        }
                        .listRowInsets(EdgeInsets())
                    }
                }
                
                Section(header: Text("Heritage Name")) {
                    Text(monument.properties.name)
                        .font(.headline)
                    if let nameTC = monument.properties.nameTC {
                        Text(nameTC)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                
                if monument.properties.address != nil || monument.properties.addressTC != nil || monument.properties.district != nil {
                    Section(header: Text("Location")) {
                        if let address = monument.properties.address {
                            Text(address)
                        }
                        if let addressTC = monument.properties.addressTC {
                            Text(addressTC)
                                .foregroundColor(.secondary)
                        }
                        if let district = monument.properties.district {
                            Text("District: \(district)")
                        }
                    }
                }
                
                if monument.properties.decYear != nil || monument.properties.fileRef != nil {
                    Section(header: Text("Historical Reference")) {
                        if let decYear = monument.properties.decYear {
                            Text("Declaration Year: \(decYear)")
                        }
                        if let fileRef = monument.properties.fileRef {
                            Text("File Reference: \(fileRef)")
                        }
                    }
                }
                
                if let detailURLString = monument.properties.detailURL,
                   let url = URL(string: detailURLString) {
                    Section(header: Text("External Links")) {
                        Link(destination: url) {
                            HStack {
                                Text("Antiquities and Monuments Office Page")
                                Spacer()
                                Image(systemName: "arrow.up.forward.app")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Heritage Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    HeritageMapView(geoJSONFileName: "monuments.geojson")
}
