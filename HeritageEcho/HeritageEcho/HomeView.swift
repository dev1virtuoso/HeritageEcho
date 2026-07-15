import SwiftUI
import RealityKit
import ARKit
import CoreLocation
import Combine
import AVFoundation
import MapKit

struct CulturalLocation: Identifiable {
    let id = UUID()
    let name: String
    let hint: String
    let icon: String
    var isUnlocked: Bool
    let unlockRequirement: String
}

struct HeritageEchoHomeView: View {
    @AppStorage("userPoints") private var userPoints: Int = 350
    @AppStorage("userName") private var userName: String = "Carson Wu"
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    @AppStorage("isAudioGuideEnabled") private var isAudioGuideEnabled: Bool = false
    @AppStorage("unlockedLocationsData") private var unlockedLocationsData: String = "Tutorial: The Echo Artifact"
    
    @State private var locations: [CulturalLocation] = [
        CulturalLocation(name: "Tutorial: The Echo Artifact", hint: "Learn how to use your AR scanner.", icon: "sparkles", isUnlocked: true, unlockRequirement: "Available anywhere."),
        CulturalLocation(name: "Tsim Sha Tsui Clock Tower", hint: "Find the red brick tower by the harbor where the old trains used to stop.", icon: "clock.fill", isUnlocked: false, unlockRequirement: "Travel within 50m of the Star Ferry Pier and scan the heritage plaque."),
        CulturalLocation(name: "The Peak Tower", hint: "Look for the unique bowl-shaped building at the highest point of Hong Kong Island.", icon: "mountain.2.fill", isUnlocked: false, unlockRequirement: "Travel to Victoria Peak and scan the entrance archway.")
    ]
    
    @State private var selectedLockedLocation: CulturalLocation?
    private let synthesizer = AVSpeechSynthesizer()
    
    private var stageProgress: (stage: Int, currentTarget: Int) {
        var target: Double = 500.0
        for stage in 1...9 {
            if Double(userPoints) < target {
                return (stage, Int(target))
            }
            target *= 1.3
        }
        return (10, Int(target))
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Welcome back,")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Text(userName)
                                    .font(.title2)
                                    .bold()
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("Welcome back, \(userName)")
                            
                            Spacer()
                            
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
                            .accessibilityLabel("QR Scanner and Rewards, Current Points: \(userPoints)")
                        }
                        .padding(.horizontal)
                        
