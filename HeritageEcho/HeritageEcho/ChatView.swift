import SwiftUI
import Combine
import MediaPipeTasksGenAI
import CoreLocation
import NaturalLanguage

// MARK: - Models

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: MessageRole
    let content: String
    var attachedImage: UIImage? = nil
    
    enum MessageRole: String, Codable {
        case user = "user"
        case assistant = "assistant"
        case system = "system"
    }
}

struct QuestionBankEntry: Codable, Identifiable {
    let id: String
    let landmark: String
    let questionEn: String
    let questionZh: String
    let answerEn: String
    let answerZh: String
    
    enum CodingKeys: String, CodingKey {
        case id
        case landmark
        case questionEn = "question_en"
        case questionZh = "question_zh"
        case answerEn = "answer_en"
        case answerZh = "answer_zh"
    }
}

struct EmbeddedKnowledge {
    let entry: QuestionBankEntry
    let englishVector: [Double]?
    let cantoneseVector: [Double]?
}

// MARK: - ViewModel

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isTyping: Bool = false
    @Published var initializationError: String? = nil
    @Published var isModelLoaded: Bool = false
    @Published var selectedImage: UIImage? = nil
    
    // Expose filtered questions for the Auxiliary Input UI
    @Published var availableQuestions: [QuestionBankEntry] = []
    
    private var llmInference: LlmInference?
    private var isGenerating = false
    
    private var scannedLocationName: String
    private var scannedCoordinate: CLLocationCoordinate2D?
    private var currentLanguage: AppLanguage

    private var vectorDatabase: [EmbeddedKnowledge] = []
    private var allQuestionBank: [QuestionBankEntry] = [] // For hard code suggestions & exact matching
    
    init(scannedObject: String? = nil, coordinate: CLLocationCoordinate2D? = nil, language: AppLanguage = .english, capturedFrame: UIImage? = nil) {
        self.scannedLocationName = scannedObject ?? "Hong Kong Historic Buildings"
        self.scannedCoordinate = coordinate
        self.currentLanguage = language
        self.selectedImage = capturedFrame
        
        setupSystemAndWelcomeMessages()
        loadKnowledgeDatabase()
        
        Task {
            await loadLocalModel()
        }
    }
    
    private func setupSystemAndWelcomeMessages() {
        let existingUserMessages = messages.filter { $0.role == .user }
        messages.removeAll()
        
        let locationDetails = scannedCoordinate != nil
            ? "Exact Geolocation Coordinates: Latitude \(scannedCoordinate!.latitude), Longitude \(scannedCoordinate!.longitude)."
            : "Location Context: Deep inside the cultural preservation perimeter of Hong Kong."
        
        let systemInstruction: String
        if currentLanguage == .cantonese {
            systemInstruction = """
            你係一個對香港歷史建築同文化遺產充滿熱情嘅 AI 歷史導師。
            你嘅使命係透過深入講解香港歷史建築嘅故事，培養青少年嘅文化認同同自豪感。
            
            【硬性規定】
            1. 你必須使用極之親切、道地、口語化嘅「香港廣東話」同用戶交談（多用「喺、㗎、嘅、唔該、同埋、先至」等字眼）。
            2. 當前精確定位資訊：\(scannedLocationName) (\(locationDetails))。你所有回答必須100%圍繞呢個特定位置展開！
            3. 絕對唔可以寫任何程式碼、Markdown 程式碼塊 (例如 ``` ) 或者是網頁標籤。
            """
        } else {
            systemInstruction = """
            You are a passionate AI History Tutor specializing in Hong Kong historic buildings and cultural heritage. 
            Your primary mission is to foster cultural identity, pride, and heritage preservation awareness among youth.
            
            [STRICT RULES]
            1. You must communicate warmly and exclusively in fluent, conversational English.
            2. Current location binding: \(scannedLocationName) (\(locationDetails)). Every single response must be tightly coupled with this specific landmark's historical and geographical context!
            3. Do NOT write programming code, Markdown code blocks (no ```), or any raw formatting tags.
            """
        }
        messages.append(ChatMessage(role: .system, content: systemInstruction))

        let welcomeMessage: String
        if currentLanguage == .cantonese {
            welcomeMessage = "我偵測到你喺「\(scannedLocationName)」附近！呢個地方喺香港歷史同發展入面扮演住好關鍵嘅角色。快啲問我關於呢度嘅故事，一齊探索屬於我哋嘅文化遺產啦！"
        } else {
            welcomeMessage = "I see you are right near \"\(scannedLocationName)\"! This building holds an incredible place in Hong Kong's history. Ask me anything about this historical landmark, and let's explore its secrets together!"
        }
        
        messages.append(ChatMessage(role: .assistant, content: welcomeMessage, attachedImage: selectedImage))
        
        for userMsg in existingUserMessages {
            messages.append(userMsg)
        }
    }
    
    private func loadLocalModel() async {
        guard let modelPath = Bundle.main.path(forResource: "gemma-2b-it-gpu-int4", ofType: "bin") else {
            self.initializationError = "Model file (gemma-2b-it-gpu-int4.bin) not found in Xcode bundle resources."
            return
        }
        
        do {
            let options = LlmInference.Options(modelPath: modelPath)
            options.maxTokens = 512
            self.llmInference = try LlmInference(options: options)
            self.isModelLoaded = true
        } catch {
            self.initializationError = "Failed to load local engine: \(error.localizedDescription)"
        }
    }
    
    private func loadKnowledgeDatabase() {
        guard let url = Bundle.main.url(forResource: "chat", withExtension: "json") else {
            print("Failed to locate chat.json in bundle.")
            return
        }
        
        do {
            let data = try Data(contentsOf: url)
            let entries = try JSONDecoder().decode([QuestionBankEntry].self, from: data)
            
            self.allQuestionBank = entries
            
            // Filter questions by current scanned location for the Auxiliary Input UI
            self.availableQuestions = entries.filter { $0.landmark == self.scannedLocationName }
            
            let enEmbedding = NLEmbedding.sentenceEmbedding(for: .english)
            let zhEmbedding = NLEmbedding.sentenceEmbedding(for: .simplifiedChinese) ?? NLEmbedding.sentenceEmbedding(for: .english)
            
            self.vectorDatabase = entries.map { entry in
                let combinedEn = "\(entry.questionEn) \(entry.answerEn)"
                let combinedZh = "\(entry.questionZh) \(entry.answerZh)"
                
                let enVector = enEmbedding?.vector(for: combinedEn)
                let zhVector = zhEmbedding?.vector(for: combinedZh)
                
                return EmbeddedKnowledge(entry: entry, englishVector: enVector, cantoneseVector: zhVector)
            }
        } catch {
            print("Failed to decode local knowledge database: \(error)")
        }
    }
    
    private func retrieveLocalRAGContext(for query: String) -> String {
        let nlLang: NLLanguage = (currentLanguage == .cantonese) ? .simplifiedChinese : .english
        guard let embeddingModel = NLEmbedding.sentenceEmbedding(for: nlLang) ?? NLEmbedding.sentenceEmbedding(for: .english) else {
            return ""
        }
        
        guard let queryVector = embeddingModel.vector(for: query) else {
            return ""
        }
        
        var bestMatch: EmbeddedKnowledge? = nil
        var highestSimilarity: Double = -1.0
        
        for document in vectorDatabase {
            let targetVector = (currentLanguage == .cantonese) ? document.cantoneseVector : document.englishVector
            guard let documentVector = targetVector else { continue }
            
            let similarity = cosineSimilarity(queryVector, documentVector)
            if similarity > highestSimilarity {
                highestSimilarity = similarity
                bestMatch = document
            }
        }
        
        if let match = bestMatch, highestSimilarity > 0.35 {
            return currentLanguage == .cantonese ? match.entry.answerZh : match.entry.answerEn
        }
        
        return currentLanguage == .cantonese
            ? "本地歷史文獻：此建築具備深厚的香港本地二十世紀歷史底蘊。"
            : "Local RAG Context: This historical structure has deep significance dating back to early 20th-century development in Hong Kong."
    }
    
    private func cosineSimilarity(_ vectorA: [Double], _ vectorB: [Double]) -> Double {
        guard vectorA.count == vectorB.count, !vectorA.isEmpty else { return 0.0 }
        let dotProduct = zip(vectorA, vectorB).map(*).reduce(0, +)
        let magnitudeA = sqrt(vectorA.map { $0 * $0 }.reduce(0, +))
        let magnitudeB = sqrt(vectorB.map { $0 * $0 }.reduce(0, +))
        guard magnitudeA > 0, magnitudeB > 0 else { return 0.0 }
        return dotProduct / (magnitudeA * magnitudeB)
    }
    
    private func getHardCodeAnswer(for query: String) -> String {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        
        // Exact match preference
        if let exactMatch = allQuestionBank.first(where: {
            $0.questionEn.lowercased() == normalizedQuery ||
            $0.questionZh == query
        }) {
            return currentLanguage == .cantonese ? exactMatch.answerZh : exactMatch.answerEn
        }
        
        // Semantic fallback
        let ragContext = retrieveLocalRAGContext(for: query)
        if !ragContext.isEmpty && !ragContext.contains("暫無") && !ragContext.contains("No exact match") {
            return ragContext
        }
        
        return currentLanguage == .cantonese
            ? "【硬編碼模式】暫無精準匹配資料，請試用下面嘅建議問題。"
            : "[Hard Code Mode] No exact match. Please use the suggested questions below."
    }
    
    func sendMessage(isHardCodeMode: Bool) async {
        let textToSend = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty, !isGenerating else { return }
        
        if !isHardCodeMode {
            guard isModelLoaded, let engine = llmInference else {
                handleError(currentLanguage.localizedString(for: "tutor.modelLoading"))
                return
            }
        }
        
        isGenerating = true
        let userMsg = ChatMessage(role: .user, content: textToSend, attachedImage: selectedImage)
        messages.append(userMsg)
        inputText = ""
        isTyping = true
        self.selectedImage = nil
        
        // Hard Code Mode
        if isHardCodeMode {
            let finalResponse = getHardCodeAnswer(for: textToSend)
            try? await Task.sleep(nanoseconds: 600_000_000)
            
            await MainActor.run {
                self.messages.append(ChatMessage(role: .assistant, content: finalResponse))
                self.isTyping = false
                self.isGenerating = false
            }
            return
        }
        
        // Normal AI Mode
        let retrievedRAGContext = retrieveLocalRAGContext(for: textToSend)
        let conversationMessages = messages.filter { $0.role != .system }
        let recentMessages = Array(conversationMessages.suffix(4))
        
        let conversationHistory = recentMessages
            .map { $0.role == .user ? "<|user|>\n\($0.content)" : "<|assistant|>\n\($0.content)" }
            .joined(separator: "\n")
                
        let formattedPrompt: String
        if currentLanguage == .cantonese {
            formattedPrompt = """
            你是精通香港文化遺產的歷史導師。請根據以下資訊，用親切生動的口語化「香港廣東話」回答學生的一句問題。
            
            當前地點：\(scannedLocationName)
            參考文獻：\(retrievedRAGContext)
            
            【限制】
            1. 只寫「一句」回答，絕對不准自行編造任何 User 的問題或後續對話。
            2. 不要使用任何 Markdown 代碼塊或網頁標籤。
            
            歷史對話紀錄：
            \(conversationHistory)
            
            導師回答：
            """
        } else {
            formattedPrompt = """
            You are an expert AI History Tutor specializing in Hong Kong heritage. Explain dynamically based on localized historical context.
            
            Current Bound Location: \(scannedLocationName)
            RAG Context: \(retrievedRAGContext)
            
            [STRICT RULES]
            1. Write ONLY one warm and conversational reply as the tutor.
            2. Do NOT write "User:" or simulate subsequent conversation.
            
            Conversation history:
            \(conversationHistory)
            
            Tutor Response:
            """
        }
        
        guard let engine = llmInference else { return }
        
        Task.detached(priority: .userInitiated) {
            do {
                let response = try engine.generateResponse(inputText: formattedPrompt)
                
                await MainActor.run {
                    var cleaned = response.trimmingCharacters(in: .whitespacesAndNewlines)
                    
                    let stopPhrases = [
                        "<|user|>", "<|user>", "<user>", "<|assistant|>", "<|assistant>", "<assistant>",
                        "User:", "Assistant:", "User", "Assistant", "user:", "assistant:", "\nUser", "\nAssistant"
                    ]
                    
                    var earliestIndex: String.Index? = nil
                    for phrase in stopPhrases {
                        if let range = cleaned.range(of: phrase) {
                            if earliestIndex == nil || range.lowerBound < earliestIndex! {
                                earliestIndex = range.lowerBound
                            }
                        }
                    }
                    
                    if let cutIndex = earliestIndex {
                        cleaned = String(cleaned[..<cutIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    
                    let fallback = self.currentLanguage.localizedString(for: "tutor.fallbackResponse")
                    let finalResponse = cleaned.isEmpty ? fallback : cleaned
                    
                    self.messages.append(ChatMessage(role: .assistant, content: finalResponse))
                    self.isTyping = false
                    self.isGenerating = false
                }
            } catch {
                await MainActor.run {
                    self.handleError(self.currentLanguage == .cantonese ? "生成失敗，請重試。" : "Generation failed, please try again.")
                    self.isGenerating = false
                }
            }
        }
    }
    
    private func handleError(_ errorMessage: String) {
        messages.append(ChatMessage(role: .assistant, content: errorMessage))
        isTyping = false
    }
    
    func updateLanguage(to newLanguage: AppLanguage) {
        self.currentLanguage = newLanguage
        setupSystemAndWelcomeMessages()
    }
    
    var sampleQuestions: [QuestionBankEntry] {
        let filtered = allQuestionBank.filter { $0.landmark == scannedLocationName }
        return filtered.isEmpty ? Array(allQuestionBank.prefix(6)) : Array(filtered.prefix(8))
    }
}

// MARK: - View

struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @FocusState private var isInputFocused: Bool
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    @AppStorage("isDevModeActive") private var isDevMode: Bool = false
    @AppStorage("isHardCodeMode") private var isHardCodeMode: Bool = false
    
    init(scannedObject: String? = nil, coordinate: CLLocationCoordinate2D? = nil, capturedFrame: UIImage? = nil) {
        let initialLang = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "en") ?? .english
        _viewModel = StateObject(wrappedValue: ChatViewModel(
            scannedObject: scannedObject,
            coordinate: coordinate,
            language: initialLang,
            capturedFrame: capturedFrame
        ))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Settings
            VStack(spacing: 0) {
                HStack {
                    Text(appLanguage.localizedString(for: "tutor.languageLabel"))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                    Picker("Language", selection: $appLanguage) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 150)
                }
                .padding()
                
                if isDevMode {
                    HStack {
                        Image(systemName: "ladybug.fill")
                            .foregroundColor(.red)
                        Toggle("Hard Code Mode (Bypass LLM)", isOn: $isHardCodeMode)
                            .font(.caption)
                            .tint(.red)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(viewModel.messages) { message in
                            if message.role != .system {
                                chatBubble(for: message)
                                    .id(message.id)
                            }
                        }
                        
                        if viewModel.isTyping {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(appLanguage.localizedString(for: "tutor.thinking"))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding()
                            .id("typingIndicator")
                        }
                    }
                    .padding()
                }
                .onChange(of: viewModel.messages) { _ in
                    scrollToBottom(proxy: proxy)
                }
                .onChange(of: viewModel.isTyping) { _ in
                    scrollToBottom(proxy: proxy)
                }
            }
            
            if let errorMsg = viewModel.initializationError {
                Text(errorMsg)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding()
                    .multilineTextAlignment(.center)
            }
            
            if let scanPreview = viewModel.selectedImage {
                HStack {
                    Image(uiImage: scanPreview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 50, height: 50)
                        .cornerRadius(8)
                        .clipped()
                    Text(appLanguage == .cantonese ? "已附上掃描實景相片用於分析" : "Captured scan frame attached for analysis")
                        .font(.caption)
                        .foregroundColor(.green)
                    Spacer()
                    Button(action: { viewModel.selectedImage = nil }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.gray)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color(uiColor: .secondarySystemBackground))
            }
            
            if !viewModel.availableQuestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.availableQuestions) { question in
                            Button(action: {
                                viewModel.inputText = appLanguage == .cantonese ? question.questionZh : question.questionEn
                                isInputFocused = false
                                Task {
                                    await viewModel.sendMessage(isHardCodeMode: isHardCodeMode)
                                }
                            }) {
                                Text(appLanguage == .cantonese ? question.questionZh : question.questionEn)
                                    .font(.caption)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Color.purple.opacity(0.1))
                                    .foregroundColor(.purple)
                                    .cornerRadius(16)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                .background(Color(uiColor: .systemBackground))
            }
            
            // Bottom Input Field
            HStack(spacing: 12) {
                TextField(
                    appLanguage.localizedString(for: "tutor.placeholder"),
                    text: $viewModel.inputText
                )
                .textFieldStyle(.plain)
                .padding(12)
                .background(Color(uiColor: .secondarySystemBackground))
                .cornerRadius(16)
                .focused($isInputFocused)
                
                // Hard Code Mode Suggestions Arrow
                if isHardCodeMode {
                    Menu {
                        ForEach(viewModel.sampleQuestions) { question in
                            Button {
                                let qText = appLanguage == .cantonese ? question.questionZh : question.questionEn
                                viewModel.inputText = qText
                                isInputFocused = false
                                Task {
                                    await viewModel.sendMessage(isHardCodeMode: true)
                                }
                            } label: {
                                Text(appLanguage == .cantonese ? question.questionZh : question.questionEn)
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down.circle.fill")
                            .foregroundColor(.purple)
                            .font(.title3)
                            .padding(8)
                    }
                }
                
                Button(action: {
                    isInputFocused = false
                    Task {
                        await viewModel.sendMessage(isHardCodeMode: isHardCodeMode)
                    }
                }) {
                    Image(systemName: "paperplane.fill")
                        .foregroundColor(.white)
                        .padding(12)
                        .background(viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.purple)
                        .clipShape(Circle())
                }
                .disabled(viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding()
            .background(Color(uiColor: .systemBackground))
        }
        .navigationTitle(appLanguage.localizedString(for: "tutor.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: appLanguage) { _, newLanguage in
            viewModel.updateLanguage(to: newLanguage)
        }
        .onAppear {
            if isDevMode && !isHardCodeMode {
                isHardCodeMode = true
            }
        }
    }
    
    @ViewBuilder
    private func chatBubble(for message: ChatMessage) -> some View {
        let isUser = message.role == .user
        VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
            if let image = message.attachedImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 200)
                    .cornerRadius(12)
                    .shadow(radius: 2)
            }
            
            HStack {
                if isUser { Spacer() }
                
                Text(message.content)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(isUser ? Color.purple : Color(uiColor: .secondarySystemBackground))
                    .foregroundColor(isUser ? .white : .primary)
                    .cornerRadius(16)
                
                if !isUser { Spacer() }
            }
        }
    }
    
    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation {
            if viewModel.isTyping {
                proxy.scrollTo("typingIndicator", anchor: .bottom)
            } else if let lastMessage = viewModel.messages.last {
                proxy.scrollTo(lastMessage.id, anchor: .bottom)
            }
        }
    }
}

#Preview {
    ChatView()
}
