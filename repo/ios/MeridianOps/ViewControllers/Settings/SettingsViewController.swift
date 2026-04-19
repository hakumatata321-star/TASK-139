import UIKit
import LocalAuthentication

// MARK: - SettingsViewController

final class SettingsViewController: UIViewController {

    // MARK: Section / Row Model

    private enum RowAction {
        case navigate(() -> Void)
        case toggle(Bool, (Bool) -> Void)
        case destructive(() -> Void)
        case info(String)
    }

    private struct Row {
        let title: String
        let subtitle: String?
        let icon: String         // SF Symbol name
        let iconColor: UIColor
        let action: RowAction
        var isDestructive: Bool = false
    }

    private struct Section {
        let title: String
        var rows: [Row]
    }

    // MARK: Data

    private var sections: [Section] = []

    var currentUser: User?
    var isAdmin: Bool { currentUser?.role == .administrator }

    // MARK: Callbacks

    var onChangePassword: (() -> Void)?
    var onUserManagement: (() -> Void)?
    var onSiteGeofences: (() -> Void)?
    var onIPAllowlist: (() -> Void)?
    var onTagDefinitions: (() -> Void)?
    var onBackupRestore: (() -> Void)?
    var onAuditLog: (() -> Void)?
    var onImportData: (() -> Void)?
    var onExportData: (() -> Void)?
    var onDeleteMyData: (() -> Void)?

    // MARK: Biometric state

    private var biometricEnabled: Bool = false

