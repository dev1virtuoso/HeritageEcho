import SwiftUI
import Combine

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
    
    var isScoreSettled: Bool = false
    
    private let ollamaHostIP = ProcessInfo.processInfo.environment["OLLAMA_HOST_IP"] ?? "127.0.0.1"
    private let ollamaModel = ProcessInfo.processInfo.environment["OLLAMA_MODEL_TAG"] ?? "gemma4:e4b-mlx"
    
    var currentQuestion: QuizQuestion? {
        guard !questions.isEmpty && currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }
    
    var progress: Double {
        guard !questions.isEmpty else { return 0.0 }
        return Double(currentIndex) / Double(questions.count)
    }
    
    func startDynamicGame(topic: String) async {
        self.isLoading = true
        self.isLoadingFailed = false
        
        let prompt = "Generate 2 trivia multiple-choice questions about '\(topic)'. Output ONLY a valid JSON array format. Do not include markdown tags like ```json. The keys must be: 'question' (string), 'options' (array of 4 strings), 'correctIndex' (integer 0-3), and 'explanation' (string)."
        
        let requestBody = OllamaChatRequest(
            model: ollamaModel,
            messages: [OllamaMessage(role: "user", content: prompt)],
            stream: false
        )
        
        guard let url = URL(string: "http://\(ollamaHostIP):11434/api/chat") else {
            print("[Ollama Engine] Invalid configuration URL targeting host: \(ollamaHostIP)")
            self.isLoadingFailed = true
            self.isLoading = false
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30.0
        
        do {
            request.httpBody = try JSONEncoder().encode(requestBody)
            print("[Ollama Engine] Dispatching generation request to model '\(ollamaModel)'")
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            
            guard httpResponse.statusCode == 200 else {
                print("[Ollama Engine] HTTP Inference failure protocol status code: \(httpResponse.statusCode)")
                throw URLError(.badServerResponse)
            }
            
            let decodedResponse = try JSONDecoder().decode(OllamaChatResponse.self, from: data)
            
            var jsonString = decodedResponse.message.content.trimmingCharacters(in: .whitespacesAndNewlines)
            
            if jsonString.hasPrefix("```json") {
                jsonString = jsonString.replacingOccurrences(of: "```json", with: "")
            }
            if jsonString.hasSuffix("```") {
                jsonString = String(jsonString.dropLast(3))
            }
            jsonString = jsonString.trimmingCharacters(in: .whitespacesAndNewlines)
            
            guard let jsonData = jsonString.data(using: .utf8) else {
                print("[Ollama Engine] Failed to sequence down text into binary token buffers.")
                throw URLError(.cannotDecodeContentData)
            }
            
            let generatedQuestions = try JSONDecoder().decode([QuizQuestion].self, from: jsonData)
            
            self.questions = generatedQuestions
            self.currentIndex = 0
            self.score = 0
            self.isGameOver = false
            self.isScoreSettled = false
            self.isLoading = false
            self.resetTurn()
            print("[Ollama Engine] Successfully populated dynamic local questions from \(ollamaModel)")
            
        } catch {
            print("[Ollama Engine] Generation pipeline error caught: \(error.localizedDescription)")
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
    
    init(userPoints: Binding<Int>, dynamicTopic: String? = nil) {
        self._userPoints = userPoints
        self.dynamicTopic = dynamicTopic
    }
    
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            
            if viewModel.isLoading {
                VStack {
                    ProgressView()
                    Text("AI is generating your custom quiz...")
                        .font(.headline)
                        .padding(.top)
                }
            } else if viewModel.isLoadingFailed {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundColor(.yellow)
                    Text("Failed to generate AI Questions.")
                        .font(.headline)
                }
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
                    Spacer()
                }
                .padding(.top)
            }
        }
        .navigationTitle(dynamicTopic != nil ? "\(dynamicTopic!.capitalized) Challenge" : "Culture Challenge")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task { await viewModel.startDynamicGame(topic: dynamicTopic ?? "Hong Kong History") }
        }
    }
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
