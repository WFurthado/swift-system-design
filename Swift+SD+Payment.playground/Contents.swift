import UIKit

struct PaymentMethod {
    let id: String
    let title: String
    let type: String
}


struct PaymentRequest {
    let amount: Double
    let currency: String
    let method: PaymentMethod
    let metadata: [String: String]
}
    
protocol PaymentRepositoryProtocol {
    func getAvailableMethods() -> [PaymentMethod]
}

final class PaymentRepository: PaymentRepositoryProtocol {
    func getAvailableMethods() -> [PaymentMethod] {
        // Could later come from network, cache, etc.
        return [
            PaymentMethod(id: "cc", title: "Credit Card", type: "credit"),
            PaymentMethod(id: "upi", title: "UPI", type: "upi"),
            PaymentMethod(id: "apple", title: "Apple Pay", type: "apple")
        ]
    }
}

// Payment Request
final class PaymentRequestBuilder {
    private var amount: Double = 0
    private var currency: String = "INR"
    private var method: PaymentMethod?
    private var metadata: [String: String] = [:]

    func setAmount(_ value: Double) -> Self {
        amount = value; return self
    }

    func setCurrency(_ code: String) -> Self {
        currency = code; return self
    }

    func setMethod(_ method: PaymentMethod) -> Self {
        self.method = method; return self
    }

    func addMetadata(key: String, value: String) -> Self {
        metadata[key] = value; return self
    }

    func build() -> PaymentRequest {
        guard let method else { fatalError("Payment method required") }
        return PaymentRequest(amount: amount, currency: currency, method: method, metadata: metadata)
    }
}

// Gateways
protocol PaymentProcessor {
    func pay(request: PaymentRequest)
}

final class CreditCardProcessor: PaymentProcessor {
    func pay(request: PaymentRequest) {
        print("💳 Paid ₹\(request.amount) via Credit Card")
    }
}

final class UpiProcessor: PaymentProcessor {
    func pay(request: PaymentRequest) {
        print("📱 Paid ₹\(request.amount) via UPI")
    }
}

final class ApplePayProcessor: PaymentProcessor {
    func pay(request: PaymentRequest) {
        print("🍎 Paid ₹\(request.amount) via Apple Pay")
    }
}

// factory To get which payment
enum PaymentProcessorFactory {
    static func makeProcessor(for type: String) -> PaymentProcessor {
        switch type {
        case "credit": return CreditCardProcessor()
        case "upi": return UpiProcessor()
        case "apple": return ApplePayProcessor()
        default: fatalError("Unknown payment type")
        }
    }
}

// Checkout service
final class CheckoutService {
    func process(using processor: PaymentProcessor, request: PaymentRequest) {
        processor.pay(request: request)
        print("✅ Payment processed successfully.")
    }
}

// View Model
final class PaymentViewModel {
    private let repo: PaymentRepositoryProtocol
    private let checkoutService = CheckoutService()

    init(repo: PaymentRepositoryProtocol) {
        self.repo = repo
    }

    func startPaymentFlow() {
        // 1️⃣ Get available methods (Repository)
        let methods = repo.getAvailableMethods()
        guard let selected = methods.first(where: { $0.type == "upi" }) else { return }

        // 2️⃣ Build request (Builder)
        let request = PaymentRequestBuilder()
            .setAmount(999)
            .setCurrency("INR")
            .setMethod(selected)
            .addMetadata(key: "userId", value: "U123")
            .build()

        // 3️⃣ Create processor (Factory)
        let processor = PaymentProcessorFactory.makeProcessor(for: selected.type)

        // 4️⃣ Process via checkout service
        checkoutService.process(using: processor, request: request)
    }
}

// View Controller
final class PaymentViewController: UIViewController {
    private let viewModel = PaymentViewModel(repo: PaymentRepository())

    override func viewDidLoad() {
        super.viewDidLoad()
        viewModel.startPaymentFlow()
    }
}