    // MARK: Subviews

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .insetGrouped)
        tv.delegate = self
        tv.dataSource = self
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 52
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.register(UITableViewCell.self, forCellReuseIdentifier: "SettingsCell")
        return tv
    }()

    private let versionLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13)
        l.textColor = .tertiaryLabel
        l.textAlignment = .center
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    // MARK: Init

    init() {
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        buildSections()
    }

    // MARK: Setup

    private func setupUI() {
        title = "Settings"
        view.backgroundColor = .systemGroupedBackground

        let versionString: String
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
            versionString = "MeridianOps v\(version) (\(build))"
        } else {
            versionString = "MeridianOps"
        }
        versionLabel.text = versionString

        view.addSubview(tableView)
        view.addSubview(versionLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: versionLabel.topAnchor, constant: -8),

            versionLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            versionLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            versionLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])
    }

    // MARK: Build Sections

    func buildSections() {
        sections = []

        // MARK: Profile Section
        let user = currentUser
        let roleName: String
        switch user?.role {
        case .administrator: roleName = "Administrator"
        case .contentEditor: roleName = "Content Editor"
        default: roleName = "Standard User"
        }
        let ouText = user?.organizationalUnit.isEmpty == false ? user!.organizationalUnit : "—"

        var profileRows: [Row] = [
            Row(title: user?.username ?? "—",
                subtitle: "\(roleName) · OU: \(ouText)",
                icon: "person.crop.circle",
                iconColor: .systemBlue,
                action: .info("")),
            Row(title: "Change Password",
                subtitle: nil,
                icon: "lock.rotation",
                iconColor: .systemOrange,
                action: .navigate { [weak self] in self?.onChangePassword?() }),
            Row(title: "Face ID / Touch ID",
                subtitle: nil,
                icon: "faceid",
                iconColor: .systemGreen,
                action: .toggle(biometricEnabled) { [weak self] enabled in
                    self?.biometricEnabled = enabled
                    if enabled { self?.enrollBiometric() }
                })
        ]
        sections.append(Section(title: "Profile", rows: profileRows))

        // MARK: Admin Section
        if isAdmin {
            let adminRows: [Row] = [
                Row(title: "User Management", subtitle: nil, icon: "person.2", iconColor: .systemIndigo,
                    action: .navigate { [weak self] in self?.onUserManagement?() }),
                Row(title: "Site Geofences", subtitle: nil, icon: "mappin.and.ellipse", iconColor: .systemRed,
                    action: .navigate { [weak self] in self?.onSiteGeofences?() }),
                Row(title: "IP Allowlist", subtitle: nil, icon: "network", iconColor: .systemCyan,
                    action: .navigate { [weak self] in self?.onIPAllowlist?() }),
                Row(title: "Tag Definitions", subtitle: nil, icon: "tag", iconColor: .systemYellow,
                    action: .navigate { [weak self] in self?.onTagDefinitions?() }),
                Row(title: "Backup & Restore", subtitle: nil, icon: "externaldrive", iconColor: .systemGray,
                    action: .navigate { [weak self] in self?.onBackupRestore?() }),
                Row(title: "Audit Log", subtitle: nil, icon: "doc.text.magnifyingglass", iconColor: .systemPurple,
                    action: .navigate { [weak self] in self?.onAuditLog?() })
            ]
            sections.append(Section(title: "Administration", rows: adminRows))
        }

        // MARK: Data Section
        let deleteRow = Row(title: "Delete My Data (GDPR)", subtitle: nil, icon: "trash", iconColor: .systemRed,
                            action: .destructive { [weak self] in self?.confirmDeleteData() }, isDestructive: true)
        let dataRows: [Row] = [
            Row(title: "Import Data", subtitle: nil, icon: "square.and.arrow.down", iconColor: .systemTeal,
                action: .navigate { [weak self] in self?.onImportData?() }),
            Row(title: "Export Data", subtitle: nil, icon: "square.and.arrow.up", iconColor: .systemBlue,
                action: .navigate { [weak self] in self?.onExportData?() }),
            deleteRow
        ]
        sections.append(Section(title: "Data", rows: dataRows))

        tableView.reloadData()
    }

    // MARK: Biometric enrollment

    private func enrollBiometric() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            showAlert("Biometrics Unavailable", message: error?.localizedDescription ?? "Biometric authentication is not available on this device.")
            biometricEnabled = false
            tableView.reloadData()
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                localizedReason: "Enable biometric login for MeridianOps") { [weak self] success, err in
            DispatchQueue.main.async {
                if !success {
                    self?.biometricEnabled = false
                    self?.tableView.reloadData()
                }
            }
        }
    }

    // MARK: Confirm delete

    private func confirmDeleteData() {
        let alert = UIAlertController(
            title: "Delete My Data",
            message: "This will permanently delete all your personal data in accordance with GDPR Article 17. This action cannot be undone.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.onDeleteMyData?()
        })
        present(alert, animated: true)
    }

    private func showAlert(_ title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITableViewDataSource & Delegate

extension SettingsViewController: UITableViewDataSource, UITableViewDelegate {

    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        sections[section].rows.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        sections[section].title
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let row = sections[indexPath.section].rows[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: "SettingsCell")
        cell.textLabel?.text = row.title
        cell.textLabel?.textColor = row.isDestructive ? .systemRed : .label
        cell.detailTextLabel?.text = row.subtitle
        cell.detailTextLabel?.textColor = .secondaryLabel

        // Icon
        let iconConfig = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        let iconImage = UIImage(systemName: row.icon, withConfiguration: iconConfig)?
            .withTintColor(.white, renderingMode: .alwaysOriginal)

        let iconBg = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 30))
        iconBg.backgroundColor = row.iconColor
        iconBg.layer.cornerRadius = 7
        iconBg.clipsToBounds = true

        let imgView = UIImageView(image: iconImage)
        imgView.frame = CGRect(x: 7, y: 7, width: 16, height: 16)
        imgView.contentMode = .scaleAspectFit
        iconBg.addSubview(imgView)

        cell.imageView?.image = nil
        // Wrap in container for proper sizing
        let containerView = UIView(frame: CGRect(x: 0, y: 0, width: 34, height: 34))
        iconBg.center = CGPoint(x: 17, y: 17)
        containerView.addSubview(iconBg)
        cell.accessoryView = nil

        switch row.action {
        case .navigate:
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
        case .toggle(let isOn, _):
            let sw = UISwitch()
            sw.isOn = isOn
            sw.tag = indexPath.section * 100 + indexPath.row
            sw.addTarget(self, action: #selector(switchToggled(_:)), for: .valueChanged)
            cell.accessoryView = sw
            cell.selectionStyle = .none
        case .destructive:
            cell.accessoryType = .none
            cell.selectionStyle = .default
        case .info:
            cell.accessoryType = .none
            cell.selectionStyle = .none
        }

        return cell
    }

    @objc private func switchToggled(_ sender: UISwitch) {
        let section = sender.tag / 100
        let row = sender.tag % 100
        guard section < sections.count, row < sections[section].rows.count else { return }
        if case .toggle(_, let handler) = sections[section].rows[row].action {
            handler(sender.isOn)
        }
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = sections[indexPath.section].rows[indexPath.row]
        switch row.action {
        case .navigate(let handler): handler()
        case .destructive(let handler): handler()
        default: break
        }
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        UITableView.automaticDimension
    }
}
