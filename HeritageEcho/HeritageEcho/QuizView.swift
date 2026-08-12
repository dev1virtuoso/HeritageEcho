import SwiftUI
import Combine
import MediaPipeTasksGenAI
import CoreLocation
import Foundation

struct QuizQuestion: Identifiable, Decodable {
    let id: Int
    let landmark: String
    
    let category_zh: String
    let category_en: String
    let question_zh: String
    let question_en: String
    let explanation_zh: String
    let explanation_en: String
    
    let originalCorrectIndex: Int
    
    private let options_zh: [String]
    private let options_en: [String]
    
    private var shuffledIndices: [Int] = [0, 1, 2, 3]

    enum CodingKeys: String, CodingKey {
        case id
        case landmark
        case category_zh = "category_zh"
        case category_en = "category_en"
        case question_zh = "question_zh"
        case question_en = "question_en"
        case options_zh = "options_zh"
        case options_en = "options_en"
        case originalCorrectIndex = "correctIndex"
        case explanation_zh = "explanation_zh"
        case explanation_en = "explanation_en"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(Int.self, forKey: .id)
        self.landmark = try container.decodeIfPresent(String.self, forKey: .landmark) ?? "Unknown"
        self.category_zh = try container.decode(String.self, forKey: .category_zh)
        self.category_en = try container.decode(String.self, forKey: .category_en)
        self.question_zh = try container.decode(String.self, forKey: .question_zh)
        self.question_en = try container.decode(String.self, forKey: .question_en)
        self.options_zh = try container.decode([String].self, forKey: .options_zh)
        self.options_en = try container.decode([String].self, forKey: .options_en)
        self.originalCorrectIndex = try container.decode(Int.self, forKey: .originalCorrectIndex)
        self.explanation_zh = try container.decode(String.self, forKey: .explanation_zh)
        self.explanation_en = try container.decode(String.self, forKey: .explanation_en)
        
        self.shuffledIndices = Array(0..<options_zh.count)
    }
    
    func getQuestion(for language: AppLanguage) -> String {
        return language == .cantonese ? question_zh : question_en
    }
    
    func getExplanation(for language: AppLanguage) -> String {
        return language == .cantonese ? explanation_zh : explanation_en
    }
    
    func getCategory(for language: AppLanguage) -> String {
        return language == .cantonese ? category_zh : category_en
    }
    
    func getOptions(for language: AppLanguage) -> [String] {
        let baseOptions = language == .cantonese ? options_zh : options_en
        return shuffledIndices.map { baseOptions[$0] }
    }
    
    var correctIndex: Int {
        return shuffledIndices.firstIndex(of: originalCorrectIndex) ?? originalCorrectIndex
    }
    
