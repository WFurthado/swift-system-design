import UIKit
import Foundation

enum CustomQueueType {
    case serial
    case concurrent
}

final class CustomDispatchQueue {
    
    private let type: CustomQueueType
    private var tasks: [() -> Void] = []
    private let condition = NSCondition()
    private var activeWorkers = 0
    private var isRunning = true
    private let maxConcurrent: Int
    
    init(type: CustomQueueType, concurrentLimit: Int = 3) {
        self.type = type
        self.maxConcurrent = (type == .serial) ? 1 : concurrentLimit
        
        // Start worker threads upfront for concurrent
        if type == .concurrent {
            for _ in 0..<maxConcurrent {
                Thread { [weak self] in
                    self?.workerLoop()
                }.start()
            }
        } else {
            Thread { [weak self] in
                self?.workerLoop()
            }.start()
        }
    }
    
    deinit { stop() }
}

// MARK: - Public APIs

extension CustomDispatchQueue {
    
    func async(_ block: @escaping () -> Void) {
        condition.lock()
        tasks.append(block)
        condition.signal()
        condition.unlock()
    }
    
    func sync(_ block: @escaping () -> Void) {
        let condition = NSCondition()
        var finished = false
        
        async {
            block()
            condition.lock()
            finished = true
            condition.signal()
            condition.unlock()
        }
        
        condition.lock()
        while !finished {
            condition.wait()
        }
        condition.unlock()
    }
    
    func stop() {
        condition.lock()
        isRunning = false
        condition.broadcast() // wake up all workers
        condition.unlock()
    }
}

// MARK: - Internal Worker Thread Logic

private extension CustomDispatchQueue {
    
    func workerLoop() {
        while true {
            condition.lock()
            while tasks.isEmpty && isRunning {
                condition.wait()
            }
            
            if !isRunning {
                condition.unlock()
                break
            }
            
            let task = tasks.removeFirst()
            condition.unlock()
            
            task()
        }
    }
}

let serialQueue = CustomDispatchQueue(type: .serial)
let concurrentQueue = CustomDispatchQueue(type: .concurrent, concurrentLimit: 2)

print("=== SERIAL QUEUE ===")
for i in 1...3 {
    serialQueue.async {
        print("Serial Task \(i) start")
        Thread.sleep(forTimeInterval: 1)
        print("Serial Task \(i) end")
    }
}


sleep(6)
print("=== CONCURRENT QUEUE ===")
for i in 1...5 {
    concurrentQueue.async {
        print("Concurrent Task \(i) start")
        Thread.sleep(forTimeInterval: 1)
        print("Concurrent Task \(i) end")
    }
}

serialQueue.sync {
    print("Sync operation ✅ finished after all serial tasks")
}

