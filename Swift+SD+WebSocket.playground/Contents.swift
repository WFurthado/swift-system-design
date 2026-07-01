import UIKit
import SwiftData
import Combine
import Foundation

//MARK: 1️⃣ CORE MODELS (SwiftData)
enum MessageState: String, Codable {
    case pending
    case sent
    case delivered
    case read
    case failed
}

enum MessageType: String, Codable {
    case text
    case image
    case video
    case voice
}

@Model
final class Message {
    @Attribute(.unique) var localId: String
    var serverId: String?

    var chatId: String
    var senderId: String

    var type: MessageType
    var text: String?
    var mediaId: String?
    var replyTo: String?

    var state: MessageState
    var retryCount: Int

    var createdAt: Date
    var serverAt: Date?

    init(
        chatId: String,
        senderId: String,
        type: MessageType,
        text: String? = nil,
        mediaId: String? = nil,
        replyTo: String? = nil
    ) {
        self.localId = UUID().uuidString
        self.chatId = chatId
        self.senderId = senderId
        self.type = type
        self.text = text
        self.mediaId = mediaId
        self.replyTo = replyTo
        self.state = .pending
        self.retryCount = 0
        self.createdAt = .now
    }
}

//MARK: 2️⃣ CRYPTO (E2EE – PAYLOAD ONLY)
final class CryptoManager {

    @MainActor static let shared = CryptoManager()

    func encrypt(_ text: String) -> String {
        // Placeholder – real impl uses Double Ratchet
        Data(text.utf8).base64EncodedString()
    }

    func decrypt(_ cipherText: String) -> String {
        String(data: Data(base64Encoded: cipherText)!, encoding: .utf8)!
    }
}

//MARK: 3️⃣ WEBSOCKET (ASYNC/AWAIT + COMBINE)

final class WebSocketBridge {

    private var socket: URLSessionWebSocketTask?
    private let subject = PassthroughSubject<[String: Any], Never>()

    var events: AnyPublisher<[String: Any], Never> {
        subject.eraseToAnyPublisher()
    }

    func connect() {
        let url = URL(string: "wss://chat.example.com")!
        socket = URLSession.shared.webSocketTask(with: url)
        socket?.resume()

        /*
         Giving error - FIX
         Task { await self.listen() }
         */
    }

    func send(_ payload: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: payload)
        socket?.send(.data(data)) { _ in }
    }

    private func listen() async {
        while true {
            guard let result = try? await socket?.receive() else { break }
            if case .data(let data) = result,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                subject.send(json)
            }
        }
    }
}

//MARK: 4️⃣ RETRY LOGIC (EXPONENTIAL BACKOFF)

final class RetryScheduler {

    private let maxRetries = 5

    func shouldRetry(_ message: Message) -> Bool {
        message.retryCount < maxRetries
    }

    func delay(for retry: Int) -> TimeInterval {
        pow(2, Double(retry))
    }

    func retryPendingMessages(
        context: ModelContext,
        send: (Message) -> Void
    ) {
        let pendingMessages = (try? context.fetch(
            FetchDescriptor<Message>(
                predicate: #Predicate {
                    $0.state == .pending || $0.state == .failed
                }
            )
        )) ?? []

        for message in pendingMessages {
            guard message.retryCount < maxRetries else {
                message.state = .failed
                continue
            }

            message.retryCount += 1

            let delay = pow(2, Double(message.retryCount))
            DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
                send(message)
            }
        }

        try? context.save()
    }

}

//MARK: 5️⃣ CHAT SERVICE (HEART OF SYSTEM)

final class ChatService {

    // MARK: - Dependencies
    private let socket: WebSocketBridge
    private let context: ModelContext
    private let retryScheduler = RetryScheduler()

    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init
    init(context: ModelContext) {
        self.context = context
        self.socket = WebSocketBridge(
            url: URL(string: "wss://your-chat-server.com/ws")!
        )
        bindSocket()
        socket.connect()
    }

