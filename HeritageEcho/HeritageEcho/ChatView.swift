import SwiftUI
import Combine

struct OllamaMessage: Codable {
    let role: String
    let content: String
}

struct OllamaChatRequest: Codable {
    let model: String
    let messages: [OllamaMessage]
    let stream: Bool
}

struct OllamaChatResponse: Codable {
    let model: String
    let message: OllamaMessage
    let done: Bool
}

struct ChatMessage: Identifiable {
    let id = UUID()
    let role: MessageRole
    let content: String
    
    enum MessageRole {
        case user, assistant, system
    }
}

@MainActor
class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isTyping: Bool = false
    
    private let ollamaHostIP = ProcessInfo.processInfo.environment["OLLAMA_HOST_IP"] ?? "127.0.0.1"
    private let ollamaModel = ProcessInfo.processInfo.environment["OLLAMA_MODEL_TAG"] ?? "gemma4:e4b-mlx"
    
    init(scannedObject: String? = nil) {
        if let object = scannedObject {
            messages.append(ChatMessage(role: .system, content: "You are an AI Tutor. The user just scanned a '\(object)' using their AR camera. Base your educational facts, history, or scientific explanations around this object."))
            
            messages.append(ChatMessage(role: .assistant, content: "I see you scanned a \(object.capitalized)! Ask me anything about its history, how it's made, or fun facts!"))
        } else {
            messages.append(ChatMessage(role: .assistant, content: "Hello! I am your AI History Tutor. Ask me anything!"))
        }
    }
    
    func sendMessage() async {
        let textToSend = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty else { return }
        
        let userMsg = ChatMessage(role: .user, content: textToSend)
        messages.append(userMsg)
        inputText = ""
        isTyping = true
        
        let history = messages.map { OllamaMessage(role: "\($0.role)", content: $0.content) }
        let requestBody = OllamaChatRequest(model: ollamaModel, messages: history, stream: false)
        
        guard let url = URL(string: "http://\(ollamaHostIP):11434/api/chat") else {
            print("[Ollama Chat] Configuration URL failed for target host: \(ollamaHostIP)")
            handleError("Invalid URL configuration.")
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30.0
        
        do {
            request.httpBody = try JSONEncoder().encode(requestBody)
            print("[Ollama Chat] Stream Session sending payload to model '\(ollamaModel)'")
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                handleError("Network response interface compromised.")
                return
            }
            
            guard httpResponse.statusCode == 200 else {
                print("[Ollama Chat] Target host rejected tokens with status code: \(httpResponse.statusCode)")
                handleError("Server error. Make sure Ollama is running.")
                return
            }
            
            let decodedResponse = try JSONDecoder().decode(OllamaChatResponse.self, from: data)
            let botMsg = ChatMessage(role: .assistant, content: decodedResponse.message.content)
            
            self.messages.append(botMsg)
            self.isTyping = false
            print("[Ollama Chat] Generation successfully captured from \(ollamaModel)")
            
        } catch {
            print("[Ollama Chat] Critical session pipeline error: \(error.localizedDescription)")
            handleError("Failed to connect: \(error.localizedDescription)")
        }
    }
    
    private func handleError(_ errorMessage: String) {
        messages.append(ChatMessage(role: .assistant, content: "⚠️ \(errorMessage)"))
        isTyping = false
    }
}

struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    @FocusState private var isFocused: Bool
    
    init(scannedObject: String? = nil) {
        _viewModel = StateObject(wrappedValue: ChatViewModel(scannedObject: scannedObject))
    }
    
    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.messages.filter { $0.role != .system }) { message in
                            MessageBubble(message: message)
                                .id(message.id)
                        }
                        
                        if viewModel.isTyping {
                            HStack {
                                ProgressView()
                                    .padding()
                                    .background(Color(uiColor: .systemGray6))
                                    .cornerRadius(16)
                                Spacer()
                            }
                            .padding(.horizontal)
                            .id("TypingIndicator")
                        }
                    }
                    .padding(.vertical)
                }
                .onChange(of: viewModel.messages.count) { _ in
                    scrollToBottom(proxy: proxy)
                }
                .onChange(of: viewModel.isTyping) { _ in
                    scrollToBottom(proxy: proxy)
                }
                .onTapGesture {
                    isFocused = false
                }
            }
            
            Divider()
            
            HStack(spacing: 12) {
                TextField("Ask about history...", text: $viewModel.inputText)
                    .focused($isFocused)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .systemGray6))
                    .cornerRadius(20)
                    .submitLabel(.send)
                    .onSubmit {
                        Task { await viewModel.sendMessage() }
                    }
                
                Button(action: {
                    Task { await viewModel.sendMessage() }
                }) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 20))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.purple)
                        .clipShape(Circle())
                }
                .disabled(viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isTyping)
            }
            .padding()
            .background(Color(uiColor: .systemBackground))
        }
        .navigationTitle("AI History Tutor")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation {
            if viewModel.isTyping {
                proxy.scrollTo("TypingIndicator", anchor: .bottom)
            } else if let last = viewModel.messages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    
    var body: some View {
        HStack {
            if message.role == .user {
                Spacer()
                Text(message.content)
                    .padding()
                    .background(Color.purple)
                    .foregroundColor(.white)
                    .cornerRadius(16)
                    .cornerRadius(4, corners: [.bottomRight])
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "brain.head.profile")
                            .font(.caption)
                            .foregroundColor(.purple)
                        Text("Tutor")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Text(message.content)
                        .padding()
                        .background(Color(uiColor: .systemGray6))
                        .foregroundColor(.primary)
                        .cornerRadius(16)
                        .cornerRadius(4, corners: [.bottomLeft])
                }
                Spacer()
            }
        }
        .padding(.horizontal)
    }
}

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        return Path(path.cgPath)
    }
}

#Preview {
    ChatView()
}
