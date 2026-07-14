import SwiftUI
import RealityKit
import ARKit
import Vision
import CoreLocation
import Combine

// MARK: - 地標資料模型
struct HeritageLocation {
    let name: String
    let coordinate: CLLocationCoordinate2D
    let altitude: CLLocationDistance
    let historicalImageName: String
    let physicalWidth: Float
    let physicalHeight: Float
    let activationRadius: CLLocationDistance
    
    var aspectRatio: Float {
        return physicalHeight / max(0.001, physicalWidth)
    }
}

enum HeritageConstants {
    static let clockTower = HeritageLocation(
        name: "Tsim Sha Tsui Clock Tower",
        coordinate: CLLocationCoordinate2D(latitude: 22.2936, longitude: 114.1693),
        altitude: 10.0,
        historicalImageName: "historical_clocktower",
        physicalWidth: 15.0,
        physicalHeight: 25.0,
        activationRadius: 50.0
    )
    
    static let peakTower = HeritageLocation(
        name: "The Peak Tower",
        coordinate: CLLocationCoordinate2D(latitude: 22.2711, longitude: 114.1497),
        altitude: 400.0,
        historicalImageName: "historical_peaktower",
        physicalWidth: 30.0,
        physicalHeight: 20.0,
        activationRadius: 100.0
    )
    
    static let supportedLocations = [clockTower, peakTower]
}

@MainActor
class ARCameraViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var isGeoTrackingSupported: Bool = true
    @Published var sessionStateText: String = "Initializing AR..."
    @Published var trackingError: String? = nil
    @Published var isContourLocked: Bool = false
    
    @Published var distanceToTower: CLLocationDistance = 1000.0
    @Published var isWithinGeofence: Bool = false
    
    @Published var selectedEraIndex: Int = 0
    @Published var timeBlendRatio: Float = 0.5
    
    private let locationManager = CLLocationManager()
    
    override init() {
        super.init()
    }
    
    func checkSupport() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            DispatchQueue.main.async {
                if !granted {
                    self.trackingError = "Camera permission is permanently required for AR."
                    self.isGeoTrackingSupported = false
                }
            }
        }
        
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
        
        if !ARGeoTrackingConfiguration.isSupported {
            self.isGeoTrackingSupported = false
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let currentLocation = locations.last else { return }
        
        // 以尖沙咀鐘樓為主要地理圍欄目標
        let towerLocation = CLLocation(
            latitude: HeritageConstants.clockTower.coordinate.latitude,
            longitude: HeritageConstants.clockTower.coordinate.longitude
        )
        
        let distance = currentLocation.distance(from: towerLocation)
        
        DispatchQueue.main.async {
            self.distanceToTower = distance
            self.isWithinGeofence = distance <= HeritageConstants.clockTower.activationRadius
        }
    }
    
    nonisolated func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        DispatchQueue.main.async {
            if status == .denied || status == .restricted {
                self.trackingError = "Location permission is required for accurate AR placement."
            }
        }
    }
}

struct ARCameraView: View {
    @StateObject private var viewModel = ARCameraViewModel()
    
    var body: some View {
        ZStack(alignment: .bottom) {
            ARViewContainer(viewModel: viewModel)
                .ignoresSafeArea()
            
            VStack(spacing: 16) {
                statusBanner
                
                Spacer()
                
                if let error = viewModel.trackingError {
                    Text(error)
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .padding()
                        .background(Color.red.opacity(0.85))
                        .cornerRadius(12)
                        .padding(.horizontal)
                }
                
                if viewModel.isContourLocked {
                    controlPanel
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear {
            viewModel.checkSupport()
        }
        .navigationTitle("AR Scanner")
        .navigationBarTitleDisplayMode(.inline)
        .environment(\.colorScheme, .dark)
    }
    
    @ViewBuilder
    private var statusBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: viewModel.isWithinGeofence ? (viewModel.isContourLocked ? "checkmark.seal.fill" : "viewfinder") : "location.fill")
                .foregroundColor(viewModel.isWithinGeofence ? (viewModel.isContourLocked ? .green : .yellow) : .secondary)
            
            Text(statusText)
                .font(.subheadline)
                .bold()
                .foregroundColor(.white)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 18)
        .background(Color.black.opacity(0.75))
        .cornerRadius(20)
        .padding(.top, 10)
    }
    
    private var statusText: String {
        if viewModel.isContourLocked {
            return "Visual Locked: Tsim Sha Tsui Clock Tower"
        } else if viewModel.isWithinGeofence {
            return "Within range! Align camera with the tower's silhouette"
        } else {
            return String(format: "%.0f meters away from Clock Tower", viewModel.distanceToTower)
        }
    }
    
