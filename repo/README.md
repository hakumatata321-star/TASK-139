# MeridianOps

**Type:** iOS mobile app (primary deliverable) · Node.js REST API server (dev/admin companion only) · React web admin UI (dev/admin companion only)

MeridianOps is a field-operations management iOS app designed for teams that need secure attendance tracking, settlement management, and tamper-evident audit logging. **The iOS app is the primary deliverable: it is fully offline-capable and requires no internet connection or backend server to operate.** All data is stored locally in an encrypted Realm database on-device. The app supports biometric authentication and geofence-based clock-in validation.

The companion Node.js server and React admin UI are **dev/admin-only tools** — they exist for development, integration testing, and administration purposes only. They are not required by, and must not be used as a production backend for, the iOS app.

## Architecture & Tech Stack

- **iOS App:** Swift 5.9, UIKit, RealmSwift (encrypted local database), RxSwift/RxCocoa
- **Companion Dev Server:** Node.js 20, TypeScript, Express, SQLite (better-sqlite3)
- **Admin Web UI:** React 18, Vite — accessible at **http://localhost:3002** when running via Docker
- **Containerization:** Docker, Docker Compose

## Project Structure

```
MeridianOps/
├── ios/
│   ├── MeridianOps/                  # Primary app target
│   │   ├── AppDelegate.swift
│   │   ├── SceneDelegate.swift
│   │   ├── Coordinators/
│   │   │   ├── AppCoordinator.swift
│   │   │   ├── AuthCoordinator.swift
│   │   │   ├── AnalyticsCoordinator.swift
│   │   │   ├── ClockInCoordinator.swift
│   │   │   ├── ProcurementCoordinator.swift
│   │   │   └── TrainingCoordinator.swift
│   │   ├── Infrastructure/
│   │   │   ├── AuditLogService.swift
│   │   │   ├── BCryptService.swift
│   │   │   ├── BackgroundTaskManager.swift
│   │   │   ├── BiometricService.swift
│   │   │   ├── CryptoService.swift
│   │   │   ├── DeviceFingerprintService.swift
│   │   │   ├── GeofenceService.swift
│   │   │   ├── HashingService.swift
│   │   │   ├── IPValidationService.swift
│   │   │   ├── KeychainService.swift
│   │   │   ├── RealmManager.swift
│   │   │   ├── TaggingService.swift
│   │   │   └── TimeDriftService.swift
│   │   ├── Services/
│   │   │   ├── AnalyticsEventService.swift
│   │   │   ├── AuthService.swift
│   │   │   ├── BackupService.swift
│   │   │   ├── CSVExporter.swift
│   │   │   ├── CSVImporter.swift
│   │   │   ├── DataDeletionService.swift
│   │   │   ├── FileManagerService.swift
│   │   │   ├── ImportValidator.swift
│   │   │   ├── RestoreService.swift
│   │   │   ├── SecurityQuestionService.swift
│   │   │   ├── SettlementService.swift
│   │   │   ├── StepUpValidator.swift
│   │   │   ├── XLSXExporter.swift
│   │   │   └── XLSXParser.swift
│   │   ├── Repositories/
│   │   │   ├── AnalyticsEventRepository.swift
│   │   │   ├── AnalyticsRepository.swift
│   │   │   ├── ClockInRepository.swift
│   │   │   ├── CourseRepository.swift
│   │   │   ├── PurchaseOrderRepository.swift
│   │   │   ├── ReceivingRepository.swift
│   │   │   ├── ReturnRepository.swift
│   │   │   └── SupplierRepository.swift
│   │   ├── Models/
│   │   │   ├── AnalyticsEvent.swift
│   │   │   ├── AuditEntry.swift
│   │   │   ├── AuthModels.swift
│   │   │   ├── Chapter.swift
│   │   │   ├── ClockIn.swift
│   │   │   ├── Course.swift
│   │   │   ├── CourseVersion.swift
│   │   │   ├── PurchaseOrder.swift
│   │   │   ├── Resource.swift
│   │   │   ├── ResourceProgress.swift
│   │   │   ├── SecurityQuestion.swift
│   │   │   ├── Session.swift
│   │   │   ├── SettlementRecord.swift
│   │   │   ├── Site.swift
│   │   │   ├── Supplier.swift
│   │   │   └── User.swift
│   │   ├── ViewControllers/
│   │   │   ├── Analytics/
│   │   │   ├── Auth/
│   │   │   ├── ClockIn/
│   │   │   ├── Procurement/
│   │   │   ├── Settings/
│   │   │   └── Training/
│   │   ├── ViewModels/
│   │   │   ├── Analytics/
│   │   │   ├── Auth/
│   │   │   ├── ClockIn/
│   │   │   ├── Procurement/
│   │   │   ├── Settings/
│   │   │   └── Training/
│   │   ├── Components/
│   │   │   └── StepUpAlertController.swift
│   │   └── Resources/
│   │       └── Info.plist
│   ├── MeridianOpsTests/
│   │   └── ServiceTests.swift
│   └── MeridianOps.xcodeproj/
├── server/                           # Companion dev server
│   ├── src/
│   ├── Dockerfile
│   └── package.json
├── ui/                               # React admin web UI
│   ├── src/
│   └── package.json
├── docker-compose.yml
├── run_tests.sh
└── README.md
```

