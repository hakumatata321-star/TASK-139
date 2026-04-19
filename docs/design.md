# MeridianOps — High-Level Design Document

## Platform: iOS (iPhone + iPad) | Offline-First | UIKit + Realm + RxSwift

---

## 1. System Context

MeridianOps is a fully offline, on-device application. There are no external servers, cloud APIs, or internet dependencies. All data is stored in an encrypted local Realm database. The only optional network activity is local-network TLS for device-to-device file transfer.

```mermaid
graph TD
    subgraph "iOS Device (Offline)"
        APP[MeridianOps App]
        REALM[(Encrypted Realm DB)]
        KEYCHAIN[(iOS Keychain)]
        FILES[(Local File System)]
        BIOMETRIC[FaceID / TouchID]
    end

    subgraph "Optional - Local Network Only"
        PEER[Peer iOS Device]
    end

    subgraph "External - Read Only"
        FILESAPP[Files App / External Storage]
    end

    APP --> REALM
    APP --> KEYCHAIN
    APP --> FILES
    APP --> BIOMETRIC
    APP <-->|TLS 1.3 - LAN only| PEER
    APP <-->|Import / Export| FILESAPP
```

---

## 2. Architecture Overview

The application follows **MVVM + Coordinator + Repository** architecture with RxSwift as the reactive glue throughout.

```mermaid
graph LR
    subgraph "Presentation"
        VC[ViewController]
        VM[ViewModel]
        CO[Coordinator]
    end

    subgraph "Domain"
        UC[Use Cases / Service Layer]
        DM[Domain Models]
    end

    subgraph "Data"
        REPO[Repository]
        REALM_DS[Realm Data Source]
        FILE_DS[File System Service]
        KC[Keychain Service]
    end

    subgraph "Infrastructure"
        RM[RealmManager]
        CS[CryptoService]
        ALS[AuditLogService]
        BTM[BackgroundTaskManager]
    end

    CO --> VC
    CO --> VM
    VC <-->|RxSwift bindings| VM
    VM --> UC
    UC --> REPO
    REPO --> REALM_DS
    REPO --> FILE_DS
    REALM_DS --> RM
    UC --> KC
    UC --> CS
    UC --> ALS
    UC --> BTM
    RM --> REALM_DS
```

---

## 3. Module Architecture

```mermaid
graph TD
    subgraph "Core Infrastructure"
        RM[RealmManager]
        CS[CryptoService]
        KS[KeychainService]
        BS[BiometricService]
        ALS[AuditLogService]
        BTM[BackgroundTaskManager]
        DFS[DeviceFingerprintService]
        TS[TaggingService]
    end

    subgraph "Feature Modules"
        AUTH[AuthModule]
        TRAIN[TrainingModule]
        CLOCK[ClockInModule]
        PROC[ProcurementModule]
        ANALYTICS[AnalyticsModule]
        IMPORT[ImportExportModule]
        BACKUP[BackupModule]
    end

    AUTH --> KS
    AUTH --> CS
    AUTH --> BS
    AUTH --> ALS
    AUTH --> RM

    TRAIN --> RM
    TRAIN --> ALS
    TRAIN --> TS

    CLOCK --> RM
    CLOCK --> ALS
    CLOCK --> DFS

    PROC --> RM
    PROC --> CS
    PROC --> ALS
    PROC --> BS

    ANALYTICS --> RM
    ANALYTICS --> BTM

    IMPORT --> RM
    IMPORT --> BTM
    IMPORT --> CS

    BACKUP --> CS
    BACKUP --> BTM
    BACKUP --> RM
```

---

## 4. Data Flow: User Authentication

