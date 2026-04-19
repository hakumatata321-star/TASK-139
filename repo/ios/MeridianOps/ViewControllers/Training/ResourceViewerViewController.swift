import UIKit
import Foundation
import PDFKit
import AVKit
import SafariServices

// MARK: - ResourceViewerViewController

final class ResourceViewerViewController: UIViewController {

    // MARK: - Private State

    /// A frozen, detached copy of the resource so it is safe to read after Realm
    /// potentially invalidates the live EmbeddedObject.
    private let resourceTitle: String
    private let resourceType: ResourceType
    private let filePath: String
    private let urlReference: String

    // MARK: - UI

    private let errorLabel: UILabel = {
        let lbl = UILabel()
        lbl.translatesAutoresizingMaskIntoConstraints = false
        lbl.text          = "Unable to load resource.\nNo local file or URL is available."
        lbl.textAlignment = .center
        lbl.numberOfLines = 0
        lbl.font          = UIFont.preferredFont(forTextStyle: .body)
        lbl.textColor     = .secondaryLabel
        lbl.isHidden      = true
        return lbl
    }()

    private let activityIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .large)
        ai.translatesAutoresizingMaskIntoConstraints = false
        ai.hidesWhenStopped = true
        return ai
    }()

    // MARK: - Init

    init(resource: Resource) {
        self.resourceTitle  = resource.title
        self.resourceType   = resource.type
        self.filePath       = resource.filePath
        self.urlReference   = resource.urlReference
        super.init(nibName: nil, bundle: nil)
        self.title = resource.title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - Lifecycle

    override func loadView() {
        super.loadView()
        view.backgroundColor = .systemBackground
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        setupBaseViews()
        presentContent()
    }

    // MARK: - Base Layout

    private func setupBaseViews() {
        view.addSubview(errorLabel)
        view.addSubview(activityIndicator)

        NSLayoutConstraint.activate([
            errorLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            errorLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            errorLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            errorLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),

            activityIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: - Content Routing

    private func presentContent() {
        switch resourceType {
        case .pdf:
            presentPDF()
        case .mp4:
            presentVideo()
        case .url, .docx:
            presentWeb()
        }
    }

    // MARK: - PDF

    private func presentPDF() {
        activityIndicator.startAnimating()

        var pdfDocument: PDFDocument?

        if !filePath.isEmpty {
            let url = URL(fileURLWithPath: filePath)
            pdfDocument = PDFDocument(url: url)
        } else if !urlReference.isEmpty,
                  let url = URL(string: urlReference) {
            pdfDocument = PDFDocument(url: url)
        }

        activityIndicator.stopAnimating()

        guard let document = pdfDocument else {
            showError()
            return
        }

        let pdfView = PDFView()
        pdfView.translatesAutoresizingMaskIntoConstraints = false
        pdfView.document         = document
        pdfView.autoScales       = true
        pdfView.displayMode      = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor  = .systemBackground

        view.addSubview(pdfView)
        NSLayoutConstraint.activate([
            pdfView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            pdfView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pdfView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    // MARK: - Video

    private func presentVideo() {
        var playerItem: AVPlayerItem?

        if !filePath.isEmpty {
            let url = URL(fileURLWithPath: filePath)
            playerItem = AVPlayerItem(url: url)
        } else if !urlReference.isEmpty,
                  let url = URL(string: urlReference) {
            playerItem = AVPlayerItem(url: url)
        }

        guard let item = playerItem else {
            showError()
            return
        }

        let player = AVPlayer(playerItem: item)
        let playerVC = AVPlayerViewController()
        playerVC.player = player

        addChild(playerVC)
        playerVC.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(playerVC.view)
        playerVC.didMove(toParent: self)

        NSLayoutConstraint.activate([
            playerVC.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            playerVC.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            playerVC.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            playerVC.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        player.play()
    }

    // MARK: - Web / URL / Document

    private func presentWeb() {
        // Prefer filePath for documents (.docx); fall back to urlReference
        let rawPath = !filePath.isEmpty ? filePath : urlReference

        guard !rawPath.isEmpty else {
            showError()
            return
        }

        // Build a URL: treat absolute paths as file URLs; otherwise parse as-is.
        let url: URL
        if rawPath.hasPrefix("/") {
            url = URL(fileURLWithPath: rawPath)
        } else if let parsed = URL(string: rawPath) {
            url = parsed
        } else {
            showError()
            return
        }

        let safariVC = SFSafariViewController(url: url)
        safariVC.delegate = self
        safariVC.preferredControlTintColor = UIColor(named: "AccentColor") ?? .systemBlue

        // Embed Safari as a child so it fills the whole screen inside the nav stack
        addChild(safariVC)
        safariVC.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(safariVC.view)
        safariVC.didMove(toParent: self)

        NSLayoutConstraint.activate([
            safariVC.view.topAnchor.constraint(equalTo: view.topAnchor),
            safariVC.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            safariVC.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            safariVC.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    // MARK: - Error State

    private func showError() {
        errorLabel.isHidden = false
    }
}

// MARK: - SFSafariViewControllerDelegate

extension ResourceViewerViewController: SFSafariViewControllerDelegate {
    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        navigationController?.popViewController(animated: true)
    }
}
