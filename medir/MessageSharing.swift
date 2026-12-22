import MessageUI
import SwiftUI
import UIKit

struct MessageShareButton: View {
    @Environment(\.openURL) private var openURL
    let message: String
    let title: String
    let systemImage: String
    let showsTitle: Bool

    @State private var isMessageComposerPresented = false
    @State private var isMessageUnavailableAlertPresented = false

    init(
        message: String,
        title: String,
        systemImage: String = "square.and.arrow.up",
        showsTitle: Bool = false
    ) {
        self.message = message
        self.title = title
        self.systemImage = systemImage
        self.showsTitle = showsTitle
    }

    var body: some View {
        Button {
            shareViaMessages()
        } label: {
            if showsTitle {
                Label(title, systemImage: systemImage)
            } else {
                Image(systemName: systemImage)
            }
        }
        .accessibilityLabel(title)
        .sheet(isPresented: $isMessageComposerPresented) {
            MessageComposeView(body: message)
                .ignoresSafeArea()
        }
        .alert("Messages Unavailable", isPresented: $isMessageUnavailableAlertPresented) {
            Button("Copy Message") {
                UIPasteboard.general.string = message
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Messages is not configured on this device. You can copy the formatted summary instead:\n\n\(message)")
        }
    }

    private func shareViaMessages() {
        if MFMessageComposeViewController.canSendText() {
            isMessageComposerPresented = true
            return
        }

        guard let smsURL = makeSMSURL(body: message) else {
            isMessageUnavailableAlertPresented = true
            return
        }

        openURL(smsURL) { accepted in
            if !accepted {
                isMessageUnavailableAlertPresented = true
            }
        }
    }

    private func makeSMSURL(body: String) -> URL? {
        var components = URLComponents()
        components.scheme = "sms"
        components.queryItems = [URLQueryItem(name: "body", value: body)]
        return components.url
    }
}

struct MessageComposeView: UIViewControllerRepresentable {
    let body: String
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.body = body
        controller.messageComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }

        func messageComposeViewController(
            _ controller: MFMessageComposeViewController,
            didFinishWith result: MessageComposeResult
        ) {
            dismiss()
        }
    }
}