```mermaid
sequenceDiagram
    participant U as User
    participant LVC as LoginViewController
    participant LVM as LoginViewModel
    participant AUTH as AuthService
    participant PH as PasswordHasher
    participant REALM as Realm
    participant KC as Keychain
    participant BIOM as BiometricService
    participant ALS as AuditLogService

    U->>LVC: Enter username + password
    LVC->>LVM: loginTapped input
    LVM->>AUTH: login(username, password)
    AUTH->>REALM: findUser(username)
    REALM-->>AUTH: User object (or nil)
    
    alt User not found
        AUTH-->>LVM: InvalidCredentialsError
        LVM-->>LVC: errorMessage "Invalid credentials"
    else User found
        AUTH->>AUTH: isAccountLocked()?
        alt Locked
            AUTH-->>LVM: AccountLockedError(remaining)
            LVM-->>LVC: lockoutRemaining timer
        else Not locked
            AUTH->>PH: verify(password, against: user.passwordHash)
            alt Wrong password
                AUTH->>REALM: incrementFailedAttempts()
                AUTH->>ALS: log(.loginFailure)
                AUTH-->>LVM: InvalidCredentialsError
            else Correct password
                AUTH->>REALM: resetFailedAttempts()
                AUTH->>KC: checkDeviceFingerprint()
                alt New device
                    AUTH->>BIOM: authenticate(reason: "New device detected")
                    BIOM-->>AUTH: BiometricResult
                end
                AUTH->>ALS: log(.loginSuccess)
                AUTH-->>LVM: Session
                LVM-->>LVC: navigateToMain
            end
        end
    end
```

---

## 5. Data Flow: Course Publishing with Step-Up

```mermaid
sequenceDiagram
    participant ED as Content Editor
    participant CDVC as CourseDetailViewController
    participant CDVM as CourseDetailViewModel
    participant SUV as StepUpValidator
    participant BIOM as BiometricService
    participant KC as Keychain
    participant CREPO as CourseRepository
    participant ALS as AuditLogService

    ED->>CDVC: Tap "Unpublish"
    CDVC->>CDVM: unpublishTapped
    CDVM->>SUV: validate(reason: .courseUnpublish)
    
    SUV->>KC: isCachedTokenValid()?
    alt Token valid (< 2 min old)
        KC-->>SUV: true
        SUV-->>CDVM: .success
    else No valid token
        SUV->>BIOM: authenticate()
        alt Biometric success
            BIOM-->>SUV: .success
            SUV->>KC: cacheToken(TTL: 120s)
            SUV-->>CDVM: .success
        else Biometric fail / cancelled
            SUV->>CDVC: presentPasswordPrompt
            ED->>CDVC: Enter password
            alt Correct password
                SUV->>KC: cacheToken(TTL: 120s)
                SUV-->>CDVM: .success
            else Wrong / timeout
                SUV-->>CDVM: .failure
                CDVM-->>CDVC: show "Action cancelled"
            end
        end
    end
    
    CDVM->>CREPO: updateStatus(courseId, to: .draft, changeNote: required)
    CREPO-->>CDVM: success
    CDVM->>ALS: log(.courseUnpublished, actorId, courseId)
    CDVM-->>CDVC: refresh course detail
```

---

## 6. Data Flow: Clock-In Anti-Fraud

```mermaid
flowchart TD
    A[User taps Check In] --> B{Location permission?}
    B -->|Denied| C[Block with explanation]
    B -->|Granted| D[Collect device location]
    D --> E[GeofenceService.check]
    D --> F[IPValidationService.check]
    D --> G[DeviceFingerprintService.check]
    D --> H[TimeDriftService.check]
    
    E & F & G & H --> I{Count violations}
    
    I -->|0 violations| J[Low Risk]
    I -->|1 violation| K[Medium Risk]
    I -->|2+ violations| L[High Risk]
    
    J --> M[Auto-approved ClockIn]
    K --> N[Logged ClockIn, status: approved]
    L --> O[Warning dialog shown to user]
    O --> P[ClockIn saved, status: pendingReview]
    P --> Q[Appears in Admin review queue]
    
    M & N --> R[AuditLog: ClockInSubmitted]
    Q --> R
```

---

## 7. Data Flow: Import Pipeline

