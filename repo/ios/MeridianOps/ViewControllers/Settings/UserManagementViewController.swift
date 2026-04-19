import UIKit
import RxSwift
import RxCocoa

// MARK: - UserCell

private final class UserCell: UITableViewCell {

    static let reuseID = "UserCell"

    private let avatarView: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 20
        v.clipsToBounds = true
        v.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.15)
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let avatarLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .systemBlue
        l.textAlignment = .center
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let usernameLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 15, weight: .semibold)
        l.textColor = .label
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let roleBadge: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 10, weight: .medium)
        l.textAlignment = .center
        l.layer.cornerRadius = 7
        l.clipsToBounds = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let statusDot: UIView = {
        let v = UIView()
        v.layer.cornerRadius = 5
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    private let statusLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .secondaryLabel
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let lastLoginLabel: UILabel = {
        let l = UILabel()
        l.font = .systemFont(ofSize: 12)
        l.textColor = .tertiaryLabel
        l.textAlignment = .right
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupLayout()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupLayout() {
        avatarView.addSubview(avatarLabel)
        [avatarView, usernameLabel, roleBadge, statusDot, statusLabel, lastLoginLabel].forEach {
            contentView.addSubview($0)
        }

        NSLayoutConstraint.activate([
            avatarView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            avatarView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            avatarView.widthAnchor.constraint(equalToConstant: 40),
            avatarView.heightAnchor.constraint(equalToConstant: 40),

            avatarLabel.centerXAnchor.constraint(equalTo: avatarView.centerXAnchor),
            avatarLabel.centerYAnchor.constraint(equalTo: avatarView.centerYAnchor),

            usernameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            usernameLabel.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 12),

            roleBadge.centerYAnchor.constraint(equalTo: usernameLabel.centerYAnchor),
            roleBadge.leadingAnchor.constraint(equalTo: usernameLabel.trailingAnchor, constant: 8),
            roleBadge.trailingAnchor.constraint(lessThanOrEqualTo: lastLoginLabel.leadingAnchor, constant: -8),
            roleBadge.heightAnchor.constraint(equalToConstant: 18),
            roleBadge.widthAnchor.constraint(greaterThanOrEqualToConstant: 55),

            statusDot.topAnchor.constraint(equalTo: usernameLabel.bottomAnchor, constant: 5),
            statusDot.leadingAnchor.constraint(equalTo: avatarView.trailingAnchor, constant: 12),
            statusDot.widthAnchor.constraint(equalToConstant: 10),
            statusDot.heightAnchor.constraint(equalToConstant: 10),
            statusDot.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),

            statusLabel.leadingAnchor.constraint(equalTo: statusDot.trailingAnchor, constant: 5),
            statusLabel.topAnchor.constraint(equalTo: usernameLabel.bottomAnchor, constant: 4),
            statusLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),

            lastLoginLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            lastLoginLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -40),
            lastLoginLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 120)
        ])
    }

    func configure(with user: User) {
        let initials = String(user.username.prefix(2)).uppercased()
        avatarLabel.text = initials

        usernameLabel.text = user.username

        switch user.role {
        case .administrator:
            roleBadge.text = "  Admin  "
            roleBadge.textColor = .systemPurple
            roleBadge.backgroundColor = UIColor.systemPurple.withAlphaComponent(0.12)
            avatarView.backgroundColor = UIColor.systemPurple.withAlphaComponent(0.15)
            avatarLabel.textColor = .systemPurple
        case .contentEditor:
            roleBadge.text = "  Editor  "
            roleBadge.textColor = .systemOrange
            roleBadge.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.12)
            avatarView.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.15)
            avatarLabel.textColor = .systemOrange
        case .standardUser:
            roleBadge.text = "  User  "
            roleBadge.textColor = .systemBlue
            roleBadge.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.12)
            avatarView.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.15)
            avatarLabel.textColor = .systemBlue
        }

        if user.isActive {
            statusDot.backgroundColor = .systemGreen
            statusLabel.text = user.lockedUntil != nil && user.lockedUntil! > Date() ? "Locked" : "Active"
            statusDot.backgroundColor = user.lockedUntil != nil && user.lockedUntil! > Date() ? .systemOrange : .systemGreen
        } else {
            statusDot.backgroundColor = .systemGray
            statusLabel.text = "Inactive"
        }

        if let lastLogin = user.lastLoginAt {
            let df = DateFormatter()
            df.dateStyle = .short
            df.timeStyle = .short
            lastLoginLabel.text = df.string(from: lastLogin)
        } else {
            lastLoginLabel.text = "Never"
        }
    }
}

// MARK: - UserManagementViewController

final class UserManagementViewController: UIViewController {

    // MARK: Callbacks

    var onEditUser: ((User) -> Void)?
    var onDeactivateUser: ((User) -> Void)?
    var onDeleteUser: ((User) -> Void)?

    // MARK: Properties

    private var allUsers: [User] = []
    private var filteredUsers: [User] = []
    private let disposeBag = DisposeBag()

    // MARK: Subviews

