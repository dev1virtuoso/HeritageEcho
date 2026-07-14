import SwiftUI
import Combine
import MediaPipeTasksGenAI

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
    
    init(scannedObject: String? = nil) {
        if let object = scannedObject {
            messages.append(ChatMessage(role: .system, content: "You are an AI Tutor. The user just scanned a '\(object)' using their AR camera. Base your educational facts, history, or scientific explanations around this object."))
            messages.append(ChatMessage(role: .assistant, content: "I see you scanned a \(object.capitalized)! Ask me anything about its history, how it's made, or fun facts!"))
        } else {
            messages.append(ChatMessage(role: .assistant, content: "Hello! I am your local AI History Tutor running on-device. Ask me anything!"))
        }
        
        Task {
            await loadLocalModel()
        }
    }
    
    private func loadLocalModel() async {
        print("Looking for model: gemma-2b-it-gpu-int4.bin")
        
        guard let modelPath = Bundle.main.path(forResource: "gemma-2b-it-gpu-int4", ofType: "bin") else {
            await MainActor.run {
                self.initializationError = "Model file not found! Please make sure gemma-2b-it-gpu-int4.bin has been added to the app bundle."
            }
            return
        }
        
        print("Model found at: \(modelPath)")
        
        do {
            let options = LlmInference.Options(modelPath: modelPath)
            options.maxTokens = 1024
            
            self.llmInference = try LlmInference(options: options)
            
            await MainActor.run {
                self.isModelLoaded = true
                self.initializationError = nil
                print("MediaPipe LLM loaded successfully!")
            }
        } catch {
            await MainActor.run {
                self.initializationError = "Failed to load model: \(error.localizedDescription)"
                self.isModelLoaded = false
            }
            print("LlmInference init failed: \(error)")
        }
    }
    
    func sendMessage() async {
        let textToSend = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty, !isGenerating else { return }
        
        guard isModelLoaded, let engine = llmInference else {
            handleError("The model is not ready yet")
            return
        }
        
        isGenerating = true
        let userMsg = ChatMessage(role: .user, content: textToSend)
        messages.append(userMsg)
        inputText = ""
        isTyping = true
        
        let recentMessages = Array(messages.suffix(8))
        let conversationHistory = recentMessages
            .map { "\($0.role.rawValue.capitalized): \($0.content)" }
            .joined(separator: "\n")
        
        let formattedPrompt = """
        You are a knowledgeable AI History Tutor helping users learn about cultural heritage.
        Respond in a friendly, informative, and engaging way.
        
        Conversation history:
        \(conversationHistory)
        
        IMPORTANT: Respond ONLY as Assistant. Never generate User messages.
        Keep your response natural and concise (within 150 words if possible).
        
        Assistant:
        """
        
        Task.detached(priority: .userInitiated) {
            do {
                let response = try engine.generateResponse(inputText: formattedPrompt)
                
                await MainActor.run {
                    let cleaned = response.trimmingCharacters(in: .whitespacesAndNewlines)
                    let finalResponse = cleaned.isEmpty ? "That's an interesting question! Can you tell me more about your thoughts?" : cleaned
                    self.messages.append(ChatMessage(role: .assistant, content: finalResponse))
                    self.isTyping = false
                    self.isGenerating = false
                }
            } catch {
                await MainActor.run {
                    self.handleError("Generation failed")
                    self.isGenerating = false
                }
            }
        }
    }
    
    private func handleError(_ errorMessage: String) {
        messages.append(ChatMessage(role: .assistant, content: "\(errorMessage)"))
        isTyping = false
    }
}

struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @FocusState private var isInputFocused: Bool
    
    init(scannedObject: String? = nil) {
        _viewModel = StateObject(wrappedValue: ChatViewModel(scannedObject: scannedObject))
    }
    
    var body: some View {
        VStack(spacing: 0) {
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
                                Text("Thinking...")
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
                TextField("Ask about your scan...", text: $viewModel.inputText)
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
        .navigationTitle("AI History Tutor")
        .navigationBarTitleDisplayMode(.inline)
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

#Preview {
    NavigationView {
        ChatView(scannedObject: "Teapot")
    }
}
