import SwiftUI
import RealityKit
import ARKit
import CoreLocation
import Combine
import AVFoundation
import MapKit

struct HeritageEchoHomeView: View {
    @AppStorage("userPoints") private var userPoints: Int = 350
    @AppStorage("userName") private var userName: String = "Carson Wu"
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    @AppStorage("isAudioGuideEnabled") private var isAudioGuideEnabled: Bool = false
    @AppStorage("unlockedLocationsData") private var unlockedLocationsData: String = "Tutorial: The Echo Artifact"
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    @AppStorage("hideDevBannerInHome") private var hideDevBannerInHome: Bool = false
    
    @StateObject private var locationUnlockManager = LocationUnlockManager(locations: [HeritageConstants.clockTower, HeritageConstants.peakTower])
    
    @State private var selectedLockedLocation: HeritageLocation?
    private let synthesizer = AVSpeechSynthesizer()
    
    private let coreLocations = [HeritageConstants.clockTower, HeritageConstants.peakTower]
    
    private var stageProgress: (stage: Int, currentTarget: Int) {
        var target: Double = 500.0
        for stage in 1...9 {
            if Double(userPoints) < target { return (stage, Int(target)) }
            target *= 1.3
        }
        return (10, Int(target))
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 24) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(appLanguage.localizedString(for: "home.welcome"))
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Text(userName)
                                    .font(.title2)
                                    .bold()
                            }
                            
                            Spacer()

                            NavigationLink(destination: HeritageMapView(geoJSONFileName: "monuments.geojson")) {
                                Image(systemName: "map.circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundColor(.orange)
                                    .shadow(color: .orange.opacity(0.3), radius: 4, x: 0, y: 2)
                            }
                        }
                        .padding(.horizontal)
                        
                        let currentStage = stageProgress
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(String(format: appLanguage.localizedString(for: "home.stageProgress"), currentStage.stage))
                                    .font(.caption).foregroundColor(.secondary)
                                Spacer()
                                Text("\(userPoints) / \(currentStage.currentTarget)")
                                    .font(.caption).bold()
                            }
                            ProgressView(value: Double(userPoints), total: Double(currentStage.currentTarget))
                                .tint(.orange)
                        }
                        .padding(.horizontal)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text(appLanguage.localizedString(for: "home.intro"))
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .lineSpacing(4)
                                .multilineTextAlignment(.leading)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .cornerRadius(16)
                        .padding(.horizontal)

                        if isDevModeActive && !hideDevBannerInHome {
                            HStack {
                                Image(systemName: "hammer.fill")
                                Text(appLanguage.localizedString(for: "home.devModeActive"))
                                    .font(.caption).bold()
                                Spacer()
                            }
                            .padding().background(Color.red.opacity(0.15))
                            .foregroundColor(.red).cornerRadius(12).padding(.horizontal)
                        }
                        
                        NavigationLink(destination: ARCameraView()) {
                            ZStack(alignment: .bottomLeading) {
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(LinearGradient(gradient: Gradient(colors: [Color.brown.opacity(0.8), Color.black.opacity(0.9)]), startPoint: .top, endPoint: .bottom))
                                    .frame(height: 140)
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Image(systemName: "arkit").font(.title2)
                                        Text(appLanguage.localizedString(for: "home.arTitle")).font(.title3).bold()
                                    }
                                    Text(appLanguage.localizedString(for: "home.arDesc"))
                                        .font(.subheadline).multilineTextAlignment(.leading).opacity(0.9)
                                }
                                .foregroundColor(.white).padding(20)
                            }
                        }
                        .padding(.horizontal)
                        
                        VStack(alignment: .leading, spacing: 16) {
                            Text(appLanguage.localizedString(for: "home.missionBoard"))
                                .font(.title3).bold().padding(.horizontal)
                            
                            LazyVStack(spacing: 16) {
                                let tutUnlocked = unlockedLocationsData.contains("Tutorial: The Echo Artifact") || isDevModeActive
                                NavigationLink(destination: TutorialView(userPoints: $userPoints)) {
                                    LocalizedLocationCard(name: appLanguage == .cantonese ? "教學任務：尋找迴響文物" : "Tutorial: The Echo Artifact", icon: "sparkles", isUnlocked: tutUnlocked)
                                }
                                .buttonStyle(PlainButtonStyle())
                                
                                ForEach(coreLocations, id: \.nameEN) { location in
                                    let isUnlocked = isDevModeActive || unlockedLocationsData.contains(location.nameEN)
                                    if isUnlocked {
                                        NavigationLink(destination: LocationDetailView(location: location, userPoints: $userPoints)) {
                                            LocalizedLocationCard(name: location.name(for: appLanguage), icon: location.icon, isUnlocked: true)
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    } else {
                                        Button(action: { selectedLockedLocation = location }) {
                                            LocalizedLocationCard(name: location.name(for: appLanguage), icon: location.icon, isUnlocked: false)
                                        }
                                        .buttonStyle(PlainButtonStyle())
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }

                        Button(action: speakWelcomeMessage) {
                            HStack {
                                Image(systemName: "waveform.circle.fill").font(.title2)
                                Text(appLanguage.localizedString(for: "home.replayAudio")).bold()
                                Spacer()
                            }
                            .padding().background(Color(uiColor: .systemBackground))
                            .foregroundColor(.primary).cornerRadius(12)
                        }
                        .padding(.horizontal).padding(.top, 8)
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle(appLanguage.localizedString(for: "home.title"))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(destination: SettingView()) {
                        Image(systemName: "gearshape.fill").foregroundColor(.primary)
                    }
                }
            }
            .sheet(item: $selectedLockedLocation) { location in
                LockedLocationSheet(location: location)
            }
            .onAppear {
                if isAudioGuideEnabled {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { speakWelcomeMessage() }
                }
            }
        }
    }
    
    private func speakWelcomeMessage() {
        let currentStage = stageProgress
        let localizedTemplate = appLanguage.localizedString(for: "home.audioSpeech")
        let text = String(format: localizedTemplate, userName, userPoints, currentStage.stage, currentStage.currentTarget)
        
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: appLanguage == .cantonese ? "zh-HK" : "en-US")
        utterance.rate = 0.5
        
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        else { synthesizer.speak(utterance) }
    }
}

