# 紅綠燈倒數地圖（SignalMap）iOS App

把「路口紅綠燈倒數地圖」網頁包成 iPhone App，用 SideStore 安裝。

- 地圖、記錄路口、倒數顯示都和網頁版相同（網頁檔在 `SignalMap/Web/index.html`）
- 紀錄只存在這支手機的 App 裡，不會上傳
- 定位改用 iOS 原生 GPS；開著 App 時螢幕不會自動鎖定
- 「備份」頁的下載會跳出分享選單，可以存到「檔案」
- 網頁版的紀錄可以用備份功能搬過來：網頁版匯出 JSON，App 裡貼上匯入

## SideStore 來源

```
https://github.com/<帳號>/SignalMap/releases/latest/download/source.json
```

每次推到 `main`，GitHub Actions 會在雲端 Mac 編譯未簽名的 `SignalMap.ipa`，
發佈到 Releases，並更新 `source.json`。

## 檔案

```
project.yml                     XcodeGen 設定（含定位權限說明文字）
SignalMap/SignalMapApp.swift    App 進入點
SignalMap/WebMapView.swift      顯示網頁、原生定位、備份下載
SignalMap/Web/index.html        地圖網頁本體
.github/workflows/build.yml     自動編譯並發佈
.github/scripts/make_source.py  產生 SideStore 來源檔
```
