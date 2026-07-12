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

struct QuizDataLoader {
    static func loadLocalJSON() -> [QuizQuestion] {
        guard let url = Bundle.main.url(forResource: "QuizData", withExtension: "json") else {
            print("Error: Could not find QuizData.json in the main bundle.")
            return []
        }
        
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            return try decoder.decode([QuizQuestion].self, from: data)
        } catch {
            print("Error: Failed to parse QuizData.json - \(error)")
            return []
        }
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
    @Published var isLoadingFailed: Bool = false
    
    var isScoreSettled: Bool = false
    
    var currentQuestion: QuizQuestion? {
        guard !questions.isEmpty && currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }
    
    var progress: Double {
        guard !questions.isEmpty else { return 0.0 }
        return Double(currentIndex) / Double(questions.count)
    }
    
    init() {
        startGame()
    }
    
    func startGame() {
        let loadedQuestions = QuizDataLoader.loadLocalJSON()
        
        if loadedQuestions.isEmpty {
            self.isLoadingFailed = true
        } else {
            self.isLoadingFailed = false
            self.questions = loadedQuestions.shuffled()
            self.currentIndex = 0
            self.score = 0
            self.isGameOver = false
            self.isScoreSettled = false
            self.resetTurn()
        }
    }
    
    func selectOption(_ index: Int) {
        guard let currentQuestion = currentQuestion, !isAnswerSubmitted else { return }
        selectedOptionIndex = index
        isAnswerSubmitted = true
        
        if index == currentQuestion.correctIndex {
            score += 100
        }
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
    
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            if viewModel.isLoadingFailed {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundColor(.yellow)
                    Text("Failed to load questions.")
                        .font(.headline)
                    Text("Verify QuizData.json path and schema configuration.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else if viewModel.isGameOver {
                GameOverView(score: viewModel.score, totalMax: viewModel.questions.count * 100) {
                    viewModel.startGame()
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
            } else {
                ProgressView("Preparing quiz...")
            }
        }
        .navigationTitle("Culture Challenge")
        .navigationBarTitleDisplayMode(.inline)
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
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(borderColor, lineWidth: 2)
            )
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
            
            Text("Great job discovering Hong Kong's heritage!")
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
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
    NavigationView {
        QuizView(userPoints: .constant(350))
    }
}
