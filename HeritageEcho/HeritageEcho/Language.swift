import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case cantonese = "zh-HK"
    
    var id: String { self.rawValue }
    
    var displayName: String {
        switch self {
        case .english: return "English"
        case .cantonese: return "廣東話"
        }
    }
    
    func localizedString(for key: String) -> String {
        let localizedData: [String: [AppLanguage: String]] = [
            "home.title": [.english: "HeritageEcho", .cantonese: "文脈迴響"],
            "home.welcome": [.english: "Welcome back,", .cantonese: "歡迎返嚟，"],
            "home.pts": [.english: "Pts", .cantonese: "積分"],
            "home.stageProgress": [.english: "Stage %d Progress", .cantonese: "第 %d 階段進度"],
            "home.devModeActive": [.english: "Developer Mode Active: All locations unlocked.", .cantonese: "開發者模式已啟用：所有地點已解鎖。"],
            "home.arTitle": [.english: "Open AR Scanner", .cantonese: "開啟 AR 掃描器"],
            "home.arDesc": [.english: "Point your camera at a historical landmark or scan a QR code to unlock a new mission.", .cantonese: "將鏡頭對準歷史地標或掃描二維碼以解鎖新任務。"],
            "home.missionBoard": [.english: "Mission Board", .cantonese: "任務佈告板"],
            "home.unlockedCard": [.english: "Unlocked - Tap to Explore", .cantonese: "已解鎖 - 輕觸以探索"],
            "home.lockedCard": [.english: "Locked - Tap for hints", .cantonese: "未解鎖 - 輕觸查看提示"],
            "home.replayAudio": [.english: "Replay Audio Guide", .cantonese: "重新播放語音導覽"],
            "home.audioSpeech": [.english: "Welcome to the Heritage Echo Mission Board, %@. You currently have %d points. Your goal for Stage %d is %d points. Tap 'Open AR Scanner' to scan landmarks in the real world.", .cantonese: "歡迎來到文脈迴響任務佈告板，%@。你目前有 %d 分。你喺第 %d 階段嘅目標係 %d 分。輕觸『開啟 AR 掃描器』喺現實世界掃描地標。"],
            
            "loc.title": [.english: "Location Hub", .cantonese: "地點中心"],
            "loc.unlockedLayers": [.english: "All interactive layers successfully unlocked.", .cantonese: "所有互動圖層已成功解鎖。"],
            "loc.mapsTitle": [.english: "Historical Maps", .cantonese: "歷史地圖"],
            "loc.mapsDesc": [.english: "View dynamic GeoJSON map overlay.", .cantonese: "查看動態 GeoJSON 地圖疊加層。"],
            "loc.timeTitle": [.english: "Time Map", .cantonese: "時間地圖"],
            "loc.timeDesc": [.english: "View historical orthophotos of the area within a 5-kilometer radius of this site.", .cantonese: "查看此地點方圓 5 公里範圍內嘅歷史正射影像。"],
            "loc.tutorTitle": [.english: "AI Tutor", .cantonese: "AI 導師"],
            "loc.tutorDesc": [.english: "Ask questions about this specific landmark.", .cantonese: "詢問關於呢個特定地標嘅問題。"],
            "loc.quizTitle": [.english: "Culture Quiz", .cantonese: "文化問答"],
            "loc.quizDesc": [.english: "Test your knowledge and earn points.", .cantonese: "測試你嘅知識並賺取分數。"],
            "loc.archTitle": [.english: "Architecture", .cantonese: "建築風格"],
            "loc.archDesc": [.english: "Compare structural styles and heritage.", .cantonese: "比較結構風格同文化遺產。"],
            
            "locked.title": [.english: "Location Locked", .cantonese: "地點已鎖定"],
            "locked.howTo": [.english: "How to unlock:", .cantonese: "如何解鎖："],
            "locked.hint": [.english: "Hint:", .cantonese: "提示："],
            "locked.close": [.english: "Close", .cantonese: "關閉"],
            
            "arch.structStyle": [.english: "Structural Style", .cantonese: "結構風格"],
            "arch.structDesc": [.english: "The %@ features distinct historical architectural elements, blending functional utility with enduring aesthetic value indicative of its era.", .cantonese: "%@ 具有獨特嘅歷史建築元素，融合咗實用功能同代表其時代嘅持久美學價值。"],
            "arch.preservation": [.english: "Heritage Preservation", .cantonese: "文物保護"],
            "arch.preservationDesc": [.english: "Maintained under local antiquities ordinances, this structure's key visual characteristics have been preserved using non-invasive reinforcement techniques to retain authenticity.", .cantonese: "喺本地古物條例下進行維護，該結構嘅關鍵視覺特徵已採用非侵入式加固技術進行保護，以保持其真實性。"],
            
            "ar.init": [.english: "Initializing AR...", .cantonese: "正在初始化 AR..."],
            "ar.permError": [.english: "Camera permission is permanently required for AR.", .cantonese: "AR 功能必須獲得相機權限。"],
            "ar.locError": [.english: "Location permission is required for accurate AR placement.", .cantonese: "準確嘅 AR 放置需要定位權限。"],
            "ar.sessionFail": [.english: "AR Session Failed: %@", .cantonese: "AR 會話失敗: %@"],
            "ar.devMode": [.english: "Developer Mode", .cantonese: "開發者模式"],
            "ar.forceLock": [.english: "Force Lock 3D Model (Test)", .cantonese: "強制鎖定 3D 模型 (測試)"],
            "ar.visualLocked": [.english: "Visual Locked: Tsim Sha Tsui Clock Tower", .cantonese: "視覺鎖定：尖沙咀鐘樓"],
            "ar.withinRange": [.english: "Within range! Frame the silhouette to lock perspective.", .cantonese: "已進入範圍！請將剪影對齊框內以鎖定視角。"],
            "ar.away": [.english: "%.0f meters away from Clock Tower", .cantonese: "距離鐘樓 %.0f 米"],
            "ar.selectEra": [.english: "Select Historical Era", .cantonese: "選擇歷史年代"],
            "ar.era": [.english: "Era", .cantonese: "年代"],
            "ar.historical": [.english: "Historical", .cantonese: "歷史"],
            "ar.present": [.english: "Present", .cantonese: "現代"],
            "ar.blend": [.english: "Blend Ratio", .cantonese: "融合比例"],
            
            "time.latestPhoto": [.english: " (Latest government photo)", .cantonese: " (最新政府照片)"],
            "time.yearUnit": [.english: "Year %d", .cantonese: "%d 年"],
            
            "tutor.title": [.english: "AI Tutor", .cantonese: "AI 歷史導師"],
            "tutor.languageLabel": [.english: "Language", .cantonese: "語言"],
            "tutor.thinking": [.english: "Thinking...", .cantonese: "諗緊..."],
            "tutor.placeholder": [.english: "Ask about this landmark...", .cantonese: "問下關於呢個地標嘅嘢..."],
            "tutor.modelLoading": [.english: "Model loading error.", .cantonese: "模型加載錯誤。"],
            "tutor.fallbackResponse": [.english: "I cannot generate a response right now.", .cantonese: "我依家無辦法產生回應。"],
            
            "tut.scanObj": [.english: "Scan an Object", .cantonese: "掃描物件"],
            "tut.processing": [.english: "Processing", .cantonese: "處理中"],
            "tut.identified": [.english: "Object Identified", .cantonese: "已識別物件"],
            "tut.complete": [.english: "Complete", .cantonese: "完成"],
            "tut.scanDesc": [.english: "Point your camera at any everyday object (like a cup, laptop, or chair) and tap the screen to scan it.", .cantonese: "將相機對準任何日常物品（例如杯、電腦或凳），然後輕觸螢幕進行掃描。"],
            "tut.procDesc": [.english: "Our AI is identifying the object...", .cantonese: "AI 正在識別物品..."],
            "tut.identDesc": [.english: "Object detected: %@! Choose an interaction below.", .cantonese: "偵測到物品：%@！請喺下方選擇互動。"],
            "tut.compDesc": [.english: "Tutorial Complete!", .cantonese: "教學完成！"],
            "tut.talkAI": [.english: "Talk to AI about %@", .cantonese: "同 AI 傾下關於 %@"],
            "tut.quizAI": [.english: "Take a Quiz on %@", .cantonese: "進行關於 %@ 嘅問答"],
            "tut.claim": [.english: "Finish & Claim 100 Pts", .cantonese: "完成並領取 100 分"],
            "tut.analyzing": [.english: "Analyzing Object...", .cantonese: "正在分析物件..."]
        ]
        
        return localizedData[key]?[self] ?? key
    }
}
