import SwiftUI
import MapKit
import Combine

// MARK: - ViewModel with Combine Debounce
@MainActor
class TimelineViewModel: ObservableObject {
    @Published var rawYearValue: Double = 1982.0 // Bound to the Slider
    @Published var debouncedYear: Int = 1982     // Bound to the Map
    
    private var cancellables = Set<AnyCancellable>()
    
    init() {
        // Debounce the slider value to prevent API spam
        $rawYearValue
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .removeDuplicates()
            .sink { [weak self] newValue in
                self?.debouncedYear = Int(newValue)
            }
            .store(in: &cancellables)
    }
}

// MARK: - Main View
struct TimelineSliderView: View {
    @StateObject private var viewModel = TimelineViewModel()
    @State private var isDragging: Bool = false
    
    var body: some View {
        ZStack(alignment: .bottom) {
            // The map only updates when debouncedYear changes
            HistoricalMapView(selectedYear: viewModel.debouncedYear)
                .ignoresSafeArea()
            
            // Floating Control Panel
            VStack(spacing: 12) {
                HStack {
                    Text("Historical Orthophoto (DOP)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Spacer()
                    
                    // Show the exact year the user is sliding to in real-time
                    Text("\(Int(viewModel.rawYearValue))")
                        .font(.headline)
                        .bold()
                        .monospacedDigit()
                        .foregroundColor(isDragging ? .purple : .primary)
                }
                
                // Using onEditingChanged to track dragging state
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
        .navigationTitle("Time Map")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Historical Map View (Bridge to MapKit)
struct HistoricalMapView: UIViewRepresentable {
    var selectedYear: Int
    
    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.delegate = context.coordinator
        mapView.mapType = .standard
        
        // Default focus on Central, Hong Kong
        let center = CLLocationCoordinate2D(latitude: 22.3193, longitude: 114.1694)
        let span = MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
        mapView.setRegion(MKCoordinateRegion(center: center, span: span), animated: false)
        
        return mapView
    }
    
    func updateUIView(_ uiView: MKMapView, context: Context) {
        // Clear previous tile overlays before adding the new year's imagery
        uiView.removeOverlays(uiView.overlays)
        
        // Note: Update this URL template pattern when mapping specific LansD Lands Department API endpoints
        let template = "https://mapapi.geodata.gov.hk/gs/api/v1.0.0/xyz/imagery/WGS84/{z}/{x}/{y}.png"
        
        let overlay = MKTileOverlay(urlTemplate: template)
        overlay.canReplaceMapContent = false
        overlay.minimumZ = 12
        overlay.maximumZ = 19
        
        uiView.addOverlay(overlay, level: .aboveLabels)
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
    TimelineSliderView()
}