    @ViewBuilder
    private var controlPanel: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Select Historical Era")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Picker("Era", selection: $viewModel.selectedEraIndex) {
                    Text("1916-1920").tag(0)
                    Text("1930-1940").tag(1)
                }
                .pickerStyle(.segmented)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Historical")
                        .font(.caption2)
                    Spacer()
                    Text("Blend Ratio")
                        .font(.caption)
                        .bold()
                    Spacer()
                    Text("Present")
                        .font(.caption2)
                }
                .foregroundColor(.secondary)
                
                Slider(value: $viewModel.timeBlendRatio, in: 0.0...1.0)
                    .tint(.purple)
            }
        }
        .padding(20)
        .background(Color.black.opacity(0.85))
        .cornerRadius(24)
        .padding(.horizontal, 16)
        .shadow(color: .black.opacity(0.4), radius: 10, y: 5)
    }
}

struct ARViewContainer: UIViewRepresentable {
    @ObservedObject var viewModel: ARCameraViewModel
    
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.delegate = context.coordinator
        context.coordinator.arView = arView
        
        arView.environment.sceneUnderstanding.options.insert(.occlusion)
        
        let configuration: ARConfiguration
        if ARGeoTrackingConfiguration.isSupported && viewModel.isGeoTrackingSupported {
            let geoConfig = ARGeoTrackingConfiguration()
            geoConfig.environmentTexturing = .automatic
            configuration = geoConfig
            
            for location in HeritageConstants.supportedLocations {
                let geoAnchor = ARGeoAnchor(
                    name: location.name,
                    coordinate: location.coordinate,
                    altitude: location.altitude
                )
                arView.session.add(anchor: geoAnchor)
            }
        } else {
            let worldConfig = ARWorldTrackingConfiguration()
            worldConfig.environmentTexturing = .automatic
            configuration = worldConfig
        }
        
        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.updateModelBlend(ratio: viewModel.timeBlendRatio)
    }
    
    func makeCoordinator() -> ARCoordinator {
        ARCoordinator(viewModel: viewModel)
    }
}

class ARCoordinator: NSObject, ARSessionDelegate {
    let viewModel: ARCameraViewModel
    weak var arView: ARView?
    
    private var anchoredModels: [String: AnchorEntity] = [:]
    private var isProcessingContour = false
    
    private var clockTowerModel: Entity?
    private var clockTowerAnchor: AnchorEntity?
    private let targetAspectRatio: Float = 4.5
    
    init(viewModel: ARCameraViewModel) {
        self.viewModel = viewModel
        super.init()
        preloadClockTowerModel()
    }
    
    private func preloadClockTowerModel() {
        Task {
            do {
                self.clockTowerModel = try await Entity.load(named: "now.usdz")
            } catch {
                print("Failed to load now.usdz, using simulated fallback geometry.")
                let mesh = MeshResource.generateBox(width: 5, height: 25, depth: 5)
                var material = SimpleMaterial()
                material.color = .init(tint: UIColor.orange.withAlphaComponent(0.6))
                let fallbackEntity = ModelEntity(mesh: mesh, materials: [material])
                self.clockTowerModel = fallbackEntity
            }
        }
    }
    
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        guard let arView = self.arView else { return }
        
