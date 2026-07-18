import SwiftUI
import RealityKit
import ARKit
import Vision
import CoreLocation
import Combine
import AVFoundation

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
        physicalHeight / max(0.001, physicalWidth)
    }

    var clLocation: CLLocation {
        CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

enum HeritageConstants {
    static let clockTower = HeritageLocation(
        nameEN: "Tsim Sha Tsui Clock Tower",
        nameCT: "尖沙咀鐘樓",
        hintEN: "Find the red brick tower by the harbor where the old trains used to stop.",
        hintCT: "去海旁搵一座舊佛寺火車站側邊嘅紅磚鐘樓。",
        requirementEN: "Travel within 50m of the Star Ferry Pier and scan the heritage plaque.",
        requirementCT: "行到天星碼頭 50 米範圍內並掃描文物牌匾。",
        coordinate: CLLocationCoordinate2D(latitude: 22.2936, longitude: 114.1693),
        altitude: 10.0,
        historicalImageName: "historical_clocktower",
        physicalWidth: 15.0,
        physicalHeight: 25.0,
        activationRadius: 50.0
    )

    static let peakTower = HeritageLocation(
        nameEN: "The Peak Tower",
        nameCT: "凌霄閣",
        hintEN: "Look for the unique bowl-shaped building at the highest point of Hong Kong Island.",
        hintCT: "去香港島最高點搵一座獨特碗形嘅建築物。",
        requirementEN: "Travel to Victoria Peak and scan the entrance archway.",
        requirementCT: "前往太平山頂並掃描入口拱門。",
        coordinate: CLLocationCoordinate2D(latitude: 22.2711, longitude: 114.1497),
        altitude: 400.0,
        historicalImageName: "historical_peaktower",
        physicalWidth: 30.0,
        physicalHeight: 20.0,
        activationRadius: 100.0
    )

    static let supportedLocations: [HeritageLocation] = [clockTower, peakTower]
}

struct GuideItem: Codable, Identifiable {
    let id: String
    let landmark: String
    let text_en: String
    let text_zh: String
}

@MainActor
final class ARCameraViewModel: NSObject, ObservableObject {

    @Published var isGeoTrackingSupported: Bool = true
    @Published var sessionStateText: String = "Initializing AR..."
    @Published var trackingError: String? = nil
    @Published var isContourLocked: Bool = false
    @Published var isDeveloperMode: Bool = false

    @Published var distanceToActiveLocation: CLLocationDistance = 1000.0
    @Published var isWithinGeofence: Bool = false

    @Published var selectedEraIndex: Int = 0
    @Published var timeBlendRatio: Float = 0.5
    @Published var modelScale: Float = 1.0
    @Published var modelScreenPosition: CGPoint? = nil

    let forceLockTrigger = PassthroughSubject<Void, Never>()

    let speechSynthesizer = AVSpeechSynthesizer()
    @Published var isSpeaking: Bool = false

    var activeLocation: HeritageLocation = HeritageConstants.clockTower

    private let locationManager = CLLocationManager()

    override init() {
        super.init()
        speechSynthesizer.delegate = self
    }

    func checkSupport() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor in
                guard granted else {
                    self.trackingError = "Camera permission is permanently required for AR."
                    self.isGeoTrackingSupported = false
                    return
                }
            }
        }

        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()

        if !ARGeoTrackingConfiguration.isSupported {
            isGeoTrackingSupported = false
        }
    }

    func stopSpeaking() {
        speechSynthesizer.stopSpeaking(at: .immediate)
    }
}

extension ARCameraViewModel: CLLocationManagerDelegate {

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        Task { @MainActor in
            if self.isDeveloperMode {
                self.distanceToActiveLocation = 25.0
                self.isWithinGeofence = true
                return
            }

            guard let currentLocation = locations.last else { return }
            let distance = currentLocation.distance(from: self.activeLocation.clLocation)
            self.distanceToActiveLocation = distance
            self.isWithinGeofence = distance <= self.activeLocation.activationRadius
        }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didChangeAuthorization status: CLAuthorizationStatus
    ) {
        Task { @MainActor in
            if status == .denied || status == .restricted {
                self.trackingError = "Location permission is required for accurate AR placement."
            }
        }
    }
}

