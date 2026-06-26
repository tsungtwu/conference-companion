# Conference Companion

一個 macOS 研討會助手：現場錄講者聲音、邊聽邊打筆記、用 iPhone 連續互通相機拍投影片、
標記重點，結束後自動轉逐字稿（本機）並用 Claude 產生可分享的摘要。

專為 **GTC 2026（6/1、6/3、6/4）現場實體** 場景設計。

## 需求
- macOS 14+（開發機為 macOS 26 / Xcode 26.5）
- 第一次開啟會請求：麥克風、相機、語音辨識權限
- AI 總結需 Anthropic API Key（設定 ▸ AI 總結）

## 開啟與執行
```bash
cd ~/Documents/workspace/ConferenceCompanion
xcodegen generate        # 由 project.yml 產生 .xcodeproj
open ConferenceCompanion.xcodeproj
```
在 Xcode 按 ▶ 執行（Scheme: ConferenceCompanion）。

## Phase 1 功能（已實作）
- 🎙️ 錄音 + 即時波形 + 計時 + 暫停/繼續
- ⌨️ 即時筆記（自動時間戳）
- ⭐ 一鍵標記重點（⌘M）
- 📷 拍投影片（⌘P，AVCapture，含 iPhone 連續互通相機）+ Vision OCR
- 🗂 議程清單（依日期分組）、深色現代化 UI
- 🗣 本機批次逐字稿（Apple Speech，離線）
- ▶️ 回顧頁：時間軸 scrubber ↔ 逐字稿同步、投影片膠卷、跳轉
- ✨ Claude 自動總結（TL;DR / 重點 / 行動項 / 金句）
- 📤 匯出 Markdown / 複製分享摘要

## 架構
- SwiftUI + SwiftData（@Model）
- 服務層協定化：`TranscriptionProvider`（本機 Speech 已實作，雲端為 Phase 2）
- 媒體存於 `~/Library/Application Support/ConferenceCompanion/<sessionID>/`

## 現場小提醒
- 用 AirPods／外接麥克風收講者更清楚
- 部分場次禁止錄音/拍照，開錄前留意現場標示與議程規範
- 長場次本機逐字稿較花時間，建議散場後再轉
