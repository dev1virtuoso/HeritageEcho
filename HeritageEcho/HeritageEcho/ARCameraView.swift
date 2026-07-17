import SwiftUI
import RealityKit
import ARKit
import Vision
import CoreLocation
import Combine

struct HeritageLocation {
    let nameEN: String
    let nameCT: String
    let hintEN: String
    let hintCT: String
    let requirementEN: String
    let requirementCT: String
    
    let coordinate: CLLocationCoordinate2D
    let altitude: CLLocationDistance
    let historicalImageName: String
    let physicalWidth: Float
    let physicalHeight: Float
    let activationRadius: CLLocationDistance
    
    func name(for language: AppLanguage) -> String {
        language == .cantonese ? nameCT : nameEN
    }
    
    func hint(for language: AppLanguage) -> String {
        language == .cantonese ? hintCT : hintEN
    }
    
    func requirement(for language: AppLanguage) -> String {
        language == .cantonese ? requirementCT : requirementEN
    }
    
    var aspectRatio: Float {
        return physicalHeight / max(0.001, physicalWidth)
    }
}

enum HeritageConstants {
    static let clockTower = HeritageLocation(
        nameEN: "Tsim Sha Tsui Clock Tower", nameCT: "尖沙咀鐘樓",
        hintEN: "Find the red brick tower by the harbor where the old trains used to stop.",
        hintCT: "去海旁搵一座舊佛寺火車站側邊嘅紅磚鐘樓。",
        requirementEN: "Travel within 50m of the Star Ferry Pier and scan the heritage plaque.",
        requirementCT: "行到天星碼頭 50 米範圍內並掃描文物牌匾。",
        coordinate: CLLocationCoordinate2D(latitude: 22.2936, longitude: 114.1693),
        altitude: 10.0,
        historicalImageName: "historical_clocktower",
        physicalWidth: 15.0, physicalHeight: 25.0, activationRadius: 50.0
    )
    
    static let peakTower = HeritageLocation(
        nameEN: "The Peak Tower", nameCT: "凌霄閣",
        hintEN: "Look for the unique bowl-shaped building at the highest point of Hong Kong Island.",
        hintCT: "去香港島最高點搵一座獨特碗形嘅建築物。",
        requirementEN: "Travel to Victoria Peak and scan the entrance archway.",
        requirementCT: "前往太平山頂並掃描入口拱門。",
        coordinate: CLLocationCoordinate2D(latitude: 22.2711, longitude: 114.1497),
        altitude: 400.0,
        historicalImageName: "historical_peaktower",
        physicalWidth: 30.0, physicalHeight: 20.0, activationRadius: 100.0
    )
    
    static let supportedLocations = [clockTower, peakTower]
}

@MainActor
class ARCameraViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var isGeoTrackingSupported: Bool = true
    @Published var sessionStateText: String = "Initializing AR..."
    @Published var trackingError: String? = nil
    @Published var isContourLocked: Bool = false
    
    @Published var isDeveloperMode: Bool = false
    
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
            Task { @MainActor in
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
        Task { @MainActor in
            if status == .denied || status == .restricted {
                self.trackingError = "Location permission is required for accurate AR placement."
            }
        }
    }
}

import SwiftUI
import RealityKit
import ARKit
import Vision
import CoreLocation
import Combine

// Note: Ensure your other files (e.g., HeritageConstants, ChatView, QuizView) are in the project.

struct ARCameraView: View {
    @StateObject private var viewModel = ARCameraViewModel()
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    @AppStorage("userPoints") private var userPoints: Int = 350
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    
    @State private var showInfoMenu: Bool = false
    
