import SwiftUI

struct SettingView: View {
    @AppStorage("isDevModeActive") private var isDevModeActive: Bool = false
    @AppStorage("isAudioGuideEnabled") private var isAudioGuideEnabled: Bool = false
    @AppStorage("userName") private var userName: String = "Carson Wu"
    @AppStorage("appLanguage") private var appLanguage: AppLanguage = .english
    
    @AppStorage("isHardCodeMode") private var isHardCodeMode: Bool = false
    @AppStorage("showARDevUI") private var showARDevUI: Bool = false
    @AppStorage("showChatDevUI") private var showChatDevUI: Bool = false
    @AppStorage("showQuizDevUI") private var showQuizDevUI: Bool = false
        
    @AppStorage("isChatHardCodeMode") private var isChatHardCodeMode: Bool = false
    @AppStorage("isQuizHardCodeMode") private var isQuizHardCodeMode: Bool = true
    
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
                            header: Text(appLanguage == .cantonese ? "開發者選項" : "Developer Options"),
                            footer: Text(appLanguage == .cantonese ? "全局開發者模式。啟用後將解鎖所有位置任務，並允許您管理各頁面的硬編碼模式與獨立設定。" : "Global developer mode. When enabled, all location missions are unlocked, and you can manage hard-coded modes and individual UI settings for each page.")
                        ) {
                            Toggle(appLanguage == .cantonese ? "開發者模式" : "Developer Mode", isOn: $isDevModeActive)
                                .tint(.orange)
                                .accessibilityLabel(appLanguage == .cantonese ? "開發者模式開關" : "Developer mode toggle")
                            
                            if isDevModeActive {
                                Toggle(appLanguage == .cantonese ? "全域硬編碼模式 (Bypass LLM)" : "Global Hard Code Mode", isOn: $isHardCodeMode)
                                    .tint(.red)
                                    .onChange(of: isHardCodeMode) { _, newValue in
                                        if newValue {
                                            isChatHardCodeMode = true
                                            isQuizHardCodeMode = true
                                        }
                                    }
                                
                                Toggle(appLanguage == .cantonese ? "在 AR 顯示開發者設定" : "Show Dev UI in AR Camera", isOn: $showARDevUI)
                                    .tint(.orange)
                                Toggle(appLanguage == .cantonese ? "在聊天室顯示硬編碼設定" : "Show Dev UI in Chat View", isOn: $showChatDevUI)
                                    .tint(.orange)
                                Toggle(appLanguage == .cantonese ? "在測驗顯示硬編碼與除錯" : "Show Dev UI in Quiz View", isOn: $showQuizDevUI)
                                    .tint(.orange)
                            }
                        }
                    }
        .navigationTitle(appLanguage == .cantonese ? "設定" : "Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingView()
}