```mermaid
sequenceDiagram
    participant U as Administrator
    participant IVC as ImportViewController
    participant IVAL as ImportValidator
    participant IMP as CSVImporter / XLSXImporter
    participant HS as HashingService
    participant REALM as Realm
    participant EFW as ErrorFileWriter
    participant BTM as BGProcessingTask

    U->>IVC: Select file from Files app
    IVC->>IVAL: validate(file, entityType)
    IVAL-->>IVC: .valid(rowCount) or .invalid(errors)
    
    IVC->>U: Show preview (row count, column check)
    U->>IVC: Tap "Start Import"
    
    IVC->>BTM: schedule(importTask)
    BTM->>IMP: importFile(url, entityType, progressHandler)
    
    loop For each batch of 500 rows
        IMP->>IMP: Parse rows
        loop For each row
            IMP->>HS: recordFingerprint(row)
            IMP->>REALM: find(fingerprint)
            alt Duplicate
                IMP->>IMP: skip, log as skipped
            else New record
                IMP->>IMP: validate row fields
                alt Valid
                    IMP->>IMP: accumulate in batch
                else Invalid
                    IMP->>IMP: accumulate in error list
                end
            end
        end
        IMP->>REALM: write(batch) [atomic transaction]
        IMP-->>IVC: progressHandler(0.0..1.0)
    end
    
    IMP->>EFW: write(failedRows)
    EFW-->>IMP: errorFileURL
    IMP-->>IVC: ImportResult(imported, skipped, failed, errorFileURL)
    IVC-->>U: Show results summary
```

---

## 8. Component Interaction Diagram

```mermaid
graph TD
    subgraph "UI Layer"
        SplashVC
        LoginVC
        MainTabBar["TabBar / SplitView"]
        CourseListVC
        CourseDetailVC
        ClockInVC
        SupplierVC
        POVC[PurchaseOrderVC]
        DashboardVC
        SettingsVC
        AuditLogVC
    end

    subgraph "ViewModel Layer"
        AuthVM[Auth ViewModels]
        CourseVM[Course ViewModels]
        ClockInVM[ClockIn ViewModels]
        ProcVM[Procurement ViewModels]
        AnalyticsVM[Analytics ViewModels]
        SettingsVM[Settings ViewModels]
    end

    subgraph "Service Layer"
        AuthSvc[AuthService]
        StepUp[StepUpValidator]
        GeoSvc[GeofenceService]
        IPSvc[IPValidationService]
        DriftSvc[TimeDriftService]
        FPSvc[DeviceFingerprintService]
        AuditSvc[AuditLogService]
        CryptoSvc[CryptoService]
        ImportSvc[ImportService]
        ExportSvc[ExportService]
        BackupSvc[BackupService]
        AnalyticsSvc[AnalyticsEventService]
        SettleSvc[SettlementService]
    end

    subgraph "Repository Layer"
        UserRepo[UserRepository]
        CourseRepo[CourseRepository]
        ClockRepo[ClockInRepository]
        SupplierRepo[SupplierRepository]
        PORepo[PurchaseOrderRepository]
        AnalyticsRepo[AnalyticsEventRepository]
    end

    subgraph "Infrastructure"
        RealmMgr[RealmManager]
        KCSvc[KeychainService]
        BiomSvc[BiometricService]
        BGMgr[BackgroundTaskManager]
        FileSvc[FileManagerService]
    end

    LoginVC --> AuthVM --> AuthSvc --> UserRepo --> RealmMgr
    AuthSvc --> KCSvc
    AuthSvc --> AuditSvc

    CourseDetailVC --> CourseVM --> StepUp
    CourseVM --> CourseRepo --> RealmMgr
    CourseVM --> AuditSvc

    ClockInVC --> ClockInVM --> GeoSvc
    ClockInVM --> IPSvc
    ClockInVM --> DriftSvc
    ClockInVM --> FPSvc
    ClockInVM --> ClockRepo --> RealmMgr
    ClockInVM --> AuditSvc

    SupplierVC --> ProcVM --> CryptoSvc
    ProcVM --> SupplierRepo --> RealmMgr
    ProcVM --> StepUp
    ProcVM --> AuditSvc

    DashboardVC --> AnalyticsVM --> AnalyticsSvc --> AnalyticsRepo --> RealmMgr
    AnalyticsVM --> ExportSvc --> BGMgr

    StepUp --> BiomSvc
    StepUp --> KCSvc
```

