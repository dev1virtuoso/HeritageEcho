import SwiftUI
import AVFoundation

struct HeritageEchoHomeView: View {
    // Mock Data
    @State private var userPoints: Int = 350
    @State private var nextRewardPoints: Int = 500
    @State private var userName: String = "Carson Wu"
    
    // TTS Speech Synthesizer
    private let synthesizer = AVSpeechSynthesizer()
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    
                    // MARK: - 1. User Profile & Points (Gamification & Identity)
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Welcome back,")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            Text(userName)
                                .font(.title2)
                                .bold()
                        }
                        
                        Spacer()
                        
                        // QR Scan & Points Shortcut
                        NavigationLink(destination: Text("QR Scanner & Rewards")) {
                            HStack(spacing: 6) {
                                Image(systemName: "qrcode.viewfinder")
                                Text("\(userPoints) Pts")
                                    .bold()
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(Color(.systemOrange).opacity(0.15))
                            .foregroundColor(.orange)
                            .cornerRadius(20)
                        }
                    }
                    .padding(.horizontal)
                    
                    // Gamified Progress Bar (Encouraging youth exploration)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Progress to next Cultural Badge")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(userPoints) / \(nextRewardPoints)")
                                .font(.caption)
                                .bold()
                        }
                        ProgressView(value: Double(userPoints), total: Double(nextRewardPoints))
                            .tint(.orange)
                    }
                    .padding(.horizontal)
                    
                    // MARK: - 2. Core Feature: AR History Restoration (RealityKit)
                    NavigationLink(destination: Text("RealityKit AR Camera View")) {
                        ZStack(alignment: .bottomLeading) {
                            // Background gradient placeholder for historical imagery overlay
                            RoundedRectangle(cornerRadius: 20)
                                .fill(LinearGradient(gradient: Gradient(colors: [Color.brown.opacity(0.6), Color.black.opacity(0.8)]), startPoint: .top, endPoint: .bottom))
                                .frame(height: 200)
                            
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: "arkit")
                                        .font(.title)
                                    Text("Launch AR History Echo")
                                        .font(.title3)
                                        .bold()
                                }
                                Text("Point your camera at a street or landmark to step back in time and view Hong Kong as it was 50 years ago.")
                                    .font(.subheadline)
                                    .multilineTextAlignment(.leading)
                                    .opacity(0.9)
                            }
                            .foregroundColor(.white)
                            .padding(20)
                        }
                    }
                    .padding(.horizontal)
                    
                    // MARK: - 3. Secondary Feature Grid (GIS, AI, Mini-Games)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        
                        // Feature A: Open3DHK GIS Map Overlay
                        NavigationLink(destination: Text("GIS Historical Map Layer View")) {
                            HomeMenuCard(
                                icon: "map.fill",
                                title: "Chronological Maps",
                                description: "Overlay 50-year-old maps onto today's grid using data.gov.hk geo-spatial data.",
                                color: .blue
                            )
                        }
                        
                        // Feature B: AI History Tutor (RAG + Ollama/LM Studio)
                        NavigationLink(destination: Text("AI Tutor Chat View")) {
                            HomeMenuCard(
                                icon: "brain.head.profile",
                                title: "AI History Tutor",
                                description: "Interactive Q&A using RAG to deliver accurate, context-aware heritage facts.",
                                color: .purple
                            )
                        }
                        
                        // Feature C: Quiz Mini-Game (Marcus's Component)
                        NavigationLink(destination: Text("History Quiz Game View")) {
                            HomeMenuCard(
                                icon: "gamecontroller.fill",
                                title: "Culture Challenge",
                                description: "Fun, gamified history trivia tailored to engage younger students.",
                                color: .green
                            )
                        }
                        
                        // Feature D: Cross-Border Cultural Understanding
                        NavigationLink(destination: Text("Cross-Border Culture View")) {
                            HomeMenuCard(
                                icon: "house.and.flag.fill",
                                title: "Cross-Border Culture",
                                description: "Compare Lingnan and Western architectural styles to explore cultural identity.",
                                color: .red
                            )
                        }
                    }
                    .padding(.horizontal)
                    
                    // MARK: - 4. Ethics & Accessibility (SwiftUI TTS)
                    Button(action: speakWelcomeMessage) {
                        HStack {
                            Image(systemName: "waveform.circle.fill")
                                .font(.title2)
                            Text("Audio Guide for Home Screen")
                                .bold()
                            Spacer()
                        }
                        .padding()
                        .background(Color(uiColor: .systemGray6)) // Fixed line
                        .foregroundColor(.primary)
                        .cornerRadius(12)
                    }
                    .padding(.horizontal)
                    .accessibilityLabel("Audio Guide Button. Double tap to hear an audio overview of the main features.")
                    
                }
                .padding(.vertical)
            }
            .navigationTitle("HeritageEcho")
            .navigationBarTitleDisplayMode(.large)
        }
    }
    
    // TTS Playback Logic
    private func speakWelcomeMessage() {
        let text = "Welcome to Heritage Echo. This app features AR history restoration, chronological map overlays, an AI history tutor, and cultural quiz mini-games. Tap any section to start exploring Hong Kong's heritage."
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-HK") // Using English with Hong Kong localization
        utterance.rate = 0.5
        
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        } else {
            synthesizer.speak(utterance)
        }
    }
}

// MARK: - Subview: Home Menu Card
struct HomeMenuCard: View {
    var icon: String
    var title: String
    var description: String
    var color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.white)
                .padding(10)
                .background(color)
                .cornerRadius(12)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 165)
        .background(Color(uiColor: .systemBackground)) // Fixed line
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(uiColor: .systemGray5), lineWidth: 1) // Fixed line
        )
    }
}

// MARK: - Preview
#Preview {
    HeritageEchoHomeView()
}
