import SwiftUI
import RealityKit
import ARKit
import Vision
import CoreLocation
import Combine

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
    
    @Published var isDeveloperMode: Bool = true
    
    @Published var distanceToTower: CLLocationDistance = 1000.0
    @Published var isWithinGeofence: Bool = false
    
    @Published var selectedEraIndex: Int = 0
    @Published var timeBlendRatio: Float = 0.5
    
    let forceLockTrigger = PassthroughSubject<Void, Never>()
    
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
        Task { @MainActor in
            if self.isDeveloperMode {
                self.distanceToTower = 25.0
                self.isWithinGeofence = true
                return
            }
            
            guard let currentLocation = locations.last else { return }
            let towerLocation = CLLocation(
                latitude: HeritageConstants.clockTower.coordinate.latitude,
                longitude: HeritageConstants.clockTower.coordinate.longitude
            )
            
            let distance = currentLocation.distance(from: towerLocation)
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
            
            VStack(spacing: 14) {
                VStack(spacing: 8) {
                    Toggle(isOn: $viewModel.isDeveloperMode) {
                        HStack {
                            Image(systemName: "ladybug.fill")
                            Text("Developer Mode")
                        }
                        .font(.footnote)
                        .foregroundColor(.amber)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .amber))
                    .padding(.horizontal, 8)
                    
                    Divider().background(Color.white.opacity(0.2))
                    
                    statusBanner
                }
                .padding(12)
                .background(Color.black.opacity(0.8))
                .cornerRadius(16)
                .padding(.horizontal)
                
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
                
                if viewModel.isDeveloperMode && !viewModel.isContourLocked {
                    Button(action: {
                        viewModel.forceLockTrigger.send()
                    }) {
                        HStack {
                            Image(systemName: "bolt.fill")
                            Text("Force Lock 3D Model (Test)")
                        }
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(Color.orange)
                        .cornerRadius(14)
                        .shadow(radius: 6)
                    }
                    .padding(.horizontal, 16)
                }
                
                if viewModel.isContourLocked {
                    controlPanel
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.bottom, 24)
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
            Spacer()
        }
    }
    
    private var statusText: String {
        if viewModel.isContourLocked {
            return "Visual Locked: Tsim Sha Tsui Clock Tower"
        } else if viewModel.isWithinGeofence {
            return "Within range! Frame the silhouette to lock perspective."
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
        
        let configuration = ARWorldTrackingConfiguration()
        configuration.environmentTexturing = .automatic
        
        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        context.coordinator.setupBinding()
        
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {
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
    private var cancellables = Set<AnyCancellable>()
    
    private var presentModel: Entity?
    private var era1916Model: Entity?
    private var era1930Model: Entity?
    
    private var clockTowerAnchor: AnchorEntity?
    private let targetAspectRatio: Float = 4.5
    
    init(viewModel: ARCameraViewModel) {
        self.viewModel = viewModel
        super.init()
        preloadAllEraModels()
    }
    
    func setupBinding() {
        cancellables.removeAll()
        
        viewModel.forceLockTrigger
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                self?.executeDeveloperForceLock()
            }
            .store(in: &cancellables)
            
        viewModel.$selectedEraIndex
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.updateModelBlend(ratio: self.viewModel.timeBlendRatio)
            }
            .store(in: &cancellables)
            
        viewModel.$timeBlendRatio
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ratio in
                self?.updateModelBlend(ratio: ratio)
            }
            .store(in: &cancellables)
    }
    
    private func preloadAllEraModels() {
        Task {
            do {
                self.presentModel = try await Entity.load(named: "now.usdz")
            } catch {
                print("Fallback: Creating structural box for now.usdz")
                self.presentModel = createFallbackMesh(color: .systemBlue)
            }
            
            do {
                self.era1916Model = try await Entity.load(named: "1916-1920.usdz")
            } catch {
                print("Fallback: Creating structural box for 1916-1920.usdz")
                self.era1916Model = createFallbackMesh(color: .systemRed)
            }
            
            do {
                self.era1930Model = try await Entity.load(named: "1930-1940.glb")
            } catch {
                print("Fallback: Creating structural box for 1930-1940.glb")
                self.era1930Model = createFallbackMesh(color: .systemGreen)
            }
            
            self.updateModelBlend(ratio: self.viewModel.timeBlendRatio)
        }
    }
    
    private func createFallbackMesh(color: UIColor) -> ModelEntity {
        let mesh = MeshResource.generateBox(width: 4, height: 25, depth: 4)
        var material = SimpleMaterial()
        material.color = .init(tint: color.withAlphaComponent(0.6))
        return ModelEntity(mesh: mesh, materials: [material])
    }
    
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let isReadyToDetect = viewModel.isWithinGeofence || viewModel.isDeveloperMode
        guard isReadyToDetect, !viewModel.isContourLocked, !isProcessingContour else { return }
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
        
        let minRatio: Float = viewModel.isDeveloperMode ? 1.5 : (targetAspectRatio * 0.7)
        let maxRatio: Float = viewModel.isDeveloperMode ? 6.0 : (targetAspectRatio * 1.5)
        
        for contour in topLevelContours {
            let bbox = contour.normalizedPath.boundingBox
            let height = Float(bbox.height)
            let width = Float(bbox.width)
            let currentRatio = height / max(0.001, width)
            
            if currentRatio > minRatio && currentRatio < maxRatio {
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
    
    private func executeDeveloperForceLock() {
        guard let arView = arView, let session = arView.session.currentFrame else { return }
        
        let screenCenter = CGPoint(x: 0.5, y: 0.5)
        let raycastResults = arView.raycast(from: screenCenter, allowing: .estimatedPlane, alignment: .any)
        
        let translation: SIMD3<Float>
        let rotation: simd_quatf
        
        if let hitResult = raycastResults.first {
            translation = SIMD3<Float>(
                hitResult.worldTransform.columns.3.x,
                hitResult.worldTransform.columns.3.y,
                hitResult.worldTransform.columns.3.z
            )
        } else {
            let cameraTransform = session.camera.transform
            let cameraForward = -SIMD3<Float>(cameraTransform.columns.2.x, cameraTransform.columns.2.y, cameraTransform.columns.2.z)
            let cameraLeft = SIMD3<Float>(cameraTransform.columns.3.x, cameraTransform.columns.3.y, cameraTransform.columns.3.z)
            translation = cameraLeft + (cameraForward * 2.5)
        }
        
        let cameraPos = session.camera.transform.columns.3
        let direction = normalize(SIMD3<Float>(cameraPos.x, translation.y, cameraPos.z) - translation)
        rotation = simd_quaternion(SIMD3<Float>(0, 0, -1), direction)
        
        alignAndLockModel(at: translation, rotation: rotation)
    }
    
    private func alignAndLockModel(at position: SIMD3<Float>, rotation: simd_quatf) {
        guard let arView = arView else { return }
        
        if clockTowerAnchor == nil {
            let anchor = AnchorEntity(world: .zero)
            
            if let pm = presentModel { anchor.addChild(pm) }
            if let e1 = era1916Model { anchor.addChild(e1) }
            if let e2 = era1930Model { anchor.addChild(e2) }
            
            arView.scene.addAnchor(anchor)
            self.clockTowerAnchor = anchor
            
            self.viewModel.isContourLocked = true
            self.viewModel.sessionStateText = "Visual locked: Tsim Sha Tsui Clock Tower!"
        }
        
        if let anchor = clockTowerAnchor {
            anchor.position = mix(anchor.position, position, t: 0.15)
            anchor.orientation = simd_slerp(anchor.orientation, rotation, 0.15)
        }
        
        updateModelBlend(ratio: viewModel.timeBlendRatio)
    }
    
    func updateModelBlend(ratio: Float) {
        let presentOpacity = ratio
        let historicalOpacity = 1.0 - ratio
        
        applyOpacity(presentOpacity, to: presentModel)
        
        if viewModel.selectedEraIndex == 0 {
            applyOpacity(historicalOpacity, to: era1916Model)
            applyOpacity(0.0, to: era1930Model)
        } else {
            applyOpacity(0.0, to: era1916Model)
            applyOpacity(historicalOpacity, to: era1930Model)
        }
    }
    
    private func applyOpacity(_ opacity: Float, to entity: Entity?) {
        guard let entity = entity else { return }
        
        entity.isEnabled = opacity > 0.001
        modifyMaterials(for: entity, opacity: opacity)
    }
    
    private func modifyMaterials(for entity: Entity, opacity: Float) {
        if let modelEntity = entity as? ModelEntity {
            let updatedMaterials = modelEntity.model?.materials.map { mat -> RealityKit.Material in
                if var simpleMat = mat as? SimpleMaterial {
                    let currentColor = simpleMat.color.tint
                    simpleMat.color = .init(tint: currentColor.withAlphaComponent(CGFloat(opacity)))
                    return simpleMat
                } else if var unlitMat = mat as? UnlitMaterial {
                    let currentColor = unlitMat.color.tint
                    unlitMat.color = .init(tint: currentColor.withAlphaComponent(CGFloat(opacity)))
                    return unlitMat
                }
                return mat
            } ?? []
            modelEntity.model?.materials = updatedMaterials
        }
        
        for child in entity.children {
            modifyMaterials(for: child, opacity: opacity)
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

extension Color {
    static let amber = Color(red: 1.0, green: 0.75, blue: 0.0)
}

#Preview {
    ARCameraView()
}
