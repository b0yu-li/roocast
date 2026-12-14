import Foundation

/// What a launch is allowed to put on screen.
enum StartupSurface: Equatable {
    case hidden
    case onboarding
    case launcher
}

/// AC1–AC3. Login-item launches stay hidden. Otherwise setup runs until it is finished.
enum StartupPresentation {
    static func surface(isLoginLaunch: Bool, onboardingCompleted: Bool) -> StartupSurface {
        if isLoginLaunch { return .hidden }
        if onboardingCompleted { return .launcher }
        return .onboarding
    }
}