                        // Dynamic Progress Bar
                        let currentStage = stageProgress
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Stage \(currentStage.stage) Progress")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(userPoints) / \(currentStage.currentTarget)")
                                    .font(.caption)
                                    .bold()
                            }
                            ProgressView(value: Double(userPoints), total: Double(currentStage.currentTarget))
                                .tint(.orange)
                                .accessibilityValue("\(userPoints) out of \(currentStage.currentTarget) points for Stage \(currentStage.stage)")
                        }
                        .padding(.horizontal)

                        if isDevModeActive {
                            HStack {
                                Image(systemName: "hammer.fill")
                                Text("Developer Mode Active: All locations unlocked.")
                                    .font(.caption)
                                    .bold()
                                Spacer()
                            }
                            .padding()
                            .background(Color.red.opacity(0.15))
                            .foregroundColor(.red)
                            .cornerRadius(12)
                            .padding(.horizontal)
                        }
                        
                        NavigationLink(destination: ARCameraView()) {
                            ZStack(alignment: .bottomLeading) {
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(LinearGradient(gradient: Gradient(colors: [Color.brown.opacity(0.8), Color.black.opacity(0.9)]), startPoint: .top, endPoint: .bottom))
                                    .frame(height: 140)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: "arkit")
                                            .font(.title2)
                                        Text("Open AR Scanner")
                                            .font(.title3)
                                            .bold()
                                    }
                                    Text("Point your camera at a historical landmark or scan a QR code to unlock a new mission.")
                                        .font(.subheadline)
                                        .multilineTextAlignment(.leading)
                                        .opacity(0.9)
                                }
                                .foregroundColor(.white)
                                .padding(20)
                            }
                        }
                        .padding(.horizontal)
                        .accessibilityLabel("Open AR Scanner to unlock new missions")
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Mission Board")
                                .font(.title3)
                                .bold()
                                .padding(.horizontal)
                            
                            LazyVStack(spacing: 16) {
                                ForEach(locations) { location in
                                    let isEffectivelyUnlocked = location.isUnlocked || isDevModeActive || unlockedLocationsData.contains(location.name)
                                    
                                    if isEffectivelyUnlocked {
                                        if location.name.contains("Tutorial") {
                                            NavigationLink(destination: TutorialView(userPoints: $userPoints)) {
                                                LocationCard(location: location, isUnlocked: true)
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                        } else {
                                            NavigationLink(destination: LocationDetailView(location: location, userPoints: $userPoints)) {
                                                LocationCard(location: location, isUnlocked: true)
                                            }
                                            .buttonStyle(PlainButtonStyle())
                                        }
                                    } else {
                                        Button(action: {
                                            selectedLockedLocation = location
                                        }) {
                                            LocationCard(location: location, isUnlocked: false)
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }

                        Button(action: speakWelcomeMessage) {
                            HStack {
                                Image(systemName: "waveform.circle.fill")
                                    .font(.title2)
                                Text("Replay Audio Guide")
                                    .bold()
                                Spacer()
                            }
                            .padding()
                            .background(Color(uiColor: .systemBackground))
                            .foregroundColor(.primary)
                            .cornerRadius(12)
                            .shadow(color: Color.black.opacity(0.05), radius: 5, y: 2)
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                        .accessibilityLabel("Replay Audio Guide Overview")
                        
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle("HeritageEcho")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(destination: SettingView()) {
                        Image(systemName: "gearshape.fill")
                            .foregroundColor(.primary)
                            .accessibilityLabel("Settings")
                    }
                }
            }
            .sheet(item: $selectedLockedLocation) { location in
                LockedLocationSheet(location: location)
            }
            .onAppear {
                if isAudioGuideEnabled {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                        speakWelcomeMessage()
                    }
                }
            }
        }
    }
    
    private func speakWelcomeMessage() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Audio Session configuration failed: \(error.localizedDescription)")
        }
        
        let currentStage = stageProgress
        let text = "Welcome to the Heritage Echo Mission Board, \(userName). You currently have \(userPoints) points. Your goal for Stage \(currentStage.stage) is \(currentStage.currentTarget) points. Tap 'Open AR Scanner' to scan landmarks in the real world."
        
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.5
        
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        } else {
            synthesizer.speak(utterance)
        }
    }
}

struct LocationDetailView: View {
    let location: CulturalLocation
    @Binding var userPoints: Int
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image(systemName: location.icon)
                        .font(.system(size: 60))
                        .foregroundColor(.blue)
                        .padding()
                        .background(Color.blue.opacity(0.15))
                        .clipShape(Circle())
                    
                    Text(location.name)
                        .font(.title)
                        .bold()
                        .multilineTextAlignment(.center)
                    
