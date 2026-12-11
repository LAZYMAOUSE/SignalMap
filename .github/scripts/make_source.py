"""產生 SideStore / AltStore 的來源檔 source.json。

GitHub Actions 會傳入環境變數：REPO、TAG、VERSION、BUILD、IPA_PATH。
"""
import json
import os
from datetime import datetime, timezone

repo = os.environ["REPO"]           # 例如 yourname/SignalMap
tag = os.environ["TAG"]             # 例如 build-12
version = os.environ["VERSION"]     # 例如 1.0.12（必須和 IPA 內的版本號一致）
build = os.environ["BUILD"]         # 例如 12
ipa_path = os.environ["IPA_PATH"]

owner = repo.split("/")[0]
base = f"https://github.com/{repo}/releases/download/{tag}"
date = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
ipa_url = f"{base}/SignalMap.ipa"
size = os.path.getsize(ipa_path)
notes = f"自動編譯 #{build}"

# 同時提供新版（versions 陣列）與舊版（app 層級欄位）格式，
# 讓新舊版本的 SideStore / AltStore 都能解析。
# 刻意不放 appPermissions：舊版 SideStore 的格式不同，放了反而會解析失敗。

source = {
    "name": "紅綠燈倒數地圖",
    "identifier": f"io.github.{owner.lower()}.signalmap.source",
    "subtitle": "在地圖上看自己記錄的路口紅綠燈倒數",
    "iconURL": f"{base}/icon.png",
    "website": f"https://github.com/{repo}",
    "apps": [
        {
            "name": "紅綠燈倒數地圖",
            "bundleIdentifier": "com.example.signalmap",
            "developerName": owner,
            "subtitle": "路口紅綠燈倒數",
            "localizedDescription": (
                "記錄常經過路口的紅綠燈秒數，開車時自動顯示前方路口還剩幾秒。\n"
                "紀錄只存在這支手機的 App 裡。"
            ),
            "iconURL": f"{base}/icon.png",
            "tintColor": "1C4FD6",
            # 舊版格式
            "version": version,
            "versionDate": date,
            "versionDescription": notes,
            "downloadURL": ipa_url,
            "size": size,
            # 新版格式
            "versions": [
                {
                    "version": version,
                    "buildVersion": build,
                    "date": date,
                    "localizedDescription": notes,
                    "downloadURL": ipa_url,
                    "size": size,
                    "minOSVersion": "17.0",
                }
            ],
        }
    ],
    "news": [],
}

with open("source.json", "w", encoding="utf-8") as f:
    json.dump(source, f, ensure_ascii=False, indent=2)
print(json.dumps(source, ensure_ascii=False, indent=2))
