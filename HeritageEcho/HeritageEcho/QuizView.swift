import SwiftUI
import Combine
import MediaPipeTasksGenAI

struct QuizQuestion: Identifiable, Decodable {
    var id = UUID()
    let question: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
    
    enum CodingKeys: String, CodingKey {
        case question
        case options
        case correctIndex
        case explanation
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.question = try container.decode(String.self, forKey: .question)
        self.options = try container.decode([String].self, forKey: .options)
        self.correctIndex = try container.decode(Int.self, forKey: .correctIndex)
        self.explanation = try container.decode(String.self, forKey: .explanation)
        self.id = UUID()
    }
}

@MainActor
class QuizViewModel: ObservableObject {
    @Published var questions: [QuizQuestion] = []
    @Published var currentIndex: Int = 0
    @Published var score: Int = 0
    
    @Published var selectedOptionIndex: Int? = nil
    @Published var isAnswerSubmitted: Bool = false
    @Published var isGameOver: Bool = false
    @Published var isLoading: Bool = true
    @Published var isLoadingFailed: Bool = false
    @Published var isModelLoaded: Bool = false
    @Published var errorMessage: String? = nil
    
    @Published var rawAIResponse: String? = nil
    
    var isScoreSettled: Bool = false
    private var llmInference: LlmInference?
    
    var currentQuestion: QuizQuestion? {
        guard !questions.isEmpty && currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }
    
    var progress: Double {
        guard !questions.isEmpty else { return 0.0 }
        return Double(currentIndex) / Double(questions.count)
    }
    
    init() {
        Task {
            await initializeLocalEngine()
        }
    }
    
    private func initializeLocalEngine() async {
        guard let modelPath = Bundle.main.path(forResource: "gemma-2b-it-gpu-int4", ofType: "bin") else {
            self.errorMessage = "Gemma local model file (.bin) not found in Xcode Bundle Resources."
            self.isLoading = false
            self.isLoadingFailed = true
            return
        }
        
        let options = LlmInference.Options(modelPath: modelPath)
        options.maxTokens = 1024
        
        do {
            let inferenceTask = try LlmInference(options: options)
            self.llmInference = inferenceTask
            self.isModelLoaded = true
        } catch {
            self.errorMessage = "Failed to initialize MediaPipe LlmInference: \(error.localizedDescription)"
            self.isLoading = false
            self.isLoadingFailed = true
        }
    }
    
    func startDynamicGame(topic: String) async {
        guard isModelLoaded, let inferenceTask = llmInference else {
            self.isLoadingFailed = true
            self.isLoading = false
            self.rawAIResponse = "Load Failed - Gemma model is not loaded."
            return
        }
        
        self.isLoading = true
        self.isLoadingFailed = false
        self.rawAIResponse = "Generating response from Gemma..."
        
        let prompt = """
        You are a strict trivia quiz generator. You must output ONLY a raw JSON array matching the template. Do not write explanations, markdown, or code blocks.

        [Template]
        [
          {
            "question": "What is the capital of France?",
            "options": ["Paris", "London", "Berlin", "Madrid"],
            "correctIndex": 0,
            "explanation": "Paris has been the capital of France since the late 10th century."
          }
        ]

        Generate exactly 10 multiple-choice questions about the topic '\(topic)'.
        JSON Output:
        """
        
        Task.detached(priority: .userInitiated) { [prompt, inferenceTask] in
            do {
                let responseText = try inferenceTask.generateResponse(inputText: prompt)
                
                await MainActor.run {
                    self.rawAIResponse = responseText.isEmpty ? "[Received Empty String from Engine]" : responseText
                    self.parseAndLoadQuestions(from: responseText)
                }
            } catch {
                await MainActor.run {
                    print("[MediaPipe GenAI] On-device inference error: \(error.localizedDescription)")
                    self.errorMessage = error.localizedDescription
                    self.rawAIResponse = "Inference Failed\nError: \(error.localizedDescription)"
                    self.isLoadingFailed = true
                    self.isLoading = false
                }
            }
        }
    }
    
    private func parseAndLoadQuestions(from responseText: String) {
        var cleanJSON = responseText
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        if let start = cleanJSON.firstIndex(of: "["),
           let end = cleanJSON.lastIndex(of: "]") {
            cleanJSON = String(cleanJSON[start...end])
        } else {
            self.errorMessage = "Response format was not a valid JSON array."
            self.isLoadingFailed = true
            self.isLoading = false
            return
        }
        
        guard let jsonData = cleanJSON.data(using: .utf8) else {
            self.errorMessage = "Cannot encode model text to UTF-8."
            self.isLoadingFailed = true
            self.isLoading = false
            return
        }
        
        do {
            let generatedQuestions = try JSONDecoder().decode([QuizQuestion].self, from: jsonData)
            
            self.questions = generatedQuestions
            self.currentIndex = 0
            self.score = 0
            self.isGameOver = false
            self.isScoreSettled = false
            self.isLoading = false
            self.resetTurn()
        } catch {
            print("[Parser] JSON parsing error: \(error)")
            self.errorMessage = "Parsing Error: \(error.localizedDescription)\nOutput snippet: \(cleanJSON.prefix(50))..."
            self.isLoadingFailed = true
            self.isLoading = false
        }
    }
    
