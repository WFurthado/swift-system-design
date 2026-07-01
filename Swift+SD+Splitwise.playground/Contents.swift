import UIKit

var greeting = "Hello, playground"

struct Group {
    let id: UUID
    let name: String
    let users: [User]
    var expenses: [Expense] {
        didSet {
            updateExpense()
        }
    }
    var expensesByUser: [User: [User: Double]]
    
    mutating func initExpensesToZero() {
        var expenses: [User: [User: Double]] = [:]
        for user in users {
            expenses[user] = users.reduce(into: [:]) { result, otherUser in
                result[otherUser] = 0
            }
        }
        self.expensesByUser = expenses
    }

    mutating func updateExpense() {
        guard let currentExpense = expenses.last, let paidByDict = expensesByUser[currentExpense.paidBy] else { return }
        for user in currentExpense.splits {
            let user = user.key
            if user != currentExpense.paidBy {
                expensesByUser[user]?[currentExpense.paidBy, default: 0] += paidByDict[user] ?? 0
            }
        }
    }
}

struct User: Identifiable, Hashable {
    let id: UUID
    let name: String
}

struct Expense: Identifiable {
    let id: UUID
    let description: String
    let amount: Double
    let paidBy: User
    let splits: [User: Double] // Who owes how much
}

func calculateNetBalances(users: [User], expenses: [Expense]) -> [User: Double] {
    var balances: [User: Double] = [:]

    for expense in expenses {
        for (participant, share) in expense.splits {
            if participant.id == expense.paidBy.id {
                continue // No debt to self
            }
            // Participant owes the payer
            balances[participant, default: 0] -= share
            balances[expense.paidBy, default: 0] += share
        }
    }

    return balances
}




let userA = User(id: UUID(), name: "A")
let userB = User(id: UUID(), name: "B")
let userC = User(id: UUID(), name: "C")

let expense1 = Expense(
    id: UUID(),
    description: "Dinner",
    amount: 3000,
    paidBy: userA,
    splits: [
        userA: 1000,
        userB: 1000,
        userC: 1000
    ]
)

let expense2 = Expense(
    id: UUID(),
    description: "Snacks",
    amount: 600,
    paidBy: userB,
    splits: [
        userA: 200,
        userB: 200,
        userC: 200
    ]
)

var userDict = [User: [User: Double]]()

func initUserDict() {
    
}

@MainActor func calculateExpense(expense: Expense) {
    
    var paidByDict = userDict[expense.paidBy]
    
    for (user, share) in expense.splits {
        if paidByDict == nil {
            
        }
    }
}