struct LocalizedLocationCard: View {
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    let name: String
    let icon: String
    let isUnlocked: Bool
    
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title).foregroundColor(isUnlocked ? .white : .secondary)
                .frame(width: 60, height: 60)
                .background(isUnlocked ? Color.blue : Color(uiColor: .systemGray5)).clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 6) {
                Text(name).font(.headline).foregroundColor(isUnlocked ? .primary : .secondary)
                Text(appLanguage.localizedString(for: isUnlocked ? "home.unlockedCard" : "home.lockedCard"))
                    .font(.caption).bold().foregroundColor(isUnlocked ? .green : .orange)
            }
            Spacer()
            Image(systemName: isUnlocked ? "chevron.right" : "lock.fill")
                .foregroundColor(isUnlocked ? .blue : .secondary)
        }
        .padding().background(Color(uiColor: .systemBackground)).cornerRadius(16)
    }
}

struct LockedLocationSheet: View {
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    let location: HeritageLocation
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "lock.circle.fill").font(.system(size: 80)).foregroundColor(.orange).padding(.top, 40)
                Text(appLanguage.localizedString(for: "locked.title")).font(.title).bold()
                Text(location.name(for: appLanguage)).font(.title3).foregroundColor(.secondary).multilineTextAlignment(.center)
                
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(appLanguage.localizedString(for: "locked.howTo")).font(.headline)
                        Text(location.requirement(for: appLanguage)).font(.body).foregroundColor(.secondary)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text(appLanguage.localizedString(for: "locked.hint")).font(.headline)
                        Text(location.hint(for: appLanguage)).font(.body).foregroundColor(.secondary)
                    }
                }
                .padding().background(Color(uiColor: .secondarySystemBackground)).cornerRadius(12).padding(.horizontal)
                Spacer()
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(appLanguage.localizedString(for: "locked.close")) { dismiss() }.fontWeight(.bold)
                }
            }
        }
    }
}