    private let searchController: UISearchController = {
        let sc = UISearchController(searchResultsController: nil)
        sc.obscuresBackgroundDuringPresentation = false
        sc.searchBar.placeholder = "Search users..."
        return sc
    }()

    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.register(UserCell.self, forCellReuseIdentifier: UserCell.reuseID)
        tv.rowHeight = UITableView.automaticDimension
        tv.estimatedRowHeight = 68
        tv.separatorInset = UIEdgeInsets(top: 0, left: 68, bottom: 0, right: 0)
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.delegate = self
        tv.dataSource = self
        return tv
    }()

    private let loadingIndicator: UIActivityIndicatorView = {
        let ai = UIActivityIndicatorView(style: .medium)
        ai.hidesWhenStopped = true
        ai.translatesAutoresizingMaskIntoConstraints = false
        return ai
    }()

    private let emptyLabel: UILabel = {
        let l = UILabel()
        l.text = "No users found"
        l.font = .systemFont(ofSize: 17)
        l.textColor = .secondaryLabel
        l.textAlignment = .center
        l.isHidden = true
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
        bindSearch()
    }

    // MARK: Setup

    private func setupUI() {
        title = "User Management"
        view.backgroundColor = .systemBackground

        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true

        view.addSubview(tableView)
        view.addSubview(loadingIndicator)
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            loadingIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    // MARK: Bind Search

    private func bindSearch() {
        searchController.searchBar.rx.text
            .orEmpty
            .distinctUntilChanged()
            .debounce(.milliseconds(200), scheduler: MainScheduler.instance)
            .subscribe(onNext: { [weak self] query in
                self?.applyFilter(query: query)
            })
            .disposed(by: disposeBag)

        searchController.searchBar.rx.cancelButtonClicked
            .subscribe(onNext: { [weak self] in
                self?.applyFilter(query: "")
            })
            .disposed(by: disposeBag)
    }

    private func applyFilter(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            filteredUsers = allUsers
        } else {
            let lower = trimmed.lowercased()
            filteredUsers = allUsers.filter {
                $0.username.lowercased().contains(lower) ||
                $0.organizationalUnit.lowercased().contains(lower)
            }
        }
        emptyLabel.isHidden = !filteredUsers.isEmpty
        tableView.reloadData()
    }

    // MARK: Public API

    func setUsers(_ users: [User]) {
        allUsers = users.sorted { $0.username < $1.username }
        filteredUsers = allUsers
        tableView.reloadData()
        emptyLabel.isHidden = !filteredUsers.isEmpty
    }

    func setLoading(_ loading: Bool) {
        loading ? loadingIndicator.startAnimating() : loadingIndicator.stopAnimating()
    }
}

// MARK: - UITableViewDataSource & Delegate

extension UserManagementViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        filteredUsers.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: UserCell.reuseID, for: indexPath) as? UserCell else {
            return UITableViewCell()
        }
        cell.configure(with: filteredUsers[indexPath.row])
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let user = filteredUsers[indexPath.row]
        presentUserActions(for: user)
    }

    // MARK: Context Actions (swipe)

    func tableView(_ tableView: UITableView, trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let user = filteredUsers[indexPath.row]

        let deleteAction = UIContextualAction(style: .destructive, title: "Delete") { [weak self] _, _, completion in
            self?.confirmDelete(user: user)
            completion(true)
        }
        deleteAction.image = UIImage(systemName: "trash")

        let deactivateTitle = user.isActive ? "Deactivate" : "Activate"
        let deactivateAction = UIContextualAction(style: .normal, title: deactivateTitle) { [weak self] _, _, completion in
            self?.onDeactivateUser?(user)
            completion(true)
        }
        deactivateAction.backgroundColor = .systemOrange
        deactivateAction.image = UIImage(systemName: user.isActive ? "person.fill.xmark" : "person.fill.checkmark")

        return UISwipeActionsConfiguration(actions: [deleteAction, deactivateAction])
    }

    func tableView(_ tableView: UITableView, leadingSwipeActionsConfigurationForRowAt indexPath: IndexPath) -> UISwipeActionsConfiguration? {
        let user = filteredUsers[indexPath.row]

        let editAction = UIContextualAction(style: .normal, title: "Edit Role") { [weak self] _, _, completion in
            self?.presentRoleEditor(for: user)
            completion(true)
        }
        editAction.backgroundColor = .systemBlue
        editAction.image = UIImage(systemName: "pencil")

        return UISwipeActionsConfiguration(actions: [editAction])
    }

    // MARK: Helpers

    private func presentUserActions(for user: User) {
        let sheet = UIAlertController(title: user.username, message: nil, preferredStyle: .actionSheet)

        sheet.addAction(UIAlertAction(title: "Edit Role", style: .default) { [weak self] _ in
            self?.presentRoleEditor(for: user)
        })

        let deactivateTitle = user.isActive ? "Deactivate Account" : "Activate Account"
        sheet.addAction(UIAlertAction(title: deactivateTitle, style: .default) { [weak self] _ in
            self?.onDeactivateUser?(user)
        })

        sheet.addAction(UIAlertAction(title: "Delete User", style: .destructive) { [weak self] _ in
            self?.confirmDelete(user: user)
        })

        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }

    private func presentRoleEditor(for user: User) {
        let sheet = UIAlertController(title: "Change Role for \(user.username)", message: nil, preferredStyle: .actionSheet)

        for role in [UserRole.administrator, .contentEditor, .standardUser] {
            let name: String
            switch role {
            case .administrator: name = "Administrator"
            case .contentEditor: name = "Content Editor"
            case .standardUser: name = "Standard User"
            }
            let isCurrent = user.role == role
            sheet.addAction(UIAlertAction(title: isCurrent ? "✓ \(name)" : name, style: .default) { [weak self] _ in
                self?.onEditUser?(user)
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
        }
        present(sheet, animated: true)
    }

    private func confirmDelete(user: User) {
        let alert = UIAlertController(
            title: "Delete User",
            message: "Are you sure you want to permanently delete \(user.username)? This action cannot be undone.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.onDeleteUser?(user)
        })
        present(alert, animated: true)
    }
}
