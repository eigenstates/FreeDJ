#if os(iOS)
import UIKit

class AppDelegateImpl: UIResponder, UIApplicationDelegate {
    static var orientationLock = UIInterfaceOrientationMask.landscape
    
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return AppDelegateImpl.orientationLock
    }
}

typealias AppDelegate = AppDelegateImpl
#endif
