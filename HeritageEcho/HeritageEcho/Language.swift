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
            "home.arDesc": [.english: "Point your camera at a historical landmark or scan a QR code to unlock a new mission, learn about the building.", .cantonese: "將鏡頭對準歷史地標或掃描二維碼以解鎖新任務，了解建築物。"],
            "home.missionBoard": [.english: "Mission Board", .cantonese: "任務佈告板"],
            "home.unlockedCard": [.english: "Unlocked - Tap to Explore", .cantonese: "已解鎖 - 輕觸以探索"],
            "home.lockedCard": [.english: "Locked - Tap for hints", .cantonese: "未解鎖 - 輕觸查看提示"],
            "home.replayAudio": [.english: "Replay Audio Guide", .cantonese: "重新播放語音導覽"],
            "home.audioSpeech": [.english: "Welcome to the Heritage Echo Mission Board, %@. You currently have %d points. Your goal for Stage %d is %d points. Tap 'Open AR Scanner' to scan landmarks in the real world.", .cantonese: "歡迎來到文脈迴響任務佈告板，%@。你目前有 %d 分。你喺第 %d 階段嘅目標係 %d 分。輕觸『開啟 AR 掃描器』喺現實世界掃描地標。"],
            "home.intro": [.english: "Discover the hidden history of Hong Kong through Augmented Reality and AI. Scan historical landmarks to reveal the past and interact with our AI tutor.", .cantonese: "透過擴增實境 (AR) 同 AI 探索香港隱藏嘅歷史。掃描歷史地標，重現過去，仲可以同 AI 導師互動學習。"],
            
            "loc.title": [.english: "Location Hub", .cantonese: "地點中心"],
            "loc.unlockedLayers": [.english: "All interactive layers successfully unlocked.", .cantonese: "所有互動圖層已成功解鎖。"],
            "loc.mapsTitle": [.english: "Historical Maps", .cantonese: "歷史地圖"],
            "loc.mapsDesc": [.english: "View dynamic GeoJSON map overlay.", .cantonese: "查看動態 GeoJSON 地圖疊加層。"],
            "loc.tutorTitle": [.english: "AI Tutor", .cantonese: "AI 導師"],
            "loc.tutorDesc": [.english: "Ask questions about this specific landmark.", .cantonese: "詢問關於呢個特定地標嘅問題。"],
            "loc.quizTitle": [.english: "Culture Quiz", .cantonese: "文化問答"],
            "loc.quizDesc": [.english: "Test your knowledge and earn points.", .cantonese: "測試你嘅知識並賺取分數。"],
            "locked.title": [.english: "Location Locked", .cantonese: "地點已鎖定"],
            "locked.howTo": [.english: "How to unlock:", .cantonese: "如何解鎖："],
            "locked.hint": [.english: "Hint:", .cantonese: "提示："],
            "locked.close": [.english: "Close", .cantonese: "關閉"],
            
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
            "tut.analyzing": [.english: "Analyzing Object...", .cantonese: "正在分析物件..."],
            
            "quiz.title": [.english: "Cultural Quiz", .cantonese: "文化測驗"],
            "quiz.completed": [.english: "Quiz Completed!", .cantonese: "挑戰完成！"],
            "quiz.youScored": [.english: "You Scored", .cantonese: "你的得分"],
            "quiz.playAgain": [.english: "Play Again", .cantonese: "再玩一次"],
            "quiz.engineLoading": [.english: "Initializing local AI engine...", .cantonese: "正在初始化本地模組..."],
            "quiz.loading": [.english: "Generating quiz questions...", .cantonese: "正在生成測驗題目..."],
            "quiz.failed": [.english: "Failed to load quiz", .cantonese: "載入測驗失敗"],
            "quiz.tryAgain": [.english: "Try Again", .cantonese: "重試"],
            "quiz.questionProgress": [.english: "Question %d of %d", .cantonese: "第 %d 題，共 %d 題"],
            "quiz.score": [.english: "Score", .cantonese: "得分"],
            "quiz.finish": [.english: "Finish", .cantonese: "完成"],
            "quiz.next": [.english: "Next Question", .cantonese: "下一題"],
            "quiz.hardCode": [.english: "Hard Coded Questions", .cantonese: "預設題庫"],
            
            "map.explore_nearby": [.english: "Explore Heritage within 5km", .cantonese: "探索附近 5 公里內嘅古蹟"],
            "map.getting_location": [.english: "Getting your location...", .cantonese: "獲取緊你嘅位置..."],
            "map.no_monuments_nearby": [.english: "No heritage found within 5km", .cantonese: "附近 5 公里內搵唔到古蹟"],
            "map.no_address": [.english: "Address not provided", .cantonese: "未提供地址"],
            "map.distance": [.english: "Distance: %d meters", .cantonese: "距離：%d 米"],
            "map.nearby_title": [.english: "Nearby Heritage", .cantonese: "附近嘅古蹟"],
            "map.close": [.english: "Close", .cantonese: "關閉"],
            "map.heritage_name": [.english: "Heritage Name", .cantonese: "古蹟名稱"],
            "map.location": [.english: "Location", .cantonese: "位置"],
            "map.district": [.english: "District: %@", .cantonese: "地區：%@"],
            "map.historical_ref": [.english: "Historical Reference", .cantonese: "歷史參考"],
            "map.dec_year": [.english: "Declaration Year: %d", .cantonese: "宣佈年份：%d"],
            "map.file_ref": [.english: "File Reference: %@", .cantonese: "檔案參考：%@"],
            "map.external_links": [.english: "External Links", .cantonese: "外部連結"],
            "map.amo_page": [.english: "Antiquities and Monuments Office Page", .cantonese: "古物古蹟辦事處網頁"],
            "map.details_title": [.english: "Heritage Details", .cantonese: "古蹟詳情"]
        ]
        
        return localizedData[key]?[self] ?? key
    }
}