extension ARCameraViewModel: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in self.isSpeaking = false }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in self.isSpeaking = false }
    }
}

struct ARCameraView: View {
    
    @StateObject private var viewModel = ARCameraViewModel()
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    @AppStorage("userPoints")  private var userPoints: Int = 350
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    
    @State private var showInfoMenu: Bool = false
    @State private var guideText: String = ""
    @State private var scannedLocationName: String = ""
    @State private var pendingParagraphs: [String] = []
    @State private var currentParagraphIndex: Int = 0
    @State private var baseMagnification: Float = 1.0
    
    var body: some View {
        ZStack(alignment: .bottom) {
            ARViewContainer(viewModel: viewModel)
                .ignoresSafeArea()
            
            floatingInfoButton
                .padding(.trailing, 20)
                .padding(.bottom, 220)
                .frame(maxWidth: .infinity, alignment: .trailing)
            
            VStack(spacing: 14) {
                statusCard
                Spacer()
                errorBanner
                developerLockButton
                if viewModel.isContourLocked { controlPanel }
            }
            .padding(.bottom, 24)
            
            if viewModel.isContourLocked {
                            GeometryReader { geo in
                                let defaultPos = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                                let actualPos = viewModel.modelScreenPosition ?? defaultPos
                                
                                ScalableBoundingBox(
                                    modelScale: $viewModel.modelScale,
                                    screenPosition: $viewModel.modelScreenPosition,
                                    defaultPosition: defaultPos
                                )
                                .position(actualPos)
                            }
                            .ignoresSafeArea()
                            .zIndex(1)
                        }
                    }
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                            let newScale = max(0.3, min(baseMagnification * Float(value), 20.0))
                            viewModel.modelScale = newScale
                        }
                        .onEnded { _ in
                            baseMagnification = viewModel.modelScale
                        }
                )
            
                .onChange(of: viewModel.isSpeaking) { oldValue, newValue in
                    if !newValue && !pendingParagraphs.isEmpty && currentParagraphIndex < pendingParagraphs.count {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            speakNextParagraph()
                        }
                    } else if !newValue {
                        pendingParagraphs = []
                        currentParagraphIndex = 0
                    }
                }
                .onChange(of: viewModel.modelScale) { oldValue, newValue in
                    baseMagnification = newValue
                }
                .onAppear {
                    viewModel.checkSupport()
                    scannedLocationName = viewModel.activeLocation.name(for: appLanguage)
                    loadGuideForCurrentLocation()
                    baseMagnification = viewModel.modelScale
                }
                .navigationTitle(appLanguage == .cantonese ? "AR 掃描器" : "AR Scanner")
                .environment(\.colorScheme, .dark)
        }
        
        private var floatingInfoButton: some View {
            VStack(alignment: .trailing, spacing: 12) {
                if showInfoMenu {
                    VStack(alignment: .trailing, spacing: 14) {
                        NavigationLink(
                            destination: ChatView(
                                scannedObject: viewModel.activeLocation.name(for: appLanguage),
                                coordinate: viewModel.activeLocation.coordinate
                            )
                        ) {
                            menuLabel(
                                title: appLanguage == .cantonese ? "聊天室" : "Chat View",
                                icon: "message.fill",
                                color: .purple
                            )
                        }
                        
                        NavigationLink(
                            destination: QuizView(
                                userPoints: $userPoints,
                                dynamicTopic: viewModel.activeLocation.name(for: appLanguage),
                                coordinate: viewModel.activeLocation.coordinate
                            )
                        ) {
                            menuLabel(
                                title: appLanguage == .cantonese ? "文化測驗" : "Quiz View",
                                icon: "gamecontroller.fill",
                                color: .green
                            )
                        }
                        
                        NavigationLink(
                            destination: LocationDetailView(
                                location: viewModel.activeLocation,
                                userPoints: $userPoints
                            )
                        ) {
                            menuLabel(
                                title: appLanguage == .cantonese ? "更多資訊" : "More Info",
                                icon: "map.fill",
                                color: .blue
                            )
                        }
                        
                        Button(action: toggleVoiceGuide) {
                            menuLabel(
                                title: appLanguage == .cantonese ? "語音導覽" : "Voice Guide",
                                icon: viewModel.isSpeaking
                                ? "speaker.wave.3.fill"
                                : "speaker.wave.2.fill",
                                color: .orange
                            )
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .bottomTrailing)))
                }
                
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                        showInfoMenu.toggle()
                    }
                } label: {
                    Image(systemName: "info.circle.fill")
                        .resizable()
                        .frame(width: 50, height: 50)
                        .foregroundColor(.white)
                        .background(Color.black.opacity(0.6))
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.3), radius: 5, x: 0, y: 4)
                }
            }
        }
        
        private func menuLabel(title: String, icon: String, color: Color) -> some View {
            HStack {
                Text(title)
                Image(systemName: icon)
            }
            .font(.subheadline).bold()
            .foregroundColor(.white)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(color.opacity(0.9))
            .cornerRadius(20)
        }
        
        private var statusCard: some View {
            VStack(spacing: 8) {
                if isDevModeActive {
                    Toggle(isOn: $viewModel.isDeveloperMode) {
                        HStack {
                            Image(systemName: "ladybug.fill")
                            Text(appLanguage.localizedString(for: "ar.devMode"))
                        }
                        .font(.footnote).foregroundColor(.amber)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .amber))
                    .padding(.horizontal, 8)
                    
                    Divider().background(Color.white.opacity(0.2))
                }
                statusBanner
            }
            .padding(12)
            .background(Color.black.opacity(0.8))
            .cornerRadius(16)
            .padding(.horizontal)
        }
        
        @ViewBuilder
        private var errorBanner: some View {
            if let error = viewModel.trackingError {
                Text(error)
                    .font(.subheadline)
                    .foregroundColor(.white)
                    .padding()
                    .background(Color.red.opacity(0.85))
                    .cornerRadius(12)
                    .padding(.horizontal)
            }
        }
        
        @ViewBuilder
        private var developerLockButton: some View {
            if isDevModeActive && viewModel.isDeveloperMode && !viewModel.isContourLocked {
                Button { viewModel.forceLockTrigger.send() } label: {
                    HStack {
                        Image(systemName: "bolt.fill")
                        Text(appLanguage.localizedString(for: "ar.forceLock"))
                    }
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.orange)
                    .cornerRadius(14)
                }
                .padding(.horizontal, 16)
            }
        }
        
        @ViewBuilder
        private var statusBanner: some View {
            HStack(spacing: 10) {
                Image(systemName: statusIcon)
                    .foregroundColor(statusIconColor)
                Text(statusText)
                    .font(.subheadline).bold()
                    .foregroundColor(.white)
                Spacer()
            }
        }
        
        private var statusIcon: String {
            if viewModel.isContourLocked { return "checkmark.seal.fill" }
            return viewModel.isWithinGeofence ? "viewfinder" : "location.fill"
        }
        
        private var statusIconColor: Color {
            if viewModel.isContourLocked { return .green }
            return viewModel.isWithinGeofence ? .yellow : .secondary
        }
        
        private var statusText: String {
            if viewModel.isContourLocked {
                return appLanguage.localizedString(for: "ar.visualLocked")
            } else if viewModel.isWithinGeofence {
                return appLanguage.localizedString(for: "ar.withinRange")
            } else {
                return String(
                    format: appLanguage.localizedString(for: "ar.away"),
                    viewModel.distanceToActiveLocation
                )
            }
        }
        
        @ViewBuilder
        private var controlPanel: some View {
            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(appLanguage.localizedString(for: "ar.selectEra"))
                        .font(.caption).foregroundColor(.secondary)
                    Picker(appLanguage.localizedString(for: "ar.era"),
                           selection: $viewModel.selectedEraIndex) {
                        Text("1916–1920").tag(0)
                        Text("1930–1940").tag(1)
                    }
                           .pickerStyle(.segmented)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(appLanguage.localizedString(for: "ar.historical"))
                            .font(.caption2)
                        Spacer()
                        Text(appLanguage.localizedString(for: "ar.blend"))
                            .font(.caption).bold()
                        Spacer()
                        Text(appLanguage.localizedString(for: "ar.present"))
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
        }
        
        private func loadGuideForCurrentLocation() {
            print("🔍 [Guide] Searching for: '\(scannedLocationName)'")
            
            guard let url = Bundle.main.url(forResource: "guide", withExtension: "json") else {
                print("❌ [Guide] guide.json NOT FOUND")
                guideText = fallbackGuideText
                return
            }
            
            do {
                let data = try Data(contentsOf: url)
                let guides = try JSONDecoder().decode([GuideItem].self, from: data)
                
                let normalized = normalizedLandmarkKey
                
                if let guide = guides.first(where: {
                    $0.landmark.lowercased() == normalized.lowercased() ||
                    $0.landmark.lowercased().contains(normalized.lowercased()) ||
                    normalized.lowercased().contains($0.landmark.lowercased())
                }) {
                    guideText = appLanguage == .cantonese ? guide.text_zh : guide.text_en
                } else {
                    guideText = fallbackGuideText
                }
            } catch {
                guideText = fallbackGuideText
            }
        }
        
        private var normalizedLandmarkKey: String {
            let lower = scannedLocationName.lowercased()
            if lower.contains("鐘樓") || lower.contains("clock") {
                return "Clock Tower"
            } else if lower.contains("凌霄閣") || lower.contains("peak") || lower.contains("山頂") {
                return "The Peak Tower"
            }
            return scannedLocationName
        }
        
        private var fallbackGuideText: String {
            appLanguage == .cantonese ? "歡迎嚟到呢個古蹟。" : "Welcome to this heritage site."
        }
        
        private func toggleVoiceGuide() {
            if viewModel.isSpeaking {
                viewModel.stopSpeaking()
                return
            }
            
            guard !guideText.isEmpty else { return }
            
            let paragraphs = guideText.components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            
            if paragraphs.isEmpty {
                let utterance = AVSpeechUtterance(string: guideText)
                let langCode = appLanguage == .cantonese ? "zh-HK" : "en-US"
                utterance.voice = AVSpeechSynthesisVoice(language: langCode)
                utterance.rate = 0.48
                utterance.pitchMultiplier = 1.0
                utterance.volume = 0.9
                viewModel.speechSynthesizer.speak(utterance)
                viewModel.isSpeaking = true
                return
            }
            
            pendingParagraphs = paragraphs
            currentParagraphIndex = 0
            speakNextParagraph()
        }
        
        private func speakNextParagraph() {
            
            guard currentParagraphIndex < pendingParagraphs.count else {
                viewModel.isSpeaking = false
                pendingParagraphs = []
                currentParagraphIndex = 0
                return
            }
            
            let currentText = pendingParagraphs[currentParagraphIndex]
            let utterance = AVSpeechUtterance(string: currentText)
            let langCode = appLanguage == .cantonese ? "zh-HK" : "en-US"
            utterance.voice = AVSpeechSynthesisVoice(language: langCode)
            utterance.rate = 0.48
            utterance.pitchMultiplier = 1.0
            utterance.volume = 0.9
            
            if currentParagraphIndex < pendingParagraphs.count - 1 {
                utterance.postUtteranceDelay = 0.7
            }
            
            viewModel.speechSynthesizer.speak(utterance)
            viewModel.isSpeaking = true
            currentParagraphIndex += 1
        }
        
    }
    
    struct ARViewContainer: UIViewRepresentable {
        @ObservedObject var viewModel: ARCameraViewModel
        
        func makeUIView(context: Context) -> ARView {
            let arView = ARView(frame: .zero)
            arView.session.delegate = context.coordinator
            context.coordinator.arView = arView
            
            arView.environment.sceneUnderstanding.options.insert(.occlusion)
            startARSession(arView)
            context.coordinator.setupBindings()
            return arView
        }
        
        func updateUIView(_ uiView: ARView, context: Context) {}
        
        func makeCoordinator() -> ARCoordinator {
            ARCoordinator(viewModel: viewModel)
        }
        
        private func startARSession(_ arView: ARView) {
            if ARGeoTrackingConfiguration.isSupported {
                let config = ARGeoTrackingConfiguration()
                config.planeDetection = [.vertical]
                arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
            } else {
                let config = ARWorldTrackingConfiguration()
                config.environmentTexturing = .automatic
                config.planeDetection = [.horizontal, .vertical]
                arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
            }
        }
    }
    
    final class ARCoordinator: NSObject, ARSessionDelegate {
        
        let viewModel: ARCameraViewModel
        weak var arView: ARView?
        
        private let visionQueue = DispatchQueue(
            label: "com.heritage.visionQueue",
            qos: .userInteractive
        )
        private var isProcessingContour = false
        private var lastVisionProcessTime: TimeInterval = 0
        private let visionProcessingInterval: TimeInterval = 0.1
        
        private var cancellables = Set<AnyCancellable>()
        
        private var presentModel: Entity?
        private var era1916Model: Entity?
        private var era1930Model: Entity?
        
        private var clockTowerAnchor: AnchorEntity?
        private let targetAspectRatio: Float = HeritageConstants.clockTower.aspectRatio
        
        init(viewModel: ARCameraViewModel) {
            self.viewModel = viewModel
            super.init()
            preloadAllEraModels()
        }
        
        func setupBindings() {
            cancellables.removeAll()
            
            viewModel.forceLockTrigger
                .receive(on: DispatchQueue.main)
                .sink { [weak self] in self?.executeDeveloperForceLock() }
                .store(in: &cancellables)
            
            viewModel.$selectedEraIndex
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    self.updateModelBlend(ratio: self.viewModel.timeBlendRatio)
                }
                .store(in: &cancellables)
            
            viewModel.$timeBlendRatio
                .receive(on: DispatchQueue.main)
                .sink { [weak self] ratio in self?.updateModelBlend(ratio: ratio) }
                .store(in: &cancellables)
            
            viewModel.$modelScale
                .receive(on: DispatchQueue.main)
                .sink { [weak self] scale in
                    guard let self = self, let anchor = self.clockTowerAnchor else { return }
                    
                    anchor.scale = SIMD3<Float>(scale, scale, scale)
                }
                .store(in: &cancellables)
            
            viewModel.$modelScreenPosition
                        .compactMap { $0 }
                        .receive(on: DispatchQueue.main)
                        .sink { [weak self] screenCenter in
                            self?.moveModel(to: screenCenter)
                        }
                        .store(in: &cancellables)
                }

                private func moveModel(to screenCenter: CGPoint) {
                    guard let arView = arView, let anchor = clockTowerAnchor else { return }
                    
                let results = arView.raycast(
                    from: screenCenter,
                    allowing: .estimatedPlane,
                    alignment: .any
                )
                
                if let hit = results.first {
                    let position = SIMD3<Float>(
                        hit.worldTransform.columns.3.x,
                        hit.worldTransform.columns.3.y,
                        hit.worldTransform.columns.3.z
                    )
                    anchor.position = mix(anchor.position, position, t: 0.3)
                }
            }
        
        private func preloadAllEraModels() {
            Task {
                presentModel  = (try? await Entity.load(named: "now.usdz"))
                ?? createFallbackMesh(color: .systemBlue)
                era1916Model  = (try? await Entity.load(named: "1916-1920.usdz"))
                ?? createFallbackMesh(color: .systemRed)
                era1930Model  = (try? await Entity.load(named: "1930-1940.glb"))
                ?? createFallbackMesh(color: .systemGreen)
                
                await MainActor.run {
                    if let present = self.presentModel { self.centerEntityPivot(present) }
                    if let era1916 = self.era1916Model { self.centerEntityPivot(era1916) }
                    if let era1930 = self.era1930Model { self.centerEntityPivot(era1930) }
                    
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
            guard currentTime - lastVisionProcessTime >= visionProcessingInterval,
                  !isProcessingContour else { return }
            
            isProcessingContour = true
            lastVisionProcessTime = currentTime
            
            let pixelBuffer = frame.capturedImage
            let cameraTransform = frame.camera.transform
            
            visionQueue.async { [weak self] in
                self?.performContourRequest(on: pixelBuffer, cameraTransform: cameraTransform)
            }
        }
        
        func session(_ session: ARSession, didFailWithError error: Error) {
            Task { @MainActor in
                self.viewModel.trackingError = "AR Session Failed: \(error.localizedDescription)"
            }
        }
        
        private func performContourRequest(
            on pixelBuffer: CVPixelBuffer,
            cameraTransform: simd_float4x4
        ) {
            defer { isProcessingContour = false }
            
            let request = VNDetectContoursRequest { [weak self] req, _ in
                guard let self,
                      let results = req.results as? [VNContoursObservation] else { return }
                self.analyzeContours(results, cameraTransform: cameraTransform)
            }
            request.contrastPivot = NSNumber(value: 0.5)
            request.detectsDarkOnLight = false
            
            let handler = VNImageRequestHandler(
                cvPixelBuffer: pixelBuffer,
                orientation: .right,
                options: [:]
            )
            try? handler.perform([request])
        }
        
        private func analyzeContours(
            _ observations: [VNContoursObservation],
            cameraTransform: simd_float4x4
        ) {
            guard let firstObservation = observations.first else { return }
            
            let isDev = DispatchQueue.main.sync { viewModel.isDeveloperMode }
            let minRatio: Float = isDev ? 1.5 : targetAspectRatio * 0.7
            let maxRatio: Float = isDev ? 6.0 : targetAspectRatio * 1.5
            
            var bestContour: VNContour?
            var maxArea: Float = 0
            
            for contour in firstObservation.topLevelContours {
                let bbox = contour.normalizedPath.boundingBox
                let ratio = Float(bbox.height) / max(0.001, Float(bbox.width))
                guard ratio > minRatio, ratio < maxRatio else { continue }
                
                let area = Float(bbox.width * bbox.height)
                if area > maxArea {
                    maxArea = area
                    bestContour = contour
                }
            }
            
            guard let target = bestContour else { return }
            
            let bbox = target.normalizedPath.boundingBox
            let screenCenter = CGPoint(x: bbox.midX, y: 1.0 - bbox.midY)
            
            DispatchQueue.main.async { [weak self] in
                self?.performRaycastAndLock(
                    screenCenter: screenCenter,
                    cameraTransform: cameraTransform
                )
            }
        }
        
        private func performRaycastAndLock(
            screenCenter: CGPoint,
            cameraTransform: simd_float4x4
        ) {
            guard let arView else { return }
            
            let results = arView.raycast(
                from: screenCenter,
                allowing: .estimatedPlane,
                alignment: .vertical
            )
            guard let hit = results.first else { return }
            
            let position = SIMD3<Float>(
                hit.worldTransform.columns.3.x,
                hit.worldTransform.columns.3.y,
                hit.worldTransform.columns.3.z
            )
            
            let rotation = lookAtRotation(from: cameraTransform.columns.3, to: position)
            alignAndLockModel(at: position, rotation: rotation)
        }
        
        private func executeDeveloperForceLock() {
            guard let arView,
                  let frame = arView.session.currentFrame else { return }
            
            let position: SIMD3<Float>
            if let hit = arView.raycast(
                from: CGPoint(x: 0.5, y: 0.5),
                allowing: .estimatedPlane,
                alignment: .any
            ).first {
                position = SIMD3<Float>(
                    hit.worldTransform.columns.3.x,
                    hit.worldTransform.columns.3.y,
                    hit.worldTransform.columns.3.z
                )
            } else {
                let cam = frame.camera.transform
                let forward = -SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
                let origin  = SIMD3<Float>(cam.columns.3.x,  cam.columns.3.y,  cam.columns.3.z)
                position = origin + forward * 2.5
            }
            
            let rotation = lookAtRotation(from: frame.camera.transform.columns.3, to: position)
            alignAndLockModel(at: position, rotation: rotation)
        }
        
        private func lookAtRotation(from origin: SIMD4<Float>, to target: SIMD3<Float>) -> simd_quatf {
            let o = SIMD3<Float>(origin.x, target.y, origin.z)
            let rawDir = target - o
            let len = length(rawDir)
            guard len > 1e-4 else { return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }
            let dir = rawDir / len
            return simd_quatf(from: SIMD3<Float>(0, 0, -1), to: dir)
        }
        
        private func alignAndLockModel(at position: SIMD3<Float>, rotation: simd_quatf) {
            guard let arView else { return }
            
            if clockTowerAnchor == nil {
                let anchor = AnchorEntity(world: .zero)
                if let pm = presentModel  { anchor.addChild(pm) }
                if let e1 = era1916Model  { anchor.addChild(e1) }
                if let e2 = era1930Model  { anchor.addChild(e2) }
                arView.scene.addAnchor(anchor)
                clockTowerAnchor = anchor
                
                viewModel.isContourLocked = true
                viewModel.sessionStateText = "Visual locked: \(viewModel.activeLocation.nameEN)"
            }
            
            if let anchor = clockTowerAnchor {
                anchor.position    = mix(anchor.position,    position, t: 0.15)
                anchor.orientation = simd_slerp(anchor.orientation, rotation, 0.15)
            }
            
            updateModelBlend(ratio: viewModel.timeBlendRatio)
        }
        
        func updateModelBlend(ratio: Float) {
            let presentOpacity    = ratio
            let historicalOpacity = 1.0 - ratio
            
            applyOpacity(presentOpacity, to: presentModel)
            
            if viewModel.selectedEraIndex == 0 {
                applyOpacity(historicalOpacity, to: era1916Model)
                applyOpacity(0.0,              to: era1930Model)
            } else {
                applyOpacity(0.0,              to: era1916Model)
                applyOpacity(historicalOpacity, to: era1930Model)
            }
        }
        
        private func applyOpacity(_ opacity: Float, to entity: Entity?) {
            guard let entity else { return }
            entity.isEnabled = opacity > 0.001
            modifyMaterials(for: entity, opacity: opacity)
        }
        
        private func modifyMaterials(for entity: Entity, opacity: Float) {
            if let model = entity as? ModelEntity {
                let updated = model.model?.materials.map { mat -> RealityKit.Material in
                    if var m = mat as? SimpleMaterial {
                        let c = m.color.tint
                        m.color = .init(tint: c.withAlphaComponent(CGFloat(opacity)))
                        return m
                    } else if var m = mat as? UnlitMaterial {
                        let c = m.color.tint
                        m.color = .init(tint: c.withAlphaComponent(CGFloat(opacity)))
                        return m
                    }
                    return mat
                } ?? []
                model.model?.materials = updated
            }
            
            for child in entity.children {
                modifyMaterials(for: child, opacity: opacity)
            }
        }
        
        private func centerEntityPivot(_ entity: Entity) {
            let bounds = entity.visualBounds(relativeTo: nil)
            entity.position = SIMD3<Float>(
                -bounds.center.x,
                 -bounds.center.y,
                 -bounds.center.z
            )
        }
    }
    
    extension Color {
        static let amber = Color(red: 1.0, green: 0.75, blue: 0.0)
    }
    
    struct ScalableBoundingBox: View {
        @Binding var modelScale: Float
        
        @Binding var screenPosition: CGPoint?
        let defaultPosition: CGPoint
        
        @State private var lastScale: Float = 1.0
        @State private var startPosition: CGPoint = .zero
        
        private let baseWidth: CGFloat = 150
        private let baseHeight: CGFloat = 250
        
        var body: some View {
            ZStack {
                Rectangle()
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 3, dash: [10]))
                    .background(Color.yellow.opacity(0.1))
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                if startPosition == .zero {
                                    startPosition = screenPosition ?? defaultPosition
                                }
                                screenPosition = CGPoint(
                                    x: startPosition.x + value.translation.width,
                                    y: startPosition.y + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                startPosition = .zero
                            }
                    )
                
                VStack {
                    HStack { cornerHandle; Spacer(); cornerHandle }
                    Spacer()
                    HStack { cornerHandle; Spacer(); cornerHandle }
                }
                .padding(-12)
            }
            .frame(width: baseWidth * CGFloat(modelScale), height: baseHeight * CGFloat(modelScale))
            .onChange(of: modelScale) { oldValue, newValue in
                lastScale = newValue
            }
            .onAppear {
                lastScale = modelScale
            }
        }
        
        private var cornerHandle: some View {
            Circle()
                .fill(Color.white)
                .frame(width: 28, height: 28)
                .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 2)
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            let delta = Float(value.translation.width + value.translation.height) / 100.0
                            let newScale = max(0.3, min(lastScale + delta, 200.0))
                            modelScale = newScale
                        }
                        .onEnded { _ in
                            lastScale = modelScale
                        }
                )
        }
    }
    
    #Preview {
        NavigationStack {
            ARCameraView()
        }
    }