---

## 9. Encryption Architecture

```mermaid
graph TD
    subgraph "Realm Database Layer"
        REALM_FILE[Realm .realm file]
        REALM_KEY[64-byte encryption key]
    end

    subgraph "Field-Level Encryption"
        SUPPLIER_EMAIL[supplier.emailEncrypted]
        SUPPLIER_PHONE[supplier.phoneEncrypted]
        SUPPLIER_BANK[supplier.bankInfoEncrypted]
        AES_KEY[Per-field AES-256-GCM key]
    end

    subgraph "iOS Keychain"
        KC_REALM[Realm key - kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        KC_FIELD[Field keys - per identifier]
        KC_FP[Device fingerprint]
        KC_STEPUP[Step-up token + TTL]
        KC_CERT[TLS certificate - local network]
    end

    subgraph "Password Storage"
        BCRYPT[bcrypt hash - cost 12]
    end

    subgraph "Backup"
        BACKUP_FILE[Encrypted .backup bundle]
        PBKDF2[PBKDF2-SHA256 - 100k iterations]
        AES_GCM[AES-256-GCM encryption]
    end

    REALM_KEY -->|stored in| KC_REALM
    REALM_KEY -->|encrypts| REALM_FILE
    
    AES_KEY -->|stored in| KC_FIELD
    AES_KEY -->|encrypts| SUPPLIER_EMAIL
    AES_KEY -->|encrypts| SUPPLIER_PHONE
    AES_KEY -->|encrypts| SUPPLIER_BANK
    
    PBKDF2 -->|derives key for| AES_GCM
    AES_GCM -->|encrypts| BACKUP_FILE
```

---

## 10. Background Task Schedule

```mermaid
gantt
    title Background Task Execution Schedule
    dateFormat  HH:mm
    axisFormat  %H:%M

    section Daily Tasks
    Temp File Cleanup (>14 days)    :active, cleanup, 02:00, 1h
    Scheduled Backup                :backup, 03:00, 2h

    section Weekly Tasks
    Audit Log Pruning (>365 days)   :audit, 04:00, 1h
    Retention Class Purge           :retain, 05:00, 2h

    section On-Demand Tasks
    Report Generation               :report, 00:00, 30m
    Large Import Processing         :import, 00:00, 60m
```

---

## 11. iPad Split View Layout

```
┌─────────────────────────────────────────────────────────────┐
│  Status Bar                                                  │
├───────────────┬─────────────────────────────────────────────┤
│ Navigation    │  Navigation Bar (Detail)              [Edit] │
│ Bar           ├─────────────────────────────────────────────┤
├───────────────┤                                             │
│               │  Course Title                               │
│ [Training]    │  ─────────────────────────────────────────  │
│   Courses     │  Author: Jane Smith  |  Status: Published   │
│   My Courses  │                                             │
│               │  Chapter 1: Introduction                    │
│ [Clock-In]    │    📄 Overview.pdf                          │
│               │    🎥 Intro Video.mp4                       │
│ [Procurement] │                                             │
│   Suppliers   │  Chapter 2: Core Concepts                   │
│   Orders      │    📄 Concepts.docx                         │
│   Reports     │    🔗 Reference URL                         │
│               │                                             │
│ [Analytics]   │  ─────────────────────────────────────────  │
│               │  [Unpublish]  [Archive]  [Share]            │
│ [Settings]    │                                             │
│               │                                             │
└───────────────┴─────────────────────────────────────────────┘
  Primary Col       Secondary Column (Detail)
  (280-320pt)       (remaining width)
```

---

## 12. Security Event Chain (Tamper-Evident Audit Log)

