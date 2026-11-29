import Foundation

enum Launch {
    static let freePeriod = false
    static var isFree: Bool {
        guard freePeriod else { return false }
        let args = ProcessInfo.processInfo.arguments
        return !(args.contains("-paid-mode") || args.contains("-paywall") || args.contains("-legacy-ended") || args.contains("-intro-paywall"))
    }
}

extension Entitlement {
    func hasPro(at now: Date) -> Bool {
        Launch.isFree || (!Launch.freePeriod && trialDays > 0 && proStartedAt == nil && trialClaimedAt == nil) || isPremium(at: now)
    }
}
