import SwiftUI

struct SettingView: View {
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    @AppStorage("isAudioGuideEnabled") private var isAudioGuideEnabled: Bool = false
    @AppStorage("userName") private var userName: String = "Carson Wu"
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    var body: some View {
        Form {
            Section(header: Text(appLanguage == .cantonese ? "用戶檔案" : "User Profile")) {
                TextField(appLanguage == .cantonese ? "姓名" : "Name", text: $userName)
            }
            
            Section(header: Text(appLanguage == .cantonese ? "語言設定" : "Language Settings")) {
                Picker(appLanguage == .cantonese ? "應用程式語言" : "App Language", selection: $appLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                .pickerStyle(.menu)
            }
            
            Section(
                header: Text(appLanguage == .cantonese ? "無障礙輔助" : "Accessibility"),
                footer: Text(appLanguage == .cantonese ? "專為視障用戶設計。啟用後，系統將會透過語音自動讀出螢幕上的關鍵元素同導航提示。" : "Designed for visually impaired users. When enabled, the interface will automatically read out key screen elements and navigation prompts via voice.")
            ) {
                Toggle(appLanguage == .cantonese ? "啟用自動語音導覽" : "Enable Automatic Audio Guide", isOn: $isAudioGuideEnabled)
                    .accessibilityLabel(appLanguage == .cantonese ? "啟用自動語音導覽開關" : "Enable automatic audio guide toggle")
            }
            
            Section(
                header: Text(appLanguage == .cantonese ? "開發者選項" : "Developer Options"),
                footer: Text(appLanguage == .cantonese ? "全局開發者模式。啟用後將解鎖所有位置任務，並開放 AR 掃描器強制鎖定等測試功能。" : "Global developer mode. When enabled, all location missions are unlocked, and testing features like forced lock in the AR scanner become available.")
            ) {
                Toggle(appLanguage == .cantonese ? "開發者模式" : "Developer Mode", isOn: $isDevModeActive)
                    .tint(.orange)
                    .accessibilityLabel(appLanguage == .cantonese ? "開發者模式開關" : "Developer mode toggle")
            }
        }
        .navigationTitle(appLanguage == .cantonese ? "設定" : "Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingView()
}
