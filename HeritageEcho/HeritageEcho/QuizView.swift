import SwiftUI
import Combine

struct QuizQuestion: Identifiable {
    let id = UUID()
    let question: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
}

struct QuizData {
    static let allQuestions: [QuizQuestion] = [
        QuizQuestion(
            question: "Which of the following is a classic feature of traditional Lingnan architecture?",
            options: ["Gothic arches", "Wok Yee (Wok-ear) roofs", "Glass curtains", "Roman pillars"],
            correctIndex: 1,
            explanation: "Wok Yee roofs are built high to block wind and prevent fires from spreading between tightly packed village houses."
        ),
        QuizQuestion(
            question: "What is the oldest surviving colonial building in Hong Kong?",
            options: ["Flagstaff House", "Blue House", "Tai Kwun", "Lui Seng Chun"],
            correctIndex: 0,
            explanation: "Built in 1846, Flagstaff House was the residence of the Commander of the British Forces. It now houses the Museum of Tea Ware."
        ),
        QuizQuestion(
            question: "Before the MTR, which of these was a primary way to cross Victoria Harbour?",
            options: ["Helicopter", "Star Ferry", "Zip line", "Underwater tunnel walking"],
            correctIndex: 1,
            explanation: "The Star Ferry has been transporting passengers across Victoria Harbour since 1888 and remains a cultural icon today."
        ),
        QuizQuestion(
            question: "What was the original purpose of 'Tai Kwun' in Central?",
            options: ["A royal palace", "A hospital", "Central Police Station compound", "A university"],
            correctIndex: 2,
            explanation: "Tai Kwun served as the Central Police Station, Victoria Prison, and the Central Magistracy before being revitalized into a cultural hub."
        )
    ]
}

@MainActor
class QuizViewModel: ObservableObject {
    @Published var questions: [QuizQuestion] = []
    @Published var currentIndex: Int = 0
    @Published var score: Int = 0
    
    @Published var selectedOptionIndex: Int? = nil
    @Published var isAnswerSubmitted: Bool = false
    @Published var isGameOver: Bool = false
    
    var currentQuestion: QuizQuestion {
        questions[currentIndex]
    }
    
    var progress: Double {
        Double(currentIndex) / Double(questions.count)
    }
    
    init() {
        startGame()
    }
    
    func startGame() {
        questions = QuizData.allQuestions.shuffled()
        currentIndex = 0
        score = 0
        isGameOver = false
        resetTurn()
    }
    
    func selectOption(_ index: Int) {
        guard !isAnswerSubmitted else { return }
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
    
    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
            
            if viewModel.isGameOver {
                GameOverView(score: viewModel.score, totalMax: viewModel.questions.count * 100) {
                    viewModel.startGame()
                }
            } else {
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
                        Text(viewModel.currentQuestion.question)
                            .font(.title2)
                            .bold()
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        
                        // Options
                        VStack(spacing: 12) {
                            ForEach(0..<viewModel.currentQuestion.options.count, id: \.self) { index in
                                OptionButton(
                                    text: viewModel.currentQuestion.options[index],
                                    isSelected: viewModel.selectedOptionIndex == index,
                                    isCorrect: index == viewModel.currentQuestion.correctIndex,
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
                                Image(systemName: viewModel.selectedOptionIndex == viewModel.currentQuestion.correctIndex ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .foregroundColor(viewModel.selectedOptionIndex == viewModel.currentQuestion.correctIndex ? .green : .red)
                                    .font(.title2)
                                
                                Text(viewModel.currentQuestion.explanation)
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
        QuizView()
    }
}
