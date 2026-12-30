import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 独立安装没有相机的首次设置。初始使用原相册的液态玻璃路径，并尊重系统降低透明度。
        UserDefaults.standard.register(defaults: [
            "lucida.dual2.glass": true,
            "lucida.dual2.glassStyle": "liquid",
            "lucida.dual2.panelTheme": "glass"
        ])
        AppLog.boot()
        let window = CameraWindow(frame: UIScreen.main.bounds)
        window.backgroundColor = .black
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = DualAlbumViewController()
        self.window = window
        window.makeKeyAndVisible()
        return true
    }
}