    var body: some View {
        ZStack(alignment: .bottom) {
            ARViewContainer(viewModel: viewModel).ignoresSafeArea()

            // Info Menu
            HStack {
                Spacer()
                VStack {
                    if showInfoMenu {
                        VStack(alignment: .trailing, spacing: 14) {
                            NavigationLink(destination: ChatView(scannedObject: HeritageConstants.clockTower.name(for: appLanguage), coordinate: HeritageConstants.clockTower.coordinate)) {
                                HStack {
                                    Text(appLanguage == .cantonese ? "聊天室" : "Chat View")
                                    Image(systemName: "message.fill")
                                }
                                .font(.subheadline).bold()
                                .foregroundColor(.white)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(Color.purple.opacity(0.9))
                                .cornerRadius(20)
                            }
                            
                            NavigationLink(destination: QuizView(userPoints: $userPoints, dynamicTopic: HeritageConstants.clockTower.name(for: appLanguage), coordinate: HeritageConstants.clockTower.coordinate)) {
                                HStack {
                                    Text(appLanguage == .cantonese ? "文化測驗" : "Quiz View")
                                    Image(systemName: "gamecontroller.fill")
                                }
                                .font(.subheadline).bold()
                                .foregroundColor(.white)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(Color.green.opacity(0.9))
                                .cornerRadius(20)
                            }
                            
                            NavigationLink(destination: LocationDetailView(location: HeritageConstants.clockTower, userPoints: $userPoints)) {
                                HStack {
                                    Text(appLanguage == .cantonese ? "更多資訊" : "More Info")
                                    Image(systemName: "map.fill")
                                }
                                .font(.subheadline).bold()
                                .foregroundColor(.white)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .background(Color.blue.opacity(0.9))
                                .cornerRadius(20)
                            }
                        }
                        .padding(.bottom, 12)
                        .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .bottomTrailing)))
                    }
                    
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            showInfoMenu.toggle()
                        }
                    }) {
                        Image(systemName: "info.circle.fill")
                            .resizable()
                            .frame(width: 50, height: 50)
                            .foregroundColor(.white)
                            .background(Color.black.opacity(0.6))
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.3), radius: 5, x: 0, y: 4)
                    }
                }
                .padding(.trailing, 20)
            }
            .padding(.bottom, 220)
            
            // UI Overlay (Status & Dev Tools)
            VStack(spacing: 14) {
                // Status Banner (Always visible)
                VStack(spacing: 8) {
                    if isDevModeActive {
                        Toggle(isOn: $viewModel.isDeveloperMode) {
                            HStack {
                                Image(systemName: "ladybug.fill")
                                Text(appLanguage.localizedString(for: "ar.devMode"))
                            }
                            .font(.footnote).foregroundColor(.amber)
                        }
                        .toggleStyle(SwitchToggleStyle(tint: .amber)).padding(.horizontal, 8)
                        Divider().background(Color.white.opacity(0.2))
                    }
                    statusBanner
                }
                .padding(12).background(Color.black.opacity(0.8)).cornerRadius(16).padding(.horizontal)
                
                Spacer()
                
                if let error = viewModel.trackingError {
                    Text(error).font(.subheadline).foregroundColor(.white).padding()
                        .background(Color.red.opacity(0.85)).cornerRadius(12).padding(.horizontal)
                }
                
                // Dev-only Force Lock
                if isDevModeActive && viewModel.isDeveloperMode && !viewModel.isContourLocked {
                    Button(action: { viewModel.forceLockTrigger.send() }) {
                        HStack {
                            Image(systemName: "bolt.fill")
                            Text(appLanguage.localizedString(for: "ar.forceLock"))
                        }
                        .font(.headline).foregroundColor(.white).padding().frame(maxWidth: .infinity)
                        .background(Color.orange).cornerRadius(14)
                    }
                    .padding(.horizontal, 16)
                }
                
                if viewModel.isContourLocked { controlPanel }
            }
            .padding(.bottom, 24)
        }
        .onAppear { viewModel.checkSupport() }
        .navigationTitle(appLanguage == .cantonese ? "AR 掃描器" : "AR Scanner")
        .environment(\.colorScheme, .dark)
    }
    
    @ViewBuilder
    private var statusBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: viewModel.isWithinGeofence ? (viewModel.isContourLocked ? "checkmark.seal.fill" : "viewfinder") : "location.fill")
                .foregroundColor(viewModel.isWithinGeofence ? (viewModel.isContourLocked ? .green : .yellow) : .secondary)
            Text(statusText).font(.subheadline).bold().foregroundColor(.white)
            Spacer()
        }
    }
    
    private var statusText: String {
        if viewModel.isContourLocked {
            return appLanguage.localizedString(for: "ar.visualLocked")
        } else if viewModel.isWithinGeofence {
            return appLanguage.localizedString(for: "ar.withinRange")
        } else {
            return String(format: appLanguage.localizedString(for: "ar.away"), viewModel.distanceToTower)
        }
    }
    
    @ViewBuilder
    private var controlPanel: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(appLanguage.localizedString(for: "ar.selectEra")).font(.caption).foregroundColor(.secondary)
                Picker(appLanguage.localizedString(for: "ar.era"), selection: $viewModel.selectedEraIndex) {
                    Text("1916-1920").tag(0)
                    Text("1930-1940").tag(1)
                }
                .pickerStyle(.segmented)
            }
            
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(appLanguage.localizedString(for: "ar.historical")).font(.caption2)
                    Spacer()
                    Text(appLanguage.localizedString(for: "ar.blend")).font(.caption).bold()
                    Spacer()
                    Text(appLanguage.localizedString(for: "ar.present")).font(.caption2)
                }
                .foregroundColor(.secondary)
                Slider(value: $viewModel.timeBlendRatio, in: 0.0...1.0).tint(.purple)
            }
        }
        .padding(20).background(Color.black.opacity(0.85)).cornerRadius(24).padding(.horizontal, 16)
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
        configuration.planeDetection = [.horizontal, .vertical]
        
        arView.session.run(configuration, options: [.resetTracking, .removeExistingAnchors])
        context.coordinator.setupBinding()
        
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {}
    
    func makeCoordinator() -> ARCoordinator {
        ARCoordinator(viewModel: viewModel)
    }
}

