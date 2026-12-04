import AuthenticationServices
import SwiftUI
import UIKit

/// Apple's UIKit control, connected to the existing backup authorization flow.
@MainActor
struct AppleAuthorizationButton: UIViewRepresentable {
    let onRequest: @MainActor (ASAuthorizationAppleIDRequest) -> Void
    let onCompletion: @MainActor (Result<ASAuthorization, any Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(
            authorizationButtonType: .signIn, authorizationButtonStyle: .whiteOutline)
        button.cornerRadius = 12
        button.accessibilityIdentifier = "account.appleSignIn"
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.addTarget(context.coordinator, action: #selector(Coordinator.signIn(_:)), for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.parent = self
        button.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ASAuthorizationAppleIDButton,
                      context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? uiView.intrinsicContentSize.width, height: 50)
    }

    static func dismantleUIView(_ button: ASAuthorizationAppleIDButton, coordinator: Coordinator) {
        button.removeTarget(coordinator, action: #selector(Coordinator.signIn(_:)), for: .touchUpInside)
        coordinator.cancel()
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: AppleAuthorizationButton
        private var session: AuthorizationSession?

        init(_ parent: AppleAuthorizationButton) { self.parent = parent }

        @objc func signIn(_ button: ASAuthorizationAppleIDButton) {
            guard button.isEnabled, session == nil, let window = button.window else { return }
            let request = ASAuthorizationAppleIDProvider().createRequest()
            parent.onRequest(request)
            let authorization = AuthorizationSession(request: request, window: window) { [weak self] result in
                guard let self, self.session != nil else { return }
                self.session = nil
                self.parent.onCompletion(result)
            }
            session = authorization
            authorization.start()
        }

        func cancel() {
            let active = session
            session = nil
            active?.cancel()
        }
    }
}

/// Retains the controller and the actual presenting window until authorization ends.
@MainActor
private final class AuthorizationSession: NSObject, ASAuthorizationControllerDelegate,
                                          ASAuthorizationControllerPresentationContextProviding {
    private let controller: ASAuthorizationController
    private let window: UIWindow
    private let completion: @MainActor (Result<ASAuthorization, any Error>) -> Void

    init(request: ASAuthorizationAppleIDRequest, window: UIWindow,
         completion: @escaping @MainActor (Result<ASAuthorization, any Error>) -> Void) {
        self.controller = ASAuthorizationController(authorizationRequests: [request])
        self.window = window
        self.completion = completion
        super.init()
        controller.delegate = self
        controller.presentationContextProvider = self
    }

    func start() { controller.performRequests() }
    func cancel() { controller.cancel() }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { window }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        completion(.success(authorization))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        completion(.failure(error))
    }
}