## Prerequisites

**For the iOS app:**
- Xcode 15 or later
- iOS 16+ device or simulator

**For the companion Docker server:**
- Docker 24 or later
- Docker Compose v2 (`docker compose` subcommand, not the standalone `docker-compose`)

## Running the Application

### A. iOS App

1. Open `ios/MeridianOps.xcodeproj` in Xcode 15+.
2. Xcode will automatically resolve the Swift Package Manager dependencies (RealmSwift, RxSwift).
3. Select a target simulator or connected device running iOS 16+.
4. Press **Cmd+R** to build and run.

On first launch the app will prompt you to create an admin account and configure your encryption key. All subsequent data is stored in an encrypted Realm database on-device.

#### iOS Verification Flow

Use this flow to confirm the iOS app is working end-to-end on a simulator/device:

1. Launch the app and create the first admin account.
2. Sign in with the account you just created.
3. Open **Attendance** and submit a clock-in entry.
4. Open **Dashboard** and confirm the new clock-in is visible.
5. Open **Audit** and confirm a new audit entry exists for the action.

### B. Companion Dev Server & Admin UI

> **WARNING:** This server is NOT for production deployment of the iOS app. It is a development and administration companion tool only. The iOS app does not require this server to function — it operates fully offline. Do not expose this server to end users or rely on it as a production backend.

```bash
docker-compose up --build
```

This starts two services:
- **API server** on **http://localhost:3001**
- **Admin web UI** on **http://localhost:3002**

To verify the server is running:

```bash
curl http://localhost:3001/health
```

To verify the web UI is running, open **http://localhost:3002** in a browser. You should see the MeridianOps Admin page with Health, Login, and Dashboard tabs.

To stop all services:

```bash
docker-compose down
```

## Testing

Make the test runner executable (first time only):

```bash
chmod +x run_tests.sh
```

Run the full test suite:

```bash
./run_tests.sh
```

The script builds the Docker image, starts the companion server, waits for it to report healthy, then executes the server-side test suite inside the container (`npm test`). Containers are automatically torn down after the run completes, regardless of pass/fail outcome.

iOS unit tests (including `AuthServiceTests`) can be run directly from Xcode via **Cmd+U** or through the Test navigator.

## Demo Credentials

### Companion Dev Server (role-complete)

Use the following demo credentials for API/Admin UI testing:

| Role       | Username    | Password                          | Provisioning |
|------------|-------------|-----------------------------------|--------------|
| `admin`    | `admin`     | `Admin@12345!`   | Seeded in dev/test only — change via ADMIN_INITIAL_PASSWORD env var before any non-local deployment. Never use this in production. |
| `manager`  | `manager1`  | `Manager#1Pass`  | Create via API command below |
| `editor`   | `editor1`   | `Editor#1Pass`   | Create via API command below |
| `employee` | `employee1` | `Employee#1Pass` | Create via API command below |
| `viewer`   | `viewer1`   | `Viewer#1Pass`   | Create via API command below |

Create the non-seeded role accounts:

```bash
curl -X POST http://localhost:3001/api/auth/register -H 'Content-Type: application/json' -d '{"username":"manager1","password":"Manager#1Pass","role":"manager","securityQuestions":[{"question":"What is your mother'\''s maiden name?","answer":"Smith"},{"question":"What was the name of your first pet?","answer":"Rover"},{"question":"What city were you born in?","answer":"Boston"}]}'
curl -X POST http://localhost:3001/api/auth/register -H 'Content-Type: application/json' -d '{"username":"editor1","password":"Editor#1Pass","role":"editor","securityQuestions":[{"question":"What is your mother'\''s maiden name?","answer":"Smith"},{"question":"What was the name of your first pet?","answer":"Rover"},{"question":"What city were you born in?","answer":"Boston"}]}'
curl -X POST http://localhost:3001/api/auth/register -H 'Content-Type: application/json' -d '{"username":"employee1","password":"Employee#1Pass","role":"employee","securityQuestions":[{"question":"What is your mother'\''s maiden name?","answer":"Smith"},{"question":"What was the name of your first pet?","answer":"Rover"},{"question":"What city were you born in?","answer":"Boston"}]}'
curl -X POST http://localhost:3001/api/auth/register -H 'Content-Type: application/json' -d '{"username":"viewer1","password":"Viewer#1Pass","role":"viewer","securityQuestions":[{"question":"What is your mother'\''s maiden name?","answer":"Smith"},{"question":"What was the name of your first pet?","answer":"Rover"},{"question":"What city were you born in?","answer":"Boston"}]}'
```

See `.env.example` for required environment variables.

### iOS App Authentication

No shared server credentials are used by the iOS app. Authentication data is local to the device and encrypted.

Create credentials on first launch:
- Username: choose any value (example: `ios-admin`)
- Password: choose any value meeting policy (example: `IosAdmin#1Pass`)

These iOS credentials are local to that simulator/device and are not pre-seeded across environments.