    mutating func shuffleOptions() {
        shuffledIndices.shuffle()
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
    
    private var targetLocationName: String = "Hong Kong History"
    private var targetCoordinate: CLLocationCoordinate2D?
    private var gameLanguage: AppLanguage = .english
    
    private var normalizedLandmarkKey: String {
        let name = targetLocationName.lowercased()
        if name.contains("鐘樓") || name.contains("clock") {
            return "Clock Tower"
        } else if name.contains("凌霄閣") || name.contains("peak") || name.contains("山頂") {
            return "The Peak Tower"
        }
        return targetLocationName
    }
    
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
            self.llmInference = try LlmInference(options: options)
            self.isModelLoaded = true
        } catch {
            self.errorMessage = "Failed to initialize MediaPipe LlmInference: \(error.localizedDescription)"
            self.isLoading = false
            self.isLoadingFailed = true
        }
    }
    
    func configureLocationAndLanguage(topic: String, coordinate: CLLocationCoordinate2D?, language: AppLanguage) {
        self.targetLocationName = topic
        self.targetCoordinate = coordinate
        self.gameLanguage = language
    }
    
    func startDynamicGame(isHardCodeMode: Bool) async {
        if isHardCodeMode {
            loadHardCodedQuestions()
            return
        }
        
        guard isModelLoaded, let inferenceTask = llmInference else {
            self.isLoadingFailed = true
            self.isLoading = false
            self.rawAIResponse = "Load Failed - Gemma model is not loaded."
            return
        }
        
        self.isLoading = true
        self.isLoadingFailed = false
        self.rawAIResponse = "Generating custom questions for \(targetLocationName)..."
        
        let locationDetails = targetCoordinate != nil
            ? "Located near GPS Coordinates Latitude: \(targetCoordinate!.latitude), Longitude: \(targetCoordinate!.longitude)."
            : "Located in Hong Kong."
            
        let languageInstruction = gameLanguage == .cantonese
            ? """
            All quiz questions, options, and explanations must be generated in standard, natural Traditional Chinese (繁體中文/廣東話) matching Hong Kong cultural standards.
            - Do NOT translate terms literally from English into bizarre phrases (e.g. do NOT write '升級條板' or '通口半月形').
            - Do NOT output any Vietnamese words, French characters, or broken codes (e.g. do NOT use 'kiến').
            - Use common historical terms like '紅磚' (Red brick), '花崗岩' (Granite), '九廣鐵路' (Kowloon-Canton Railway).
            - Every single option in the "options" array must be a DISTINCT, realistic historical detail.
            """
            : """
            All quiz questions, options, and explanations must be generated in warm, accessible, educational English.
            - Every option in the "options" array must be a distinct historical answer. Do not use generic words like "Other".
            """
        
        let prompt = """
                You are a strict, historically accurate local trivia generator. You must output ONLY a valid, parseable raw JSON array. Do not write markdown, code blocks (do not use ```json), or any conversational text. Do not output "..." or unfinished brackets.
                
                [CRITICAL TARGET TOPIC]
                You MUST generate questions specifically about: "\(targetLocationName)"
                Context: \(locationDetails)
                Do NOT write about any other landmark. Your entire focus is on "\(targetLocationName)".
                
                [Language Requirement]
                \(languageInstruction)

                [CRITICAL MODEL INSTRUCTIONS - NO LOOPS OR REPETITIONS]
                1. Generate exactly 5 unique, diverse questions about "\(targetLocationName)". Each question must target a different real-world fact (architecture, building materials, construction year, or historical role).
                2. Keep all "explanation" fields extremely short—under 25 words (or 40 Chinese characters). This prevents the engine from running out of tokens and outputting broken JSON.
                3. Do NOT use dummy names or placeholders. Do not copy the words "Insert real" or "Dummy" into the JSON. All keys must be exact, but values must be real history questions.
                
                [CRITICAL CORRECT INDEX RULES]
                1. Each question has exactly 4 options. "correctIndex" must only be 0, 1, 2, or 3.
                2. Shuffle the correct index across all 5 questions so they are randomized.

                [JSON structure rules]
                Generate an array of exactly 5 JSON objects.
                Each object must contain these exactly 4 keys:
                - "question": (String) A history question.
                - "options": (Array of 4 Strings) Options for the question.
                - "correctIndex": (Integer, 0 to 3) The index of correct option.
                - "explanation": (String) A very brief explanation.

                Generate exactly 5 multiple-choice questions about the actual historical and regional significance of "\(targetLocationName)" in the exact JSON format shown above.
                
                JSON Output:
                [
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
                    self.isLoadingFailed = true
                    self.isLoading = false
                }
            }
        }
    }
    
    private func loadHardCodedQuestions() {
        self.isLoading = true
        self.isLoadingFailed = false
        
        guard let url = Bundle.main.url(forResource: "quiz", withExtension: "json") else {
            self.errorMessage = "Missing quiz.json in bundle. Please ensure it is added to the project."
            self.isLoadingFailed = true
            self.isLoading = false
            return
        }
        
        do {
            let data = try Data(contentsOf: url)
            let allQuestions = try JSONDecoder().decode([QuizQuestion].self, from: data)
            
            let searchLocation = normalizedLandmarkKey
            
            var filtered: [QuizQuestion]
            
            // 當目標景點為 Clock Tower 時，僅讀取 ID 41 至 45 的問題
            if searchLocation == "Clock Tower" {
                filtered = allQuestions.filter { $0.id >= 41 && $0.id <= 45 }
            } else {
                filtered = allQuestions.filter { $0.landmark == searchLocation }
                if filtered.isEmpty {
                    filtered = allQuestions
                }
                filtered.shuffle()
                filtered = Array(filtered.prefix(5))
            }
            
            for i in 0..<filtered.count {
                filtered[i].shuffleOptions()
            }
            
            self.questions = filtered
            self.currentIndex = 0
            self.score = 0
            self.isGameOver = false
            self.isScoreSettled = false
            self.isLoading = false
            self.resetTurn()
        } catch {
            self.errorMessage = "Failed to load quiz.json: \(error.localizedDescription)"
            self.isLoadingFailed = true
            self.isLoading = false
        }
    }
    
    private func parseAndLoadQuestions(from responseText: String) {
        var cleanJSON = responseText
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        if !cleanJSON.hasPrefix("[") {
            cleanJSON = "[" + cleanJSON
        }
        
        if let lastBracket = cleanJSON.lastIndex(of: "}") {
            cleanJSON = String(cleanJSON[...lastBracket]) + "]"
        }
        
        if let start = cleanJSON.firstIndex(of: "["),
           let end = cleanJSON.lastIndex(of: "]") {
            cleanJSON = String(cleanJSON[start...end])
        } else {
            self.errorMessage = "Response was not a valid JSON array."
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
            
            var filteredQuestions = generatedQuestions.filter { q in
                let isDummy = q.question_en.localizedCaseInsensitiveContains("Dummy") ||
                              q.question_en.localizedCaseInsensitiveContains("placeholder") ||
                              q.question_en.localizedCaseInsensitiveContains("Insert real")
                if isDummy { return false }
                
                let optionsToCheck = q.getOptions(for: .english)
                if optionsToCheck.count != 4 { return false }
                
                let hasLazyOptions = optionsToCheck.contains { opt in
                    let trimmed = opt.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed == "其他" || trimmed == "其他選項" || trimmed.lowercased() == "other" || trimmed.isEmpty
                }
                if hasLazyOptions { return false }
                
                let hasGibberish = q.question_en.contains("kiến") ||
                                   q.explanation_en.contains("kiến") ||
                                   optionsToCheck.contains { $0.contains("kiến") }
                if hasGibberish { return false }
                
                if q.correctIndex < 0 || q.correctIndex > 3 { return false }
                
                return true
            }
            
            if filteredQuestions.count < 3 {
                throw NSError(
                    domain: "QuizError",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Generated questions failed quality or format validation."]
                )
            }
            
            for i in 0..<filteredQuestions.count {
                filteredQuestions[i].shuffleOptions()
            }
            
            self.questions = Array(filteredQuestions.prefix(5))
            self.currentIndex = 0
            self.score = 0
            self.isGameOver = false
            self.isScoreSettled = false
            self.isLoading = false
            self.resetTurn()
        } catch {
            print("[Parser] JSON parsing or validation error: \(error)")
            self.errorMessage = "Quality Check Failed: Please try again.\n(Error: \(error.localizedDescription))"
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
    var coordinate: CLLocationCoordinate2D?
    
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    @AppStorage("showQuizDevUI") private var showQuizDevUI: Bool = false
    @AppStorage("isHardCodeMode") private var isGlobalHardCodeMode: Bool = false
    @AppStorage("isQuizHardCodeMode") private var isQuizHardCodeMode: Bool = true
    
    @State private var hasCopied: Bool = false
    
    private var effectiveHardCode: Bool {
        isGlobalHardCodeMode || isQuizHardCodeMode
    }
    
    init(userPoints: Binding<Int>, dynamicTopic: String? = nil, coordinate: CLLocationCoordinate2D? = nil) {
        self._userPoints = userPoints
        self.dynamicTopic = dynamicTopic
        self.coordinate = coordinate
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
                            Text(!viewModel.isModelLoaded && !effectiveHardCode ? appLanguage.localizedString(for: "quiz.engineLoading") : appLanguage.localizedString(for: "quiz.loading"))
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
                            Text(appLanguage.localizedString(for: "quiz.failed"))
                                .font(.headline)
                            if let errorMsg = viewModel.errorMessage {
                                Text(errorMsg)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 24)
                            }
                            Button(appLanguage.localizedString(for: "quiz.tryAgain")) {
                                triggerGameGeneration()
                            }
                            .foregroundColor(.green)
                            .padding()
                        }
                        .frame(minHeight: 300)
                    } else if viewModel.isGameOver {
                        GameOverView(score: viewModel.score, totalMax: viewModel.questions.count * 100, appLanguage: appLanguage) {
                            triggerGameGeneration()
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
                                Text(String(format: appLanguage.localizedString(for: "quiz.questionProgress"), viewModel.currentIndex + 1, viewModel.questions.count))
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(appLanguage.localizedString(for: "quiz.score")): \(viewModel.score)")
                                    .font(.headline)
                                    .bold()
                                    .foregroundColor(.green)
                            }
                            .padding(.horizontal)
                            
                            ProgressView(value: viewModel.progress)
                                .tint(.green)
                                .padding(.horizontal)
                            
                            VStack(alignment: .leading, spacing: 20) {
                                Text(currentQuestion.getQuestion(for: appLanguage))
                                    .font(.title2)
                                    .bold()
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                
                                VStack(spacing: 12) {
                                    let options = currentQuestion.getOptions(for: appLanguage)
                                    ForEach(0..<options.count, id: \.self) { index in
                                        OptionButton(
                                            text: options[index],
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
                                        
                                        Text(currentQuestion.getExplanation(for: appLanguage))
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
                                        Text(viewModel.currentIndex == viewModel.questions.count - 1 ? appLanguage.localizedString(for: "quiz.finish") : appLanguage.localizedString(for: "quiz.next"))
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
                    
                    if showQuizDevUI && !effectiveHardCode, let rawJSON = viewModel.rawAIResponse {
                        developerJSONConsole(rawJSON: rawJSON)
                            .padding(.horizontal)
                            .padding(.bottom, 24)
                    }
                }
            }
        }
        .navigationTitle(appLanguage.localizedString(for: "quiz.title"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showQuizDevUI {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Toggle(appLanguage.localizedString(for: "quiz.hardCode"), isOn: $isQuizHardCodeMode)
                        .toggleStyle(SwitchToggleStyle(tint: .orange))
                        .disabled(isGlobalHardCodeMode)
                        .onChange(of: isQuizHardCodeMode) { _, _ in
                            triggerGameGeneration()
                        }
                }
            }
        }
        .onChange(of: appLanguage) { _, _ in
            triggerGameGeneration()
        }
        .onChange(of: viewModel.isModelLoaded) { _, loaded in
            if loaded { triggerGameGeneration() }
        }
        .onAppear {
            triggerGameGeneration()
        }
    }
    
    private func triggerGameGeneration() {
        viewModel.configureLocationAndLanguage(
            topic: dynamicTopic ?? "Hong Kong Historic Structures",
            coordinate: coordinate,
            language: appLanguage
        )
        Task {
            await viewModel.startDynamicGame(isHardCodeMode: effectiveHardCode)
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
                    UIPasteboard.general.string = rawJSON
                    hasCopied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { hasCopied = false }
                }) {
                    Text(hasCopied ? "Copied!" : "Copy")
                        .font(.caption2)
                        .padding(6)
                        .background(Color.orange)
                        .cornerRadius(6)
                }
            }
            .padding([.horizontal, .top], 10)
            
            ScrollView(.horizontal) {
                Text(rawJSON)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundColor(.orange)
                    .padding(12)
            }
            .background(Color.black)
            .cornerRadius(10)
        }
        .background(Color.black.opacity(0.05))
        .cornerRadius(12)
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
                        .multilineTextAlignment(.leading)
                    Spacer()
                    if isSubmitted {
                        Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(isCorrect ? .green : .red)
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
        let appLanguage: AppLanguage
        let playAgainAction: () -> Void
        
        var body: some View {
            VStack(spacing: 24) {
                Image(systemName: "star.circle.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.yellow)
                Text(appLanguage.localizedString(for: "quiz.completed"))
                    .font(.largeTitle)
                    .bold()
                Text(appLanguage.localizedString(for: "quiz.youScored"))
                    .font(.title3)
                    .foregroundColor(.secondary)
                Text("\(score) / \(totalMax)")
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .foregroundColor(.green)
                
                Button(action: playAgainAction) {
                    Text(appLanguage.localizedString(for: "quiz.playAgain"))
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
}

#Preview {
    QuizView(
        userPoints: .constant(0),
        dynamicTopic: "Clock Tower",
        coordinate: nil
    )
}