                    Text("All interactive layers successfully unlocked.")
                        .font(.subheadline)
                        .foregroundColor(.green)
                }
                .padding(.vertical)
                
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    
                    NavigationLink(destination: HeritageMapView(geoJSONFileName: "monuments.geojson")) {
                        HomeMenuCard(
                            icon: "map.fill",
                            title: "Historical Maps",
                            description: "View dynamic GeoJSON map overlay.",
                            color: .blue
                        )
                    }

                    NavigationLink(destination: {
                        if location.name.contains("Clock Tower") {
                            TimelineSliderView(
                                targetCoordinate: CLLocationCoordinate2D(latitude: 22.2936, longitude: 114.1693),
                                locationName: "Tsim Sha Tsui Clock Tower"
                            )
                        } else {
                            TimelineSliderView(
                                targetCoordinate: CLLocationCoordinate2D(latitude: 22.2711, longitude: 114.1497),
                                locationName: "The Peak Tower"
                            )
                        }
                    }) {
                        HomeMenuCard(
                            icon: "clock.arrow.circlepath",
                            title: "Time Map",
                            description: "View historical orthophotos of the area within a 5-kilometer radius of this site.",
                            color: .orange
                        )
                    }

                    NavigationLink(destination: ChatView(scannedObject: location.name)) {
                        HomeMenuCard(
                            icon: "brain.head.profile",
                            title: "AI Tutor",
                            description: "Ask questions about this specific landmark.",
                            color: .purple
                        )
                    }
                    
                    NavigationLink(destination: QuizView(userPoints: $userPoints, dynamicTopic: location.name)) {
                        HomeMenuCard(
                            icon: "gamecontroller.fill",
                            title: "Culture Quiz",
                            description: "Test your knowledge and earn points.",
                            color: .green
                        )
                    }
                    
                    NavigationLink(destination: ArchitectureAnalysisView(location: location)) {
                        HomeMenuCard(
                            icon: "house.and.flag.fill",
                            title: "Architecture",
                            description: "Compare structural styles and heritage.",
                            color: .red
                        )
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 30)
        }
        .navigationTitle("Location Hub")
        .navigationBarTitleDisplayMode(.inline)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }
}

struct ArchitectureAnalysisView: View {
    let location: CulturalLocation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZStack {
                    Color(uiColor: .secondarySystemBackground)
                    Image(systemName: "building.columns.fill")
                        .font(.system(size: 80))
                        .foregroundColor(.red)
                        .padding(.vertical, 40)
                }
                .cornerRadius(16)
                .padding(.horizontal)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Structural Style")
                        .font(.title2)
                        .bold()
                    Text("The \(location.name) features distinct historical architectural elements, blending functional utility with enduring aesthetic value indicative of its era.")
                        .font(.body)
                        .foregroundColor(.secondary)

                    Divider().padding(.vertical, 8)

                    Text("Heritage Preservation")
                        .font(.title2)
                        .bold()
                    Text("Maintained under local antiquities ordinances, this structure's key visual characteristics have been preserved using non-invasive reinforcement techniques to retain authenticity.")
                        .font(.body)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
        }
        .navigationTitle("Architecture: \(location.name)")
        .navigationBarTitleDisplayMode(.inline)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }
}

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
        .background(Color(uiColor: .systemBackground))
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 4)
    }
}

struct LocationCard: View {
    let location: CulturalLocation
    let isUnlocked: Bool
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: location.icon)
                .font(.title)
                .foregroundColor(isUnlocked ? .white : .secondary)
                .frame(width: 60, height: 60)
                .background(isUnlocked ? Color.blue : Color(uiColor: .systemGray5))
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 6) {
                Text(location.name)
                    .font(.headline)
                    .foregroundColor(isUnlocked ? .primary : .secondary)
                
                if isUnlocked {
                    Text("Unlocked - Tap to Explore")
                        .font(.caption)
                        .bold()
                        .foregroundColor(.green)
                } else {
                    Text("Locked - Tap for hints")
                        .font(.caption)
                        .bold()
                        .foregroundColor(.orange)
                }
            }
            Spacer()
            
            Image(systemName: isUnlocked ? "chevron.right" : "lock.fill")
                .foregroundColor(isUnlocked ? .blue : .secondary)
        }
        .padding()
        .background(Color(uiColor: .systemBackground))
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.05), radius: 5, y: 2)
        .opacity(isUnlocked ? 1.0 : 0.7)
    }
}

struct LockedLocationSheet: View {
    let location: CulturalLocation
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "lock.circle.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.orange)
                    .padding(.top, 40)
                
                Text("Location Locked")
                    .font(.title)
                    .bold()
                
                Text(location.name)
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("How to unlock:")
                            .font(.headline)
                        Text(location.unlockRequirement)
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Hint:")
                            .font(.headline)
                        Text(location.hint)
                            .font(.body)
                            .foregroundColor(.secondary)
                    }
                }
                .padding()
                .background(Color(uiColor: .secondarySystemBackground))
                .cornerRadius(12)
                .padding(.horizontal)
                
                Spacer()
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
    }
}

#Preview {
    HeritageEchoHomeView()
}
