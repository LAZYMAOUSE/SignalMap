import SwiftUI

@main
struct SignalMapApp: App {
    var body: some Scene {
        WindowGroup {
            WebMapView()
                .background(Color(red: 0xEC / 255.0, green: 0xEF / 255.0, blue: 0xF3 / 255.0))
                .onAppear {
                    // 開車時畫面不要自動變暗、鎖定
                    UIApplication.shared.isIdleTimerDisabled = true
                }
        }
    }
}
