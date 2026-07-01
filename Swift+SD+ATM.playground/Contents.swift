import UIKit
import Foundation

enum ATMError: Error {
    case invalidPIN
    case insufficientFunds
    case invalidAmount
    case cardNotInserted
}

protocol AccountOperations {
    func authenticate(_ pin: String) -> Bool

    func getBalance() async -> Double

    func deposit(_ amount: Double) async throws

    func withdraw(_ amount: Double) async throws
}

protocol ATMActionProtocol {
    func insertCard(account: BankAccount, pin: String) async throws

    func ejectCard() async

    func deposit(_ amount: Double) async throws

    func withdraw(_ amount: Double) async throws

    func checkBalance() async throws -> Double
}

actor BankAccount: AccountOperations {
    nonisolated let accountNumber: String
    private let pin: String
    private var balance: Double

    init(accountNumber: String, pin: String, initialBalance: Double = 0) {
        self.accountNumber = accountNumber
        self.pin = pin
        self.balance = initialBalance
    }

    nonisolated func authenticate(_ pin: String) -> Bool { self.pin == pin }

    func getBalance() -> Double { balance }

    func deposit(_ amount: Double) throws {
        guard amount > 0 else { throw ATMError.invalidAmount }
        balance += amount
    }

    func withdraw(_ amount: Double) throws {
        guard amount > 0 else { throw ATMError.invalidAmount }
        guard balance >= amount else { throw ATMError.insufficientFunds }
        balance -= amount
    }
}

actor ATM: ATMActionProtocol {
    private weak var currentAccount: BankAccount?

    func insertCard(account: BankAccount, pin: String) async throws {
        let isAuthenticated = account.authenticate(pin)
        guard isAuthenticated else { throw ATMError.invalidPIN }
        currentAccount = account
    }

    func ejectCard() {
        currentAccount = nil
    }

    func deposit(_ amount: Double) async throws {
        guard let account = currentAccount else { throw ATMError.cardNotInserted }
        try await account.deposit(amount)
    }

    func withdraw(_ amount: Double) async throws {
        guard let account = currentAccount else { throw ATMError.cardNotInserted }
        try await account.withdraw(amount)
    }

    func checkBalance() async throws -> Double {
        guard let account = currentAccount else { throw ATMError.cardNotInserted }
        return await account.getBalance()
    }
}


let account = BankAccount(accountNumber: "123", pin: "4321", initialBalance: 1000)
let atm = ATM()

Task {
    do {
        try await atm.insertCard(account: account, pin: "4321")
        try await atm.deposit(500)
        try await atm.withdraw(200)
        let balance = try await atm.checkBalance()
        print("Final Balance: \(balance)") // 1300.0
        await atm.ejectCard()
    } catch {
        print("ATM Error: \(error)")
    }
}