    // MARK: - Bind socket events
    private func bindSocket() {
        socket.events
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                self?.handle(event)
            }
            .store(in: &cancellables)
    }

    // MARK: - Send message
    func sendMessage(_ message: Message) {
        let cipherText = message.text.map {
            CryptoManager.shared.encrypt($0)
        }

        let payload: [String: Any] = [
            "event": "MESSAGE",
            "requestId": UUID().uuidString,
            "payload": [
                "chatId": message.chatId,
                "localMessageId": message.localId,
                "type": message.type.rawValue,
                "cipherText": cipherText as Any,
                "mediaId": message.mediaId as Any,
                "replyTo": message.replyTo as Any,
                "clientTimestamp": Int(message.createdAt.timeIntervalSince1970)
            ]
        ]

        socket.send(payload)
    }

    // MARK: - Incoming events
    private func handle(_ event: [String: Any]) {
        guard let type = event["event"] as? String else { return }

        switch type {
        case "ACK":
            handleACK(event)
        case "DELIVERY_UPDATE":
            updateState(event, state: .delivered)
        case "READ_UPDATE":
            updateState(event, state: .read)
        default:
            break
        }
    }

    // MARK: - ACK
    private func handleACK(_ event: [String: Any]) {
        guard
            let payload = event["payload"] as? [String: Any],
            let localId = payload["localMessageId"] as? String,
            let serverId = payload["serverMessageId"] as? String
        else { return }

        let message = try? context.fetch(
            FetchDescriptor<Message>(
                predicate: #Predicate { $0.localId == localId }
            )
        ).first

        message?.serverId = serverId
        message?.state = .sent
        message?.serverAt = .now

        try? context.save()
    }

    // MARK: - Delivery / Read
    private func updateState(_ event: [String: Any], state: MessageState) {
        guard
            let payload = event["payload"] as? [String: Any],
            let serverId = payload["messageId"] as? String
        else { return }

        let message = try? context.fetch(
            FetchDescriptor<Message>(
                predicate: #Predicate { $0.serverId == serverId }
            )
        ).first

        message?.state = state
        try? context.save()
    }
}

//MARK: 📄 7️⃣ ReactionService.swift

final class ReactionService {

    private let socket: WebSocketBridge

    init(socket: WebSocketBridge) {
        self.socket = socket
    }

    func addReaction(
        chatId: String,
        messageId: String,
        emoji: String
    ) {
        let payload: [String: Any] = [
            "event": "REACTION",
            "requestId": UUID().uuidString,
            "payload": [
                "chatId": chatId,
                "messageId": messageId,
                "emoji": emoji,
                "action": "ADD"
            ]
        ]

        socket.send(payload)
    }

    func removeReaction(
        chatId: String,
        messageId: String,
        emoji: String
    ) {
        let payload: [String: Any] = [
            "event": "REACTION",
            "requestId": UUID().uuidString,
            "payload": [
                "chatId": chatId,
                "messageId": messageId,
                "emoji": emoji,
                "action": "REMOVE"
            ]
        ]

        socket.send(payload)
    }
}

// 8️⃣ BACKGROUND TASK + PUSH WAKE

final class BGTaskManager {

    func register() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "chat.retry",
            using: nil
        ) { task in
            ChatEnvironment.shared.chatService.retryPendingMessages()
            task.setTaskCompleted(success: true)
        }
    }
}

func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any]
) async -> UIBackgroundFetchResult {

    ChatEnvironment.shared.socket.connect()
    ChatEnvironment.shared.chatService.retryPendingMessages()
    return .newData
}

//MARK: 9️⃣ VIEW MODEL
@MainActor
final class ChatViewModel: ObservableObject {

    @Published var messages: [Message] = []

    private let context: ModelContext
    private let service: ChatService

    init(context: ModelContext, service: ChatService) {
        self.context = context
        self.service = service
        load()
    }

    func send(text: String, chatId: String, userId: String) {
        let msg = Message(
            chatId: chatId,
            senderId: userId,
            type: .text,
            text: text
        )
        context.insert(msg)
        try? context.save()
        service.sendMessage(msg)
    }

    func load() {
        messages = (try? context.fetch(
            FetchDescriptor<Message>(
                sortBy: [.init(\.createdAt)]
            )
        )) ?? []
    }
}

//MARK:  1️⃣0️⃣ SWIFTUI VIEW

struct ChatView: View {

    @StateObject var vm: ChatViewModel
    @State private var text = ""

    var body: some View {
        VStack {
            List(vm.messages) { msg in
                Text(msg.text ?? "")
                    .foregroundStyle(msg.state == .failed ? .red : .primary)
            }

            HStack {
                TextField("Message", text: $text)
                Button("Send") {
                    vm.send(
                        text: text,
                        chatId: "chat-123",
                        userId: "user-1"
                    )
                    text = ""
                }
            }
        }
    }
}

