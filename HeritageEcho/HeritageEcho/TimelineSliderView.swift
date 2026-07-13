import SwiftUI
import MapKit
import Combine

@MainActor
class TimelineViewModel: ObservableObject {
    @Published var rawYearValue: Double = 1980.0
    @Published var debouncedYear: Int = 1980
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        $rawYearValue
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] newValue in
                self?.debouncedYear = Int(newValue)
            }
            .store(in: &cancellables)
    }
}

struct TimelineSliderView: View {
    @StateObject private var viewModel = TimelineViewModel()
    @State private var isDragging: Bool = false
    
    var targetCoordinate: CLLocationCoordinate2D
    var locationName: String
    
    var body: some View {
        ZStack(alignment: .bottom) {
            HistoricalMapView(targetLocation: targetCoordinate)
                .ignoresSafeArea()
            
            VStack(spacing: 12) {
                HStack {
                    Text("\(locationName) (Latest government photo)")
                        .font(.subheadline)
                        .bold()
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    Text("\(Int(viewModel.rawYearValue)) 年")
                        .font(.headline)
                        .bold()
                        .monospacedDigit()
                        .foregroundColor(isDragging ? .purple : .primary)
                }
                
                Slider(
                    value: $viewModel.rawYearValue,
                    in: 1976...2023,
                    step: 1.0
                ) { editing in
                    withAnimation {
                        isDragging = editing
                    }
                }
                .tint(.purple)
                
                HStack {
                    Text("1976")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("2023")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
            .background(.ultraThinMaterial)
            .cornerRadius(20)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
            .padding(.horizontal, 24)
            .padding(.bottom, 30)
        }
        .navigationTitle("\(locationName) Time Map")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HistoricalMapView: UIViewRepresentable {
    var targetLocation: CLLocationCoordinate2D
    
    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        
        mapView.mapType = .standard
        mapView.pointOfInterestFilter = .excludingAll
        
        let closeUpSpan = MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        mapView.setRegion(MKCoordinateRegion(center: targetLocation, span: closeUpSpan), animated: false)
        
        let imageryTemplate = "https://mapapi.geodata.gov.hk/gs/api/v1.0.0/xyz/imagery/WGS84/{z}/{x}/{y}.png"
        let imageryOverlay = MKTileOverlay(urlTemplate: imageryTemplate)
        imageryOverlay.isGeometryFlipped = false
        imageryOverlay.canReplaceMapContent = true
        imageryOverlay.minimumZ = 0
        imageryOverlay.maximumZ = 20
        
        mapView.addOverlay(imageryOverlay, level: .aboveLabels)
        
        return mapView
    }
    
    func updateUIView(_ uiView: MKMapView, context: Context) {
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tileOverlay = overlay as? MKTileOverlay {
                return MKTileOverlayRenderer(tileOverlay: tileOverlay)
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}

#Preview {
    TimelineSliderView(
        targetCoordinate: CLLocationCoordinate2D(latitude: 22.2936, longitude: 114.1693),
        locationName: "Tsim Sha Tsui Clock Tower"
    )
}