    func selectOption(_ index: Int) {
        guard let currentQuestion = currentQuestion, !isAnswerSubmitted else { return }
        selectedOptionIndex = index
        isAnswerSubmitted = true
        if index == currentQuestion.correctIndex { score += 100 }
    }
    
    func nextQuestion() {
        if currentIndex < questions.count - 1 {
            currentIndex += 1
            resetTurn()
        } else {
            isGameOver = true
        }
    }
    
    private func resetTurn() {
        selectedOptionIndex = nil
        isAnswerSubmitted = false
    }
}

struct QuizView: View {
    @StateObject private var viewModel = QuizViewModel()
    @Binding var userPoints: Int
    var dynamicTopic: String?
    
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    @State private var hasCopied: Bool = false
    
    init(userPoints: Binding<Int>, dynamicTopic: String? = nil) {
        self._userPoints = userPoints
        self.dynamicTopic = dynamicTopic
    }
    
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            
            ScrollView {
                VStack(spacing: 24) {
                    if viewModel.isLoading {
                        VStack(spacing: 16) {
                            ProgressView()
                                .scaleEffect(1.2)
                            Text(!viewModel.isModelLoaded ? "Loading on-device Gemma engine..." : "On-Device AI is writing your quiz...")
                                .font(.headline)
                                .foregroundColor(.secondary)
                                .padding(.top)
                        }
                        .frame(minHeight: 300)
                    } else if viewModel.isLoadingFailed {
                        VStack(spacing: 16) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.largeTitle)
                                .foregroundColor(.red)
                            Text("AI Quiz Generation Failed")
                                .font(.headline)
                            if let errorMsg = viewModel.errorMessage {
                                Text(errorMsg)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }
                            Button("Try Again") {
                                Task { await viewModel.startDynamicGame(topic: dynamicTopic ?? "Hong Kong History") }
                            }
                            .foregroundColor(.green)
                            .padding()
                        }
                        .frame(minHeight: 300)
                    } else if viewModel.isGameOver {
                        GameOverView(score: viewModel.score, totalMax: viewModel.questions.count * 100) {
                            Task { await viewModel.startDynamicGame(topic: dynamicTopic ?? "Hong Kong History") }
                        }
                        .onAppear {
                            if !viewModel.isScoreSettled {
                                userPoints += viewModel.score
                                viewModel.isScoreSettled = true
                            }
                        }
                        .frame(minHeight: 300)
                    } else if let currentQuestion = viewModel.currentQuestion {
                        VStack(spacing: 24) {
                            HStack {
                                Text("Question \(viewModel.currentIndex + 1) of \(viewModel.questions.count)")
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("Score: \(viewModel.score)")
                                    .font(.headline)
                                    .bold()
                                    .foregroundColor(.green)
                            }
                            .padding(.horizontal)
                            
                            ProgressView(value: viewModel.progress)
                                .tint(.green)
                                .padding(.horizontal)
                            
                            VStack(alignment: .leading, spacing: 20) {
                                Text(currentQuestion.question)
                                    .font(.title2)
                                    .bold()
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                
                                VStack(spacing: 12) {
                                    ForEach(0..<currentQuestion.options.count, id: \.self) { index in
                                        OptionButton(
                                            text: currentQuestion.options[index],
                                            isSelected: viewModel.selectedOptionIndex == index,
                                            isCorrect: index == currentQuestion.correctIndex,
                                            isSubmitted: viewModel.isAnswerSubmitted
                                        ) {
                                            withAnimation(.spring()) {
                                                viewModel.selectOption(index)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding()
                            .background(Color(uiColor: .systemBackground))
                            .cornerRadius(20)
                            .shadow(color: Color.black.opacity(0.05), radius: 10, y: 5)
                            .padding(.horizontal)
                            
                            if viewModel.isAnswerSubmitted {
                                VStack(spacing: 16) {
                                    HStack(alignment: .top) {
                                        Image(systemName: viewModel.selectedOptionIndex == currentQuestion.correctIndex ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundColor(viewModel.selectedOptionIndex == currentQuestion.correctIndex ? .green : .red)
                                            .font(.title2)
                                        
                                        Text(currentQuestion.explanation)
                                            .font(.subheadline)
                                            .foregroundColor(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer()
                                    }
                                    .padding()
                                    .background(Color(uiColor: .secondarySystemBackground))
                                    .cornerRadius(12)
                                    
                                    Button(action: {
                                        withAnimation { viewModel.nextQuestion() }
                                    }) {
                                        Text(viewModel.currentIndex == viewModel.questions.count - 1 ? "Finish Game" : "Next Question")
                                            .font(.headline)
                                            .foregroundColor(.white)
                                            .frame(maxWidth: .infinity)
                                            .padding()
                                            .background(Color.green)
                                            .cornerRadius(16)
                                    }
                                }
                                .padding(.horizontal)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                        .padding(.top)
                    }
                    
                    if isDevModeActive, let rawJSON = viewModel.rawAIResponse {
                        developerJSONConsole(rawJSON: rawJSON)
                            .padding(.horizontal)
                            .padding(.bottom, 24)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                }
            }
        }
        .navigationTitle(dynamicTopic != nil ? "\(dynamicTopic!.capitalized) Challenge" : "Culture Challenge")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: viewModel.isModelLoaded) { _, loaded in
            if loaded {
                Task { await viewModel.startDynamicGame(topic: dynamicTopic ?? "Hong Kong History") }
            }
        }
        .onAppear {
            if viewModel.isModelLoaded {
                Task { await viewModel.startDynamicGame(topic: dynamicTopic ?? "Hong Kong History") }
            }
        }
    }
    
    @ViewBuilder
    private func developerJSONConsole(rawJSON: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Raw AI JSON Output", systemImage: "terminal.fill")
                    .font(.caption)
                    .bold()
                    .foregroundColor(.orange)
                
                Spacer()
                
                Button(action: {
                    guard !rawJSON.isEmpty else { return }
                    UIPasteboard.general.string = rawJSON
                    withAnimation {
                        hasCopied = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        withAnimation {
                            hasCopied = false
                        }
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: hasCopied ? "checkmark.circle.fill" : "doc.on.doc.fill")
                        Text(hasCopied ? "Copied!" : "Copy")
                    }
                    .font(.caption2)
                    .bold()
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(rawJSON.isEmpty ? Color.gray : (hasCopied ? Color.green : Color.orange))
                    .cornerRadius(8)
                }
                .disabled(rawJSON.isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            
            ScrollView(.horizontal, showsIndicators: true) {
                Text(rawJSON.isEmpty ? "[No response received yet. Engine is idle or loading...]" : rawJSON)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(rawJSON.isEmpty ? .secondary : .amber)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.black.opacity(0.95))
            .cornerRadius(10)
            .padding([.horizontal, .bottom], 8)
        }
        .background(Color.black.opacity(0.1))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
        )
    }
    
    struct OptionButton: View {
        let text: String
        let isSelected: Bool
        let isCorrect: Bool
        let isSubmitted: Bool
        let action: () -> Void
        
        var body: some View {
            Button(action: action) {
                HStack {
                    Text(text)
                        .font(.body)
                        .foregroundColor(textColor)
                    Spacer()
                    if isSubmitted {
                        if isCorrect {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                        } else if isSelected && !isCorrect {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.red)
                        }
                    }
                }
                .padding()
                .background(backgroundColor)
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(borderColor, lineWidth: 2))
            }
            .disabled(isSubmitted)
        }
        
        private var backgroundColor: Color {
            if !isSubmitted { return Color(uiColor: .systemGray6) }
            if isCorrect { return Color.green.opacity(0.15) }
            if isSelected && !isCorrect { return Color.red.opacity(0.15) }
            return Color(uiColor: .systemGray6).opacity(0.5)
        }
        
        private var borderColor: Color {
            if !isSubmitted { return isSelected ? .green : .clear }
            if isCorrect { return .green }
            if isSelected && !isCorrect { return .red }
            return .clear
        }
        
        private var textColor: Color {
            if !isSubmitted { return .primary }
            if isCorrect { return .green }
            if isSelected && !isCorrect { return .red }
            return .secondary
        }
    }
    
    struct GameOverView: View {
        let score: Int
        let totalMax: Int
        let playAgainAction: () -> Void
        
        var body: some View {
            VStack(spacing: 24) {
                Image(systemName: "star.circle.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.yellow)
                Text("Quiz Completed!")
                    .font(.largeTitle)
                    .bold()
                Text("You scored")
                    .font(.title3)
                    .foregroundColor(.secondary)
                Text("\(score) / \(totalMax)")
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .foregroundColor(.green)
                
                Button(action: playAgainAction) {
                    Text("Play Again")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.green)
                        .cornerRadius(16)
                }
                .padding(.top, 20)
                .padding(.horizontal, 40)
            }
        }
    }
    
    #Preview {
        QuizView(userPoints: .constant(0))
    }
}
