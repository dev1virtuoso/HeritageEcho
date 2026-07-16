import SwiftUI
import RealityKit
import ARKit
import Vision
import Combine

enum TutorialState: Equatable {
    case scanning
    case processing
    case identified(String)
    case completed
}

@MainActor
class TutorialViewModel: ObservableObject {
    @Published var state: TutorialState = .scanning
    @Published var arError: String? = nil
    
    func reset() {
        state = .scanning
        arError = nil
    }
}

struct TutorialView: View {
    @StateObject private var viewModel = TutorialViewModel()
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    @Binding var userPoints: Int
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        ZStack {
            TutorialARViewContainer(viewModel: viewModel).ignoresSafeArea()
            
            VStack {
                Spacer()
                VStack(spacing: 16) {
                    instructionHeader
                    Text(instructionText).font(.body).multilineTextAlignment(.center).foregroundColor(.white)
                    
                    if case .identified(let objectName) = viewModel.state {
                        VStack(spacing: 12) {
                            NavigationLink(destination: ChatView(scannedObject: objectName)) {
                                ActionButton(title: String(format: appLanguage.localizedString(for: "tut.talkAI"), objectName.capitalized), color: .purple, icon: "brain")
                            }
                            NavigationLink(destination: QuizView(userPoints: $userPoints, dynamicTopic: objectName)) {
                                ActionButton(title: String(format: appLanguage.localizedString(for: "tut.quizAI"), objectName.capitalized), color: .green, icon: "gamecontroller")
                            }
                            Button(action: finishTutorial) {
                                ActionButton(title: appLanguage.localizedString(for: "tut.claim"), color: .blue, icon: "checkmark.seal.fill")
                            }
                        }
                        .padding(.top, 10)
                    }
                }
                .padding().background(.ultraThinMaterial).environment(\.colorScheme, .dark).cornerRadius(20).padding(.horizontal, 24).padding(.bottom, 40)
            }
            
            if viewModel.state == .processing {
                Color.black.opacity(0.4).ignoresSafeArea()
                ProgressView(appLanguage.localizedString(for: "tut.analyzing")).padding().background(.ultraThinMaterial).cornerRadius(12)
            }
        }
        .navigationTitle(appLanguage == .cantonese ? "AI 視覺掃描器" : "AI Vision Scanner")
        .onDisappear { viewModel.reset() }
    }
    
    @ViewBuilder
    private var instructionHeader: some View {
        HStack {
            Image(systemName: iconName).font(.title).foregroundColor(iconColor)
            Text(titleText).font(.title2).bold().foregroundColor(.white)
        }
    }
    
    private var instructionText: String {
        switch viewModel.state {
        case .scanning: return appLanguage.localizedString(for: "tut.scanDesc")
        case .processing: return appLanguage.localizedString(for: "tut.procDesc")
        case .identified(let name): return String(format: appLanguage.localizedString(for: "tut.identDesc"), name.capitalized)
        case .completed: return appLanguage.localizedString(for: "tut.compDesc")
        }
    }
    
    private var titleText: String {
        switch viewModel.state {
        case .scanning: return appLanguage.localizedString(for: "tut.scanObj")
        case .processing: return appLanguage.localizedString(for: "tut.processing")
        case .identified: return appLanguage.localizedString(for: "tut.identified")
        case .completed: return appLanguage.localizedString(for: "tut.complete")
        }
    }
    
    private var iconName: String {
        switch viewModel.state {
        case .scanning: return "viewfinder"
        case .processing: return "hourglass"
        case .identified: return "sparkles"
        case .completed: return "checkmark.seal.fill"
        }
    }
    
    private var iconColor: Color {
        switch viewModel.state {
        case .scanning: return .blue
        case .processing: return .yellow
        case .identified: return .orange
        case .completed: return .green
        }
    }
    
    private func finishTutorial() {
        userPoints += 100
        viewModel.state = .completed
        dismiss()
    }
}

struct ActionButton: View {
    let title: String
    let color: Color
    let icon: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
            Text(title)
                .font(.headline)
        }
        .foregroundColor(.white)
        .frame(maxWidth: .infinity)
        .padding()
        .background(color)
        .cornerRadius(16)
    }
}

struct TutorialARViewContainer: UIViewRepresentable {
    @ObservedObject var viewModel: TutorialViewModel
    
    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.session.delegate = context.coordinator
        let config = ARWorldTrackingConfiguration()
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
        
        let tapGesture = UITapGestureRecognizer(target: context.coordinator, action: #selector(context.coordinator.handleTap(_:)))
        arView.addGestureRecognizer(tapGesture)
        
        context.coordinator.arView = arView
        return arView
    }
    
    func updateUIView(_ uiView: ARView, context: Context) {}
    func makeCoordinator() -> TutorialARCoordinator {
        TutorialARCoordinator(viewModel: viewModel)
    }
}

class TutorialARCoordinator: NSObject, ARSessionDelegate {
    let viewModel: TutorialViewModel
    weak var arView: ARView?
    
    init(viewModel: TutorialViewModel) {
        self.viewModel = viewModel
    }
    
    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        guard viewModel.state == .scanning,
              let currentFrame = arView?.session.currentFrame else { return }
        
        DispatchQueue.main.async {
            self.viewModel.state = .processing
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
        }
        
        let pixelBuffer = currentFrame.capturedImage
        classifyImage(pixelBuffer: pixelBuffer)
    }
    
    private func classifyImage(pixelBuffer: CVPixelBuffer) {
        let request = VNClassifyImageRequest { [weak self] request, error in
            guard let results = request.results as? [VNClassificationObservation],
                  let topResult = results.first else {
                DispatchQueue.main.async { self?.viewModel.state = .scanning }
                return
            }
            
            let objectName = topResult.identifier.components(separatedBy: ",").first ?? topResult.identifier
            
            DispatchQueue.main.async {
                self?.viewModel.state = .identified(objectName)
            }
        }
        
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        DispatchQueue.global(qos: .userInitiated).async {
            try? handler.perform([request])
        }
    }
}

#Preview {
    TutorialView(userPoints: .constant(0))
}
