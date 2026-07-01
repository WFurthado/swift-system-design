import UIKit

protocol AnalyticsProvider {
    func track(event name: String, properties: [String: Any]?)
    func setUserProperty(key: String, value: String)
}

final class Analytics {
    static func logEvent(_ name: String, parameters: [String: Any]?) {
        print("Sent Event : \(name)")
    }

    static func setUserProperty(_ key: String, forName value: String) {
        print("Set User property : \(key)")
    }
}

actor QueuedAnalyticsProvider {
    static let shared: QueuedAnalyticsProvider = QueuedAnalyticsProvider(maxRetry: 3)
    private var eventQueue: [[String: Any]] = []
    private var userPropertyQueue: [[String: Any]] = []
    private var retryCount: Int = 0

    init(maxRetry: Int = 0) {
        retryCount = maxRetry
    }

    func track(event name: String, properties: [String: Any]?) {
        let payload: [String: Any] = [
            "event": name,
            "timestamp": Date().timeIntervalSince1970,
            "properties": properties ?? [:]
        ]
        eventQueue.append(payload)
        Task {
            await sendNextEventIfNeeded()
        }
    }
    
    func setUserProperty(key: String, value: String) {
        let payload: [String: Any] = [
            "key": key,
            "value": value,
            "timestamp": Date().timeIntervalSince1970
        ]
        userPropertyQueue.append(payload)
        Task {
            await sendUserPropertiesIfNeeded()
        }
    }

    func sendNextEventIfNeeded() async {
        guard eventQueue.isEmpty == false else { return }
        
        var eventQueue = eventQueue.removeFirst()
        
        let success = await sendEventsToServer(endpoint: "/tack-event", data: eventQueue)
        
        if !success {
            let currentRetryCount = (eventQueue["retryCount"] as? Int) ?? 0
            if currentRetryCount <= retryCount {
                eventQueue["retryCount"] = (currentRetryCount + 1)
                self.eventQueue.insert(eventQueue, at: 0)
            } else {
                print("Dropping event after \(currentRetryCount) retries: \(eventQueue["event"] ?? "unknown")")
            }
        }
        await sendNextEventIfNeeded()
    }

    func sendUserPropertiesIfNeeded() async {
        guard userPropertyQueue.isEmpty == false else { return }
        
        var userPropertyQueue = userPropertyQueue.removeFirst()
        
        let success = await sendEventsToServer(endpoint: "/set-user-property", data: userPropertyQueue)
        
        if !success {
            let currentRetryCount = (userPropertyQueue["retryCount"] as? Int) ?? 0
            if currentRetryCount <= retryCount {
                userPropertyQueue["retryCount"] = (currentRetryCount + 1)
                self.userPropertyQueue.insert(userPropertyQueue, at: 0)
            } else {
                print("Dropping event after \(currentRetryCount) retries: \(userPropertyQueue["key"] ?? "unknown")")
            }
        }
        await sendUserPropertiesIfNeeded()
    }
    
    private func sendEventsToServer(endpoint: String, data: [String: Any]) async -> Bool {
        guard let url = URL(string: "https://your-api.com\(endpoint)") else {
            print("Invalid URL: \(endpoint)")
            return false
        }
        
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: data)
        } catch {
            print("JSON encode failed: \(error)")
            return false
        }
        
        do {
            let (_, response) = try await URLSession.shared.data(for: urlRequest)
            if let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) {
                return true
            } else {
               return false
            }
        } catch {
            print("Send failed: \(error)")
            return false
        }
    }
}

final class QueuedAnalyticsWrapper: AnalyticsProvider {
    private let provider = QueuedAnalyticsProvider(maxRetry: 3)
    private let queue = DispatchQueue(label: "com.analytics.queue") // Serial queue

    func track(event name: String, properties: [String: Any]?) {
        // Swift's Any is not Sendable, because it can wrap non-thread-safe types. So [String: Any] is not Sendable, and cannot be passed across concurrency boundaries like to an actor or a Task.
        let properties = (properties ?? [:]) as? [String: String]
        Task {
            await QueuedAnalyticsProvider.shared.track(event: name, properties: properties)
        }
    }
    
    func setUserProperty(key: String, value: String) {
        Task {
            await QueuedAnalyticsProvider.shared.setUserProperty(key: key, value: value)
        }
    }
}

final class FirebaseProvider: AnalyticsProvider {
    
    func track(event name: String, properties: [String: Any]?) {
        Analytics.logEvent(name, parameters: properties)
    }
    
    func setUserProperty(key: String, value: String) {
        Analytics.setUserProperty(value, forName: key)
    }
}

final class AnalyticsManager {
    @MainActor static let shared = AnalyticsManager()
    
    private init() {}
    
    var analyticsProvider: [AnalyticsProvider] = []
    
    func configure(analyticsProvider: [AnalyticsProvider]) {
        self.analyticsProvider = analyticsProvider
    }

    func track(event name: String, properties: [String: Any]?) {
        analyticsProvider.forEach { $0.track(event: name, properties: properties) }
    }

    func setUserProperty(key: String, value: String) {
        analyticsProvider.forEach { $0.setUserProperty(key: key, value: value) }
    }
}

AnalyticsManager.shared.configure(analyticsProvider: [FirebaseProvider(), QueuedAnalyticsWrapper()])

AnalyticsManager.shared.track(event: "Button Tap", properties: ["button": "Primary"])
AnalyticsManager.shared.setUserProperty(key: "userId", value: "12345")

