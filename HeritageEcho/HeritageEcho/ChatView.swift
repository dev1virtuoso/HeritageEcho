import SwiftUI
import Combine
import MediaPipeTasksGenAI
import CoreLocation
import NaturalLanguage

class DevConfig: ObservableObject {
    @AppStorage("showChatDevUI") var showChatDevUI: Bool = false
    @AppStorage("isHardCodeMode") var isGlobalHardCodeMode: Bool = false
    @AppStorage("isChatHardCodeMode") var isChatHardCodeMode: Bool = false
}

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

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isTyping: Bool = false
    @Published var initializationError: String? = nil
    @Published var isModelLoaded: Bool = false
    @Published var selectedImage: UIImage? = nil
    
    @Published var availableQuestions: [QuestionBankEntry] = []
    
    private var llmInference: LlmInference?
    private var isGenerating = false
    
    private var generationTask: Task<Void, Never>?
    
    private var scannedLocationName: String
    private var scannedCoordinate: CLLocationCoordinate2D?
    private var currentLanguage: AppLanguage

    private var vectorDatabase: [EmbeddedKnowledge] = []
    private var allQuestionBank: [QuestionBankEntry] = []
    
    private var normalizedLandmarkKey: String {
        let lower = scannedLocationName.lowercased()
        if lower.contains("鐘樓") || lower.contains("clock") {
            return "Clock Tower"
        } else if lower.contains("凌霄閣") || lower.contains("peak") || lower.contains("山頂") {
            return "The Peak Tower"
        }
        return scannedLocationName
    }
    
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
    
    deinit {
        generationTask?.cancel()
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
            當前精確定位資訊：\(scannedLocationName) (\(locationDetails))。
            """
        } else {
            systemInstruction = """
            You are a passionate AI History Tutor.
            Current location binding: \(scannedLocationName) (\(locationDetails)).
            """
        }
        messages.append(ChatMessage(role: .system, content: systemInstruction))

        let welcomeMessage = currentLanguage == .cantonese
            ? "我偵測到你喺「\(scannedLocationName)」附近！快啲問我關於呢度嘅故事啦！"
            : "I see you are right near \"\(scannedLocationName)\"! Ask me anything about this historical landmark!"
        
        messages.append(ChatMessage(role: .assistant, content: welcomeMessage, attachedImage: selectedImage))
        
        for userMsg in existingUserMessages {
            messages.append(userMsg)
        }
    }
    
    private func loadLocalModel() async {
        guard let modelPath = Bundle.main.path(forResource: "gemma-2b-it-gpu-int4", ofType: "bin") else { return }
        do {
            let options = LlmInference.Options(modelPath: modelPath)
            options.maxTokens = 512
            self.llmInference = try LlmInference(options: options)
            self.isModelLoaded = true
        } catch {
            self.initializationError = error.localizedDescription
        }
    }
    
    private func loadKnowledgeDatabase() {
        guard let url = Bundle.main.url(forResource: "chat", withExtension: "json") else { return }
        
        do {
            let data = try Data(contentsOf: url)
            let entries = try JSONDecoder().decode([QuestionBankEntry].self, from: data)
            
            self.allQuestionBank = entries
            
            let priorityIDs = ["clock_21", "clock_22", "clock_23"]
            let priorityQuestions = priorityIDs.compactMap { id in
                entries.first(where: { $0.id == id })
            }
            let prioritySet = Set(priorityQuestions.map { $0.id })
            
            let remainingQuestions = entries.filter { $0.landmark == self.normalizedLandmarkKey && !prioritySet.contains($0.id) }
            
            self.availableQuestions = priorityQuestions + remainingQuestions
            
            let enEmbedding = NLEmbedding.sentenceEmbedding(for: .english)
            let zhEmbedding = NLEmbedding.sentenceEmbedding(for: .simplifiedChinese) ?? NLEmbedding.sentenceEmbedding(for: .english)
            
            self.vectorDatabase = entries.map { entry in
                EmbeddedKnowledge(
                    entry: entry,
                    englishVector: enEmbedding?.vector(for: "\(entry.questionEn) \(entry.answerEn)"),
                    cantoneseVector: zhEmbedding?.vector(for: "\(entry.questionZh) \(entry.answerZh)")
                )
            }
        } catch {
            print("Database load failed: \(error)")
        }
    }
    
    private func findHardCodeAnswer(for query: String) -> String {
        let normalizedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        
        let currentLandmarkQuestions = allQuestionBank.filter { $0.landmark == self.normalizedLandmarkKey }
        
        if let exactMatch = currentLandmarkQuestions.first(where: {
            $0.questionEn.lowercased() == normalizedQuery || $0.questionZh == query
        }) {
            return currentLanguage == .cantonese ? exactMatch.answerZh : exactMatch.answerEn
        }
        
        var bestMatch: QuestionBankEntry? = nil
        var highestHitRate: Double = 0.0
        
        let queryKeywords = Set(normalizedQuery.components(separatedBy: .whitespacesAndNewlines).filter { $0.count > 1 })
        
        for entry in currentLandmarkQuestions {
            let targetQ = (currentLanguage == .cantonese ? entry.questionZh : entry.questionEn).lowercased()
            var hits = 0
            
            for word in queryKeywords {
                if targetQ.contains(word) { hits += 1 }
            }
            
            let hitRate = Double(hits) / Double(max(1, queryKeywords.count))
            if hitRate > highestHitRate {
                highestHitRate = hitRate
                bestMatch = entry
            }
        }
        
        if let match = bestMatch, highestHitRate >= 0.3 {
            return currentLanguage == .cantonese ? match.answerZh : match.answerEn
        }
        
        return currentLanguage == .cantonese
            ? "【硬編碼模式】暫無精準或模糊匹配資料，請點擊上方建議的問題進行發問。"
            : "[Hard Code Mode] No match found. Please try tapping the suggested questions."
    }
    
    func sendMessage(isHardCodeMode: Bool) async {
        let textToSend = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty, !isGenerating else { return }
        
        isGenerating = true
        let userMsg = ChatMessage(role: .user, content: textToSend, attachedImage: selectedImage)
        messages.append(userMsg)
        inputText = ""
        isTyping = true
        self.selectedImage = nil
        
        if isHardCodeMode {
            let finalResponse = findHardCodeAnswer(for: textToSend)
            
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            
            self.messages.append(ChatMessage(role: .assistant, content: finalResponse))
            self.isTyping = false
            self.isGenerating = false
            return
        }
        
        guard isModelLoaded, let engine = llmInference else {
            messages.append(ChatMessage(role: .assistant, content: "Model loading..."))
            isTyping = false
            isGenerating = false
            return
        }
        
        let prompt = "User: \(textToSend)\nRespond as a tour guide:"
        
        generationTask?.cancel()
        
        generationTask = Task { [weak self] in
            let responseResult = await Task.detached(priority: .userInitiated) { [engine] () -> String? in
                guard !Task.isCancelled else { return nil }
                return try? engine.generateResponse(inputText: prompt)
            }.value
            
            guard let self = self, !Task.isCancelled else { return }
            
            if let response = responseResult, !response.isEmpty {
                self.messages.append(ChatMessage(role: .assistant, content: response))
            } else {
                self.messages.append(ChatMessage(role: .assistant, content: "Error generating response."))
            }
            
            self.isTyping = false
            self.isGenerating = false
        }
    }
    
    func updateLanguage(to newLanguage: AppLanguage) {
        self.currentLanguage = newLanguage
        setupSystemAndWelcomeMessages()
    }
}

struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @FocusState private var isInputFocused: Bool
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    @StateObject private var devConfig = DevConfig()
    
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
                
                if devConfig.showChatDevUI {
                    HStack {
                        Image(systemName: "ladybug.fill")
                            .foregroundColor(.red)
                        Toggle("Hard Code Mode (Bypass LLM)", isOn: $devConfig.isChatHardCodeMode)
                            .font(.caption)
                            .tint(.red)
                            .disabled(devConfig.isGlobalHardCodeMode)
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
                                chatBubble(for: message).id(message.id)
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
                    withAnimation { proxy.scrollTo(viewModel.messages.last?.id, anchor: .bottom) }
                }
            }
            
            if !viewModel.availableQuestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.availableQuestions) { question in
                            Button(action: {
                                viewModel.inputText = appLanguage == .cantonese ? question.questionZh : question.questionEn
                                isInputFocused = false
                                Task {
                                    let effectiveHardCode = devConfig.isGlobalHardCodeMode || devConfig.isChatHardCodeMode
                                    await viewModel.sendMessage(isHardCodeMode: effectiveHardCode)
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
                
                Button(action: {
                    isInputFocused = false
                    Task {
                        let effectiveHardCode = devConfig.isGlobalHardCodeMode || devConfig.isChatHardCodeMode
                        await viewModel.sendMessage(isHardCodeMode: effectiveHardCode)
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
    }
    
    @ViewBuilder
    private func chatBubble(for message: ChatMessage) -> some View {
        let isUser = message.role == .user
        VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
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
}

#Preview {
    ChatView()
}
