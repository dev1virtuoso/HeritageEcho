import SwiftUI
import Combine
import MediaPipeTasksGenAI
import CoreLocation

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: MessageRole
    let content: String
    
    enum MessageRole: String, Codable {
        case user = "user"
        case assistant = "assistant"
        case system = "system"
    }
}

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isTyping: Bool = false
    @Published var initializationError: String? = nil
    @Published var isModelLoaded: Bool = false
    
    private var llmInference: LlmInference?
    private var isGenerating = false
    
    private var scannedLocationName: String
    private var scannedCoordinate: CLLocationCoordinate2D?
    private var currentLanguage: AppLanguage
    
    init(scannedObject: String? = nil, coordinate: CLLocationCoordinate2D? = nil, language: AppLanguage = .english) {
        self.scannedLocationName = scannedObject ?? "Hong Kong Historic Buildings"
        self.scannedCoordinate = coordinate
        self.currentLanguage = language
        
        setupSystemAndWelcomeMessages()
        
        Task {
            await loadLocalModel()
        }
    }
    
    private func setupSystemAndWelcomeMessages() {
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
            2. ⚠️ ⚠️ ⚠️ 當前精確定位資訊：\(scannedLocationName) (\(locationDetails))。你所有回答必須100%圍繞呢個特定位置展開，融入其真實歷史地理脈絡！
            3. 絕對唔可以寫任何程式碼、Markdown 程式碼塊 (例如 ``` ) 或者是網頁標籤。
            """
        } else {
            systemInstruction = """
            You are a passionate AI History Tutor specializing in Hong Kong historic buildings and cultural heritage. 
            Your primary mission is to foster cultural identity, pride, and heritage preservation awareness among youth.
            
            [STRICT RULES]
            1. You must communicate warmly and exclusively in fluent, conversational English.
            2. ⚠️ ⚠️ ⚠️ Current location binding: \(scannedLocationName) (\(locationDetails)). Every single response must be tightly coupled with this specific landmark's historical and geographical context!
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
        messages.append(ChatMessage(role: .assistant, content: welcomeMessage))
    }
    
    private func loadLocalModel() async {
        guard let modelPath = Bundle.main.path(forResource: "gemma-2b-it-gpu-int4", ofType: "bin") else {
            self.initializationError = "Model file not found in bundle."
            return
        }
        
        do {
            let options = LlmInference.Options(modelPath: modelPath)
            options.maxTokens = 1024
            self.llmInference = try LlmInference(options: options)
            self.isModelLoaded = true
        } catch {
            self.initializationError = "Failed to load model: \(error.localizedDescription)"
        }
    }
    
    func sendMessage() async {
        let textToSend = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty, !isGenerating else { return }
        
        guard isModelLoaded, let engine = llmInference else {
            handleError(currentLanguage.localizedString(for: "tutor.modelLoading"))
            return
        }
        
        isGenerating = true
        let userMsg = ChatMessage(role: .user, content: textToSend)
        messages.append(userMsg)
        inputText = ""
        isTyping = true
        
        let conversationMessages = messages.filter { $0.role != .system }
        let recentMessages = Array(conversationMessages.suffix(6))
        
        let conversationHistory = recentMessages
            .map { $0.role == .user ? "User: \($0.content)" : "Assistant: \($0.content)" }
            .joined(separator: "\n")
        
        let formattedPrompt: String
        if currentLanguage == .cantonese {
            formattedPrompt = """
            你係一個精通香港文化遺產嘅專家。必須根據所提供的物理坐標同名稱，用親近、生動的廣東話向學生解答。
            當前精確定位綁定：\(scannedLocationName) (\(scannedCoordinate != nil ? "Lat: \(scannedCoordinate!.latitude), Lon: \(scannedCoordinate!.longitude)" : "HK Zone"))
            
            【限制】
            1. 必須只用口語化香港廣東話作答。
            2. 不要輸出 ``` 等 markdown 格式代碼塊。
            
            對話歷史:
            \(conversationHistory)
            
            Assistant:
            """
        } else {
            formattedPrompt = """
            You are an expert AI History Tutor specializing in Hong Kong heritage. Explain dynamically based on coordinates and site name.
            Current Bound Location: \(scannedLocationName) (\(scannedCoordinate != nil ? "Lat: \(scannedCoordinate!.latitude), Lon: \(scannedCoordinate!.longitude)" : "HK Zone"))
            
            [STRICT RULES]
            1. Write ONLY in conversational, warm English.
            2. Do NOT write markdown code blocks.
            
            Conversation history:
            \(conversationHistory)
            
            Assistant:
            """
        }
        
        Task.detached(priority: .userInitiated) {
            do {
                let response = try engine.generateResponse(inputText: formattedPrompt)
                
                await MainActor.run {
                    let cleaned = response.trimmingCharacters(in: .whitespacesAndNewlines)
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
        messages.append(ChatMessage(role: .assistant, content: "\(errorMessage)"))
        isTyping = false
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
    
    init(scannedObject: String? = nil, coordinate: CLLocationCoordinate2D? = nil) {
        let initialLang = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "en") ?? .english
        _viewModel = StateObject(wrappedValue: ChatViewModel(scannedObject: scannedObject, coordinate: coordinate, language: initialLang))
    }
    
    var body: some View {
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
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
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
                        await viewModel.sendMessage()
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