extension HeritageLocation: Identifiable {
    var id: String { nameEN }
    var icon: String { nameEN.contains("Clock Tower") ? "clock.fill" : "mountain.2.fill" }
}

struct LocationDetailView: View {
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    let location: HeritageLocation
    @Binding var userPoints: Int
    
    @State private var showLanguageAlert: Bool = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    Image(systemName: location.icon)
                        .font(.system(size: 60)).foregroundColor(.blue).padding()
                        .background(Color.blue.opacity(0.15)).clipShape(Circle())
                    
                    Text(location.name(for: appLanguage)).font(.title).bold().multilineTextAlignment(.center)
                    Text(appLanguage.localizedString(for: "loc.unlockedLayers")).font(.subheadline).foregroundColor(.green)
                }
                .padding(.vertical)
                
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                    NavigationLink(destination: HeritageMapView(geoJSONFileName: "monuments.geojson")) {
                        HomeMenuCard(icon: "map.fill", title: appLanguage.localizedString(for: "loc.mapsTitle"), description: appLanguage.localizedString(for: "loc.mapsDesc"), color: .blue)
                    }

                    NavigationLink(destination: ChatView(scannedObject: location.name(for: appLanguage), coordinate: location.coordinate)) {
                        HomeMenuCard(icon: "brain.head.profile", title: appLanguage.localizedString(for: "loc.tutorTitle"), description: appLanguage.localizedString(for: "loc.tutorDesc"), color: .purple)
                    }

                    NavigationLink(destination: QuizView(userPoints: $userPoints, dynamicTopic: location.name(for: appLanguage))) {
                        HomeMenuCard(
                            icon: "gamecontroller.fill",
                            title: appLanguage.localizedString(for: "loc.quizTitle"),
                            description: appLanguage.localizedString(for: "loc.quizDesc"),
                            color: .green
                        )
                    }
                }
                .padding(.horizontal)
            }
        }
        .navigationTitle(appLanguage.localizedString(for: "loc.title"))
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
    }
}

struct ArchitectureAnalysisView: View {
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    let location: HeritageLocation

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ZStack {
                    Color(uiColor: .secondarySystemBackground)
                    Image(systemName: "building.columns.fill").font(.system(size: 80)).foregroundColor(.red).padding(.vertical, 40)
                }
                .cornerRadius(16).padding(.horizontal)

                VStack(alignment: .leading, spacing: 12) {
                    Text(appLanguage.localizedString(for: "arch.structStyle")).font(.title2).bold()
                    Text(String(format: appLanguage.localizedString(for: "arch.structDesc"), location.name(for: appLanguage)))
                        .font(.body).foregroundColor(.secondary)

                    Divider().padding(.vertical, 8)

                    Text(appLanguage.localizedString(for: "arch.preservation")).font(.title2).bold()
                    Text(appLanguage.localizedString(for: "arch.preservationDesc")).font(.body).foregroundColor(.secondary)
                }
                .padding(.horizontal)
            }
        }
        .navigationTitle("\(appLanguage.localizedString(for: "loc.archTitle")): \(location.name(for: appLanguage))")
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

class LocationUnlockManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private var locationManager = CLLocationManager()
    private let heritageLocations: [HeritageLocation]

    init(locations: [HeritageLocation]) {
        self.heritageLocations = locations
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let userLocation = locations.last else { return }

        var currentUnlocked = UserDefaults.standard.string(forKey: "unlockedLocationsData") ?? "Tutorial: The Echo Artifact"
        var didUnlockNew = false

        for heritage in heritageLocations {
            let heritageLoc = CLLocation(latitude: heritage.coordinate.latitude, longitude: heritage.coordinate.longitude)
            let distance = userLocation.distance(from: heritageLoc)

            if distance <= 200.0 {
                if !currentUnlocked.contains(heritage.nameEN) {
                    currentUnlocked += ",\(heritage.nameEN)"
                    didUnlockNew = true
                }
            }
        }

        if didUnlockNew {
            DispatchQueue.main.async {
                UserDefaults.standard.set(currentUnlocked, forKey: "unlockedLocationsData")
            }
        }
    }
}

#Preview {
    HeritageEchoHomeView()
}
