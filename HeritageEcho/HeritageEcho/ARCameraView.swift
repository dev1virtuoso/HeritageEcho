import SwiftUI
import RealityKit
import ARKit
import CoreLocation
import Combine

struct HeritageLocation {
    let name: String
    let coordinate: CLLocationCoordinate2D
    let altitude: CLLocationDistance
    let historicalImageName: String
    let physicalWidth: Float
    let physicalHeight: Float
}

enum HeritageConstants {
    static let clockTower = HeritageLocation(
        name: "Tsim Sha Tsui Clock Tower",
        coordinate: CLLocationCoordinate2D(latitude: 22.2936, longitude: 114.1693),
        altitude: 10.0,
        historicalImageName: "historical_clocktower",
        physicalWidth: 15.0,
        physicalHeight: 25.0
    )
    
    static let peakTower = HeritageLocation(
        name: "The Peak Tower",
        coordinate: CLLocationCoordinate2D(latitude: 22.2711, longitude: 114.1497),
        altitude: 400.0,
        historicalImageName: "historical_peaktower",
        physicalWidth: 30.0,
        physicalHeight: 20.0
    )
    
    static let supportedLocations = [clockTower, peakTower]
}

@MainActor
class ARCameraViewModel: ObservableObject {
    @Published var isGeoTrackingSupported: Bool = true
    @Published var sessionStateText: String = "Initializing AR..."
    @Published var trackingError: String? = nil
    
    func checkSupport() {
        if !ARGeoTrackingConfiguration.isSupported {
            self.isGeoTrackingSupported = false
            self.trackingError = "AR Geo-Tracking is not supported in your current region or device."
        }
    }
}

struct ARCameraView: View {
    @StateObject private var viewModel = ARCameraViewModel()
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        ZStack {
            if viewModel.isGeoTrackingSupported {
                ARViewContainer(viewModel: viewModel)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }
            
            VStack {
                HStack {
                    Button(action: {
                        dismiss()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.white)
                            .padding()
                            .shadow(radius: 5)
                    }
                    Spacer()
                }
                
                Spacer()
                
                // Status Bar
                VStack(spacing: 8) {
                    if let error = viewModel.trackingError {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(error)
                                .font(.caption)
                                .bold()
                        }
                        .foregroundColor(.red)
                        .padding()
                        .background(Color.black.opacity(0.8))
                        .cornerRadius(12)
                    } else {
                        Text(viewModel.sessionStateText)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.black.opacity(0.6))
                            .cornerRadius(12)
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            viewModel.checkSupport()
        }
        .navigationBarHidden(true)
    }
}

struct ARViewContainer: UIViewRepresentable {
    @ObservedObject var viewModel: ARCameraViewModel
    
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.delegate = context.coordinator
        
        arView.environment.sceneUnderstanding.options.insert(.occlusion)
        
        let configuration = ARGeoTrackingConfiguration()
        configuration.environmentTexturing = .automatic
        
        if ARGeoTrackingConfiguration.isSupported {
            arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
            
            for location in HeritageConstants.supportedLocations {
                let geoAnchor = ARGeoAnchor(
                    name: location.name,
                    coordinate: location.coordinate,
                    altitude: location.altitude
                )
                arView.session.add(anchor: geoAnchor)
            }
        }
        
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {}
    
    func makeCoordinator() -> ARCoordinator {
        ARCoordinator(viewModel: viewModel)
    }
}

// MARK: - ARCoordinator
class ARCoordinator: NSObject, ARSessionDelegate {
    let viewModel: ARCameraViewModel
    private var anchoredModels: Set<UUID> = []
    
    init(viewModel: ARCameraViewModel) {
        self.viewModel = viewModel
    }
    
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        guard let arView = session.delegate as? ARCoordinator else { return }
        
        for anchor in anchors {
            guard let geoAnchor = anchor as? ARGeoAnchor,
                  let locationData = HeritageConstants.supportedLocations.first(where: { $0.name == geoAnchor.name }),
                  !anchoredModels.contains(geoAnchor.identifier) else { continue }
            
            let entity = createHistoricalOverlay(for: locationData)
            
            let anchorEntity = AnchorEntity(anchor: geoAnchor)
            anchorEntity.addChild(entity)
            
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let keyWindow = windowScene.windows.first(where: { $0.isKeyWindow }),
               let rootVC = keyWindow.rootViewController {
                
                findARView(in: rootVC.view)?.scene.addAnchor(anchorEntity)
                anchoredModels.insert(geoAnchor.identifier)
                
                DispatchQueue.main.async {
                    self.viewModel.sessionStateText = "Found \(locationData.name)!"
                }
            }
        }
    }
    
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let geoTrackingStatus = frame.geoTrackingStatus
        
        DispatchQueue.main.async {
            switch geoTrackingStatus?.state {
            case .notAvailable:
                self.viewModel.sessionStateText = "Geo-Tracking unavailable here."
            case .initializing:
                self.viewModel.sessionStateText = "Scan your surroundings to localize..."
            case .localizing:
                self.viewModel.sessionStateText = "Localizing with GPS and Street View data..."
            case .localized:
                if self.anchoredModels.isEmpty {
                    self.viewModel.sessionStateText = "Point camera at the Clock Tower or Peak Tower."
                }
            @unknown default:
                self.viewModel.sessionStateText = "Scanning..."
            }
        }
    }
    
    func session(_ session: ARSession, didFailWithError error: Error) {
        DispatchQueue.main.async {
            self.viewModel.trackingError = "AR Session Failed: \(error.localizedDescription)"
        }
    }
    
    private func createHistoricalOverlay(for location: HeritageLocation) -> ModelEntity {

        let mesh = MeshResource.generatePlane(width: location.physicalWidth, depth: location.physicalHeight)
        
        var material = UnlitMaterial()
        
        if let texture = try? TextureResource.load(named: location.historicalImageName) {
            material.color = .init(tint: .white, texture: .init(texture))
        } else {
            material.color = .init(tint: UIColor.systemBrown.withAlphaComponent(0.8))
        }
        
        let entity = ModelEntity(mesh: mesh, materials: [material])

        entity.transform.rotation = simd_quatf(angle: .pi/2, axis: [1, 0, 0])
        
        return entity
    }
    
    private func findARView(in view: UIView) -> ARView? {
        if let arView = view as? ARView {
            return arView
        }
        for subview in view.subviews {
            if let found = findARView(in: subview) {
                return found
            }
        }
        return nil
    }
}

#Preview {
    ARCameraView()
}