        for anchor in anchors {
            guard let geoAnchor = anchor as? ARGeoAnchor,
                  let anchorName = geoAnchor.name,
                  let locationData = HeritageConstants.supportedLocations.first(where: { $0.name == anchorName }),
                  anchoredModels[anchorName] == nil else { continue }
            
            let entity = createHistoricalOverlay(for: locationData)
            let anchorEntity = AnchorEntity(anchor: geoAnchor)
            anchorEntity.addChild(entity)
            
            arView.scene.addAnchor(anchorEntity)
            anchoredModels[anchorName] = anchorEntity
            
            DispatchQueue.main.async {
                self.viewModel.sessionStateText = "Found geographic coordinates for \(locationData.name)!"
            }
        }
    }
    
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let geoTrackingStatus = frame.geoTrackingStatus
        
        DispatchQueue.main.async {
            if self.viewModel.isContourLocked {
                return
            }
            
            if ARGeoTrackingConfiguration.isSupported {
                switch geoTrackingStatus?.state {
                case .notAvailable:
                    self.viewModel.sessionStateText = "GPS localization unavailable. Try scanning surroundings."
                case .initializing:
                    self.viewModel.sessionStateText = "Initializing location mapping..."
                case .localizing:
                    self.viewModel.sessionStateText = "Localizing with high-precision GPS..."
                case .localized:
                    self.viewModel.sessionStateText = "Localized! Frame the silhouette to lock perspective."
                @unknown default:
                    self.viewModel.sessionStateText = "Scanning..."
                }
            } else {
                self.viewModel.sessionStateText = "Align target silhouette to lock model perspective."
            }
        }
        
        let shouldProcessContours = (ARGeoTrackingConfiguration.isSupported ? (geoTrackingStatus?.state == .localized) : true)
        
        guard shouldProcessContours, !viewModel.isContourLocked, !isProcessingContour else { return }
        isProcessingContour = true
        
        let pixelBuffer = frame.capturedImage
        let contourRequest = VNDetectContoursRequest { [weak self] request, error in
            defer { self?.isProcessingContour = false }
            guard let results = request.results as? [VNContoursObservation] else { return }
            self?.analyzeContours(results, inFrame: frame)
        }
        
        contourRequest.contrastPivot = NSNumber(value: 0.5)
        contourRequest.detectsDarkOnLight = false
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        DispatchQueue.global(qos: .userInteractive).async {
            try? handler.perform([contourRequest])
        }
    }
    
    private func analyzeContours(_ observations: [VNContoursObservation], inFrame frame: ARFrame) {
        guard let arView = arView, let firstObservation = observations.first else { return }
        let topLevelContours = firstObservation.topLevelContours
        
        var bestContourPath: VNContour?
        var maxArea: Float = 0
        
        for contour in topLevelContours {
            let bbox = contour.normalizedPath.boundingBox
            let height = Float(bbox.height)
            let width = Float(bbox.width)
            let currentRatio = height / max(0.001, width)
            
            if currentRatio > (targetAspectRatio * 0.7) && currentRatio < (targetAspectRatio * 1.5) {
                let area = Float(bbox.width * bbox.height)
                if area > maxArea {
                    maxArea = area
                    bestContourPath = contour
                }
            }
        }
        
        if let targetContour = bestContourPath {
            let bbox = targetContour.normalizedPath.boundingBox
            let screenCenter = CGPoint(x: bbox.midX, y: 1.0 - bbox.midY)
            
            let raycastResults = arView.raycast(from: screenCenter, allowing: .estimatedPlane, alignment: .vertical)
            guard let hitResult = raycastResults.first else { return }
            
            let translation = SIMD3<Float>(
                hitResult.worldTransform.columns.3.x,
                hitResult.worldTransform.columns.3.y,
                hitResult.worldTransform.columns.3.z
            )
            
            let cameraPos = frame.camera.transform.columns.3
            let direction = normalize(SIMD3<Float>(cameraPos.x, translation.y, cameraPos.z) - translation)
            let rotation = simd_quaternion(SIMD3<Float>(0, 0, -1), direction)
            
            DispatchQueue.main.async { [weak self] in
                self?.alignAndLockModel(at: translation, rotation: rotation)
            }
        }
    }
    
    private func alignAndLockModel(at position: SIMD3<Float>, rotation: simd_quatf) {
        guard let arView = arView, let model = clockTowerModel else { return }
        
        if clockTowerAnchor == nil {
            let anchor = AnchorEntity(world: .zero)
            anchor.addChild(model)
            arView.scene.addAnchor(anchor)
            self.clockTowerAnchor = anchor
            
            self.viewModel.isContourLocked = true
            self.viewModel.sessionStateText = "Visual locked: Tsim Sha Tsui Clock Tower!"
        }
        
        clockTowerModel?.position = mix(clockTowerModel?.position ?? position, position, t: 0.1)
        clockTowerModel?.orientation = simd_slerp(clockTowerModel?.orientation ?? rotation, rotation, 0.1)
    }
    
    func updateModelBlend(ratio: Float) {
        guard let model = clockTowerModel else { return }
        
        var material = SimpleMaterial()
        material.color = .init(tint: UIColor.white.withAlphaComponent(CGFloat(ratio)))
        
        applyMaterial(material, to: model)
    }
    
    private func applyMaterial(_ material: SimpleMaterial, to entity: Entity) {
        if let modelEntity = entity as? ModelEntity {
            modelEntity.model?.materials = [material]
        }
        for child in entity.children {
            applyMaterial(material, to: child)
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
        entity.components.set(BillboardComponent())
        return entity
    }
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

#Preview {
    ARCameraView()
}
