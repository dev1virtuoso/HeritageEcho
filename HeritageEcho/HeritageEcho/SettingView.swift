import SwiftUI

struct SettingView: View {
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    @AppStorage("isAudioGuideEnabled") private var isAudioGuideEnabled: Bool = false
    @AppStorage("userName") private var userName: String = "Carson Wu"
    
    var body: some View {
        Form {
            Section(header: Text("User Profile")) {
                TextField("Name", text: $userName)
            }
            
            Section(
                header: Text("Accessibility"),
                footer: Text("Designed for visually impaired users. When enabled, the interface will automatically read out key screen elements and navigation prompts via voice.")
            ) {
                Toggle("Enable Automatic Audio Guide", isOn: $isAudioGuideEnabled)
                    .accessibilityLabel("Enable automatic audio guide toggle")
            }
            
            Section(
                header: Text("Developer Options"),
                footer: Text("Global developer mode. When enabled, all location missions are unlocked, and testing features like forced lock in the AR scanner become available.")
            ) {
                Toggle("Developer Mode", isOn: $isDevModeActive)
                    .tint(.orange)
                    .accessibilityLabel("Developer mode toggle")
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingView()
}
