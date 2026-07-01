import Foundation

// MARK: - Protocols

protocol Observer: AnyObject, Sendable {
    func receive(data: any Sendable)
}

protocol Observable {
    func notify(for event: String, data: any Sendable) async
    func register(event: String, observer: Observer) async
    func unregister(event: String, observer: Observer) async
}

// MARK: - Custom Notification Center

actor CustomNotificationCenter: Observable {
    
    static let shared = CustomNotificationCenter()
    
    private var observers: [String: [Observer]] = [:]
    
    private init() {}
    
    func register(event: String, observer: Observer) {
        if let existingObservers = observers[event] {
            let alreadyRegistered = existingObservers.contains { $0 === observer }
            if alreadyRegistered {
                return
            }
        }
        
        if observers[event] == nil {
            observers[event] = [observer]
        } else {
            observers[event]?.append(observer)
        }
    }
    
    func unregister(event: String, observer: Observer) {
        observers[event]?.removeAll { $0 === observer }
    }
    
    func notify(for event: String, data: any Sendable) {
        observers[event]?.forEach { observer in
            observer.receive(data: data)
        }
    }
}

// MARK: - Example Usage

enum Event: String {
    case buttonTapped = "buttonTapped"
    case dataReceived = "dataReceived"
}

class Sender {
    func sendEvent() async {
        let data = 42 // Int is Sendable
        await CustomNotificationCenter.shared.notify(
            for: Event.buttonTapped.rawValue,
            data: data
        )
    }
}

final class Observer1: Observer, @unchecked Sendable {
    init() {
        Task {
            await CustomNotificationCenter.shared.register(
                event: Event.buttonTapped.rawValue,
                observer: self
            )
        }
    }
    
    func receive(data: any Sendable) {
        if let value = data as? Int {
            print("Observer1 received data: \(value)")
        }
    }
    
    deinit {
//        Task {
//            await CustomNotificationCenter.shared.unregister(
//                event: Event.buttonTapped.rawValue,
//                observer: self
//            )
//        }
    }
}

final class Observer2: Observer, @unchecked Sendable {
    init() {
        Task {
            await CustomNotificationCenter.shared.register(
                event: Event.buttonTapped.rawValue,
                observer: self
            )
        }
    }
    
    func receive(data: any Sendable) {
        if let value = data as? Int {
            print("Observer2 received data: \(value)")
        }
    }
    
    deinit {
//        Task {
//            await CustomNotificationCenter.shared.unregister(
//                event: Event.buttonTapped.rawValue,
//                observer: self
//            )
//        }
    }
}

// MARK: - Testing
let observer1 = Observer1()
let observer2 = Observer2()
let sender = Sender()

Task {
    await sender.sendEvent()
}