class ARCoordinator: NSObject, ARSessionDelegate {
    let viewModel: ARCameraViewModel
    weak var arView: ARView?
    
    private let visionQueue = DispatchQueue(label: "com.heritage.visionQueue", qos: .userInteractive)
    private var isProcessingContour = false
    private var lastVisionProcessTime: TimeInterval = 0
    private let visionProcessingInterval: TimeInterval = 0.1
    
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
                self.presentModel = createFallbackMesh(color: .systemBlue)
            }
            
            do {
                self.era1916Model = try await Entity.load(named: "1916-1920.usdz")
            } catch {
                self.era1916Model = createFallbackMesh(color: .systemRed)
            }
            
            do {
                self.era1930Model = try await Entity.load(named: "1930-1940.glb")
            } catch {
                self.era1930Model = createFallbackMesh(color: .systemGreen)
            }
            
            await MainActor.run {
                self.updateModelBlend(ratio: self.viewModel.timeBlendRatio)
            }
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
        guard isReadyToDetect, !viewModel.isContourLocked else { return }
        
        let currentTime = CACurrentMediaTime()
        guard currentTime - lastVisionProcessTime >= visionProcessingInterval else { return }
        guard !isProcessingContour else { return }
        
        isProcessingContour = true
        lastVisionProcessTime = currentTime
        
        let pixelBuffer = frame.capturedImage
        let cameraTransform = frame.camera.transform
        
        visionQueue.async { [weak self] in
            self?.performContourRequest(on: pixelBuffer, cameraTransform: cameraTransform)
        }
    }
    
    private func performContourRequest(on pixelBuffer: CVPixelBuffer, cameraTransform: simd_float4x4) {
        defer { isProcessingContour = false }
        
        let contourRequest = VNDetectContoursRequest { [weak self] request, error in
            guard let self = self, let results = request.results as? [VNContoursObservation] else { return }
            self.analyzeContours(results, cameraTransform: cameraTransform)
        }
        
        contourRequest.contrastPivot = NSNumber(value: 0.5)
        contourRequest.detectsDarkOnLight = false
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
        do {
            try handler.perform([contourRequest])
        } catch {
            print("Vision request failed: \(error.localizedDescription)")
        }
    }
    
    private func analyzeContours(_ observations: [VNContoursObservation], cameraTransform: simd_float4x4) {
        guard let arView = arView, let firstObservation = observations.first else { return }
        let topLevelContours = firstObservation.topLevelContours
        
        var bestContourPath: VNContour?
        var maxArea: Float = 0
        
        let isDev = DispatchQueue.main.sync { viewModel.isDeveloperMode }
        let minRatio: Float = isDev ? 1.5 : (targetAspectRatio * 0.7)
        let maxRatio: Float = isDev ? 6.0 : (targetAspectRatio * 1.5)
        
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
            
            DispatchQueue.main.async { [weak self] in
                self?.performRaycastAndLock(screenCenter: screenCenter, cameraTransform: cameraTransform)
            }
        }
    }
    
    private func performRaycastAndLock(screenCenter: CGPoint, cameraTransform: simd_float4x4) {
        guard let arView = arView else { return }
        
        let raycastResults = arView.raycast(from: screenCenter, allowing: .estimatedPlane, alignment: .vertical)
        guard let hitResult = raycastResults.first else { return }
        
        let translation = SIMD3<Float>(
            hitResult.worldTransform.columns.3.x,
            hitResult.worldTransform.columns.3.y,
            hitResult.worldTransform.columns.3.z
        )
        
        let cameraPos = cameraTransform.columns.3
        let direction = normalize(SIMD3<Float>(cameraPos.x, translation.y, cameraPos.z) - translation)
        let rotation = simd_quaternion(SIMD3<Float>(0, 0, -1), direction)
        
        alignAndLockModel(at: translation, rotation: rotation)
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
        Task { @MainActor in
            self.viewModel.trackingError = "AR Session Failed: \(error.localizedDescription)"
        }
    }
}

extension Color {
    static let amber = Color(red: 1.0, green: 0.75, blue: 0.0)
}

#Preview {
    ARCameraView()
}
