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
    @Binding var userPoints: Int
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        ZStack {
            TutorialARViewContainer(viewModel: viewModel)
                .ignoresSafeArea()
            
            VStack {
                Spacer()
                
                VStack(spacing: 16) {
                    instructionHeader
                    
                    Text(instructionText)
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.white)
                    
                    if case .identified(let objectName) = viewModel.state {
                        VStack(spacing: 12) {
                            NavigationLink(destination: ChatView(scannedObject: objectName)) {
                                ActionButton(title: "Talk to AI about \(objectName.capitalized)", color: .purple, icon: "brain")
                            }
                            
                            NavigationLink(destination: QuizView(userPoints: $userPoints, dynamicTopic: objectName)) {
                                ActionButton(title: "Take a Quiz on \(objectName.capitalized)", color: .green, icon: "gamecontroller")
                            }
                            
                            Button(action: finishTutorial) {
                                ActionButton(title: "Finish & Claim 100 Pts", color: .blue, icon: "checkmark.seal.fill")
                            }
                        }
                        .padding(.top, 10)
                    }
                }
                .padding()
                .background(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .cornerRadius(20)
                .padding(.horizontal, 24)
                .padding(.bottom, 40)
                .shadow(radius: 10)
            }
            
            if viewModel.state == .processing {
                Color.black.opacity(0.4).ignoresSafeArea()
                ProgressView("Analyzing Object...")
                    .padding()
                    .background(.ultraThinMaterial)
                    .cornerRadius(12)
            }
        }
        .navigationTitle("AI Vision Scanner")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            viewModel.reset()
        }
    }
    
    @ViewBuilder
    private var instructionHeader: some View {
        HStack {
            Image(systemName: iconName)
                .font(.title)
                .foregroundColor(iconColor)
            Text(titleText)
                .font(.title2)
                .bold()
                .foregroundColor(.white)
        }
    }
    
    private var instructionText: String {
        switch viewModel.state {
        case .scanning: return "Point your camera at any everyday object (like a cup, laptop, or chair) and tap the screen to scan it."
        case .processing: return "Our AI is identifying the object..."
        case .identified(let name): return "Object detected: \(name.capitalized)! Choose an interaction below."
        case .completed: return "Tutorial Complete!"
        }
    }
    
    private var titleText: String {
        switch viewModel.state {
        case .scanning: return "Scan an Object"
        case .processing: return "Processing"
        case .identified: return "Object Identified"
        case .completed: return "Complete"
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
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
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