```mermaid
graph LR
    E0["Entry 0<br/>hash: H0 = SHA256('' + fields0)"]
    E1["Entry 1<br/>hash: H1 = SHA256(H0 + fields1)"]
    E2["Entry 2<br/>hash: H2 = SHA256(H1 + fields2)"]
    E3["Entry 3<br/>hash: H3 = SHA256(H2 + fields3)"]
    EN["Entry N<br/>hash: HN = SHA256(H(N-1) + fieldsN)"]

    E0 --> E1 --> E2 --> E3 --> EN

    TAMPER["⚠️ If Entry 2 modified:<br/>H2 becomes H2'<br/>H3 recomputed = SHA256(H2' + fields3) ≠ stored H3<br/>Tamper detected at Entry 3"]

    E2 -.->|"modified"| TAMPER
```

---

## 13. Coordinator Navigation Tree

```mermaid
graph TD
    APP[AppCoordinator]
    
    APP -->|"not authenticated"| AUTH[AuthCoordinator]
    AUTH --> LOGIN[LoginViewController]
    AUTH --> REGISTER[RegisterViewController]
    AUTH --> SECQ[SecurityQuestionSetupVC]
    AUTH --> FORGOT[ForgotPasswordViewController]
    
    APP -->|"authenticated"| MAIN[MainCoordinator]
    
    MAIN --> TRAINING[TrainingCoordinator]
    TRAINING --> CLIST[CourseListVC]
    TRAINING --> CDETAIL[CourseDetailVC]
    TRAINING --> CEDIT[CourseEditorVC]
    TRAINING --> CVER[VersionHistoryVC]
    TRAINING --> CPDF[PDFViewerVC]
    TRAINING --> CVID[VideoPlayerVC]
    
    MAIN --> CLOCKIN[ClockInCoordinator]
    CLOCKIN --> CIVC[ClockInVC]
    CLOCKIN --> CIHIST[ClockInHistoryVC]
    CLOCKIN --> CIREVIEW[ClockInReviewVC - Admin]
    
    MAIN --> PROC[ProcurementCoordinator]
    PROC --> SUPLIST[SupplierListVC]
    PROC --> SUPDETAIL[SupplierDetailVC]
    PROC --> PLANLIST[PurchasingPlanListVC]
    PROC --> POLIST[PurchaseOrderListVC]
    PROC --> PODETAIL[PurchaseOrderDetailVC]
    PROC --> RECV[ReceivingVC]
    PROC --> RETLIST[ReturnListVC]
    PROC --> APVC[APReportVC]
    
    MAIN --> ANALYTICS[AnalyticsCoordinator]
    ANALYTICS --> DASH[DashboardVC]
    
    MAIN --> SETTINGS[SettingsCoordinator - Admin]
    SETTINGS --> USERMGMT[UserManagementVC]
    SETTINGS --> SITES[SiteGeofenceVC]
    SETTINGS --> IPLIST[IPAllowlistVC]
    SETTINGS --> TAGS[TagDefinitionVC]
    SETTINGS --> BACKUPVC[BackupRestoreVC]
    SETTINGS --> AUDITVC[AuditLogVC]
    SETTINGS --> IMPORTVC[ImportVC]
    SETTINGS --> EXPORTVC[ExportVC]
```

---

## 14. Performance Budget

| Operation | Target | Mechanism |
|---|---|---|
| Cold start | < 1.5s (iPhone 11) | Lazy ViewModel init, deferred Realm subscription |
| Realm query (indexed) | < 50ms | Proper indexing strategy (see DB chunk) |
| Import 50,000 rows | < 60s | BGProcessingTask, batched writes of 500 |
| Report generation | < 10s | BGProcessingTask, Realm result freeze |
| GDPR data deletion | < 30s | Batch delete + concurrent file purge |
| Media cache | ≤ 50 MB | NSCache with totalCostLimit |
| Memory warning response | < 0.5s | Pre-registered UIApplication.didReceiveMemoryWarningNotification observer |
