# Delivery Acceptance & Project Architecture Audit — w2t139 (MeridianOps)

**Review date:** 2026-04-19  
**Scope root:** `w2t139` (all evidence paths below are under this directory unless noted)  
**Method:** Static analysis only. No build, no tests executed, no Docker, no simulators.

---

## 1. Verdict

**Partial Pass** (with **Fail**-level gaps on **Prompt-mandated security and authorization** for the iOS deliverable).

**Rationale (static, evidence-based):** The tree contains a substantial **UIKit + Realm + RxSwift** iOS app with training, clock-in, procurement, and analytics modules, plus a **Node/Express + React** “companion” stack and Jest API tests. However, **step-up re-authentication is not wired into any user flow**, **new-device step-up is not implemented in the iOS login path**, and **course publish/archive actions on iOS are not consistently protected by the same object-level rules as “edit”** (see Section 5 and Issues). **REQUIREMENTS.md** and parts of **README** over-claim features and test coverage relative to the actual project files. A full **Pass** is not supportable from the files reviewed.

---

## 2. Scope and Static Verification Boundary

**Reviewed (sampling + requirement-driven deep reads):**

- `metadata.json`, `repo/README.md`, `repo/REQUIREMENTS.md`, `repo/REMEDIATION.md` (if present; not required for conclusion)
- `repo/docker-compose.yml`, `repo/.env.example`, `repo/run_tests.sh`
- iOS: `repo/ios/MeridianOps.xcodeproj/project.pbxproj`, `AppDelegate.swift`, `Coordinators/*`, `Services/AuthService.swift`, `Services/StepUpValidator.swift`, `Infrastructure/TimeDriftService.swift`, `Infrastructure/RealmManager.swift`, `Infrastructure/AuditLogService.swift`, `Repositories/CourseRepository.swift`, `ViewModels/Training/CourseDetailViewModel.swift`, `ViewControllers/Procurement/SupplierDetailViewController.swift`, `Coordinators/ProcurementCoordinator.swift`, `Services/ImportValidator.swift`, `Services/CSVImporter.swift`, `Components/StepUpAlertController.swift`, `Models/AuthModels.swift`, `Models/AuditEntry.swift`, and selected other models
- iOS tests: `repo/ios/MeridianOpsTests/AuthServiceTests.swift`, `ServiceTests.swift` (full file for performance / import tests)
- Server: `repo/server/src/middleware/auth.ts`, `repo/server/src/routes/courses.ts` (prefix), `repo/server/package.json`, `repo/server/tests/auth.test.ts` (prefix)
- **Grep** for: `UISplitViewController`, `requireStepUp(`, `StepUpValidator`, `recordTrustedSync`, `node_modules` (excluded from content review)

**Not reviewed (or only directory-level awareness):** `repo/ui/*` (full component review), all `ViewController` layout code line-by-line, `node_modules/`, `repo/ios/build/`, full `server/src` and all Jest tests end-to-end, `sessions/`, other `.tmp` reports.

**Intentionally not executed:** `xcodebuild`, `npm test`, `docker compose`, app launch, UI interaction, network calls.

**Must be marked “Cannot Confirm Statistically / Manual Verification Required” unless later proven at runtime:** frame rates, cold start &lt; 1.5s, actual **50 MB** in-process media cache behavior, background task execution on device, Excel/CSV export binary correctness, and all **companion** server routes’ behavior under load.

---

## 3. Repository / Requirement Mapping Summary

**Prompt (condensed):** Offline-first **iPhone/iPad** MeridianOps: local auth (10+ char password with digit+symbol, optional biometrics, 3 security Q / 2 correct), **RBAC** and **object-level** course rules, **step-up** (2 minutes) for credit limit, returns/refunds, **course unpublish**; training (courses, chapters, mixed resources, versions, release by role/OU, iPad **Split View**); clock-in (geofence 500–1000 ft, IP allowlist, device fingerprint, time drift &gt;2 min, risk + manager review); procurement (suppliers, plans, POs, receiving, returns, AP/recon, Net 15/30/45, default $25k credit); analytics + local export; **Realm encrypted**, **unified tags** on records, import/export (CSV/XLSX/**PDF**, 50k rows, fingerprint idempotency), LWW + change notes, retry, **TLS** for optional local transfer, **Keychain** field encryption, **365-day** tamper-evident audit, lockout 10/15m, new-device step-up, performance and file cleanup targets, **BackgroundTasks** for heavy work, backup/DR, GDPR delete &lt;30s.

**What the repository actually is (static):**

- **Primary iOS app** under `repo/ios/MeridianOps/` using UIKit coordinators, Realm, RxSwift patterns; local services and repositories.
- **`repo/server/`** Express + SQLite + JWT auth + Jest/Supertest tests — described in README as **dev/admin companion**, **not** required for iOS production operation (`repo/README.md:4–7`, `repo/README.md:112–114`).
- **`repo/ui/`** Vite/React admin UI — same companion framing (`repo/README.md:12–14`).
- **`repo/REQUIREMENTS.md`** is a long traceability matrix claiming file-level and test mapping — several entries do **not** match the code actually present (see Issues).

---

## 4. Section-by-section Review

### Hard Gates

#### 1.1 Documentation and static verifiability

- **Conclusion:** **Partial Pass**
- **Rationale:** README documents iOS open/build steps, Docker URL/ports, and `run_tests.sh` (`repo/README.md:91–154`). `run_tests.sh` is **macOS-only** and **requires Docker** (`repo/run_tests.sh:7–48`), so a reviewer on Linux/Windows cannot use the documented one-command suite without substitution—**Cannot Confirm Statistically** that scripts succeed here. Project tree in README is **out of date** (lists `SettlementViewController`, `SettlementViewModel`, etc. under `MeridianOps/` — not found in current `MeridianOps/` Swift tree; compare `repo/README.md:45–58` vs actual `glob` under `repo/ios/MeridianOps`). `REQUIREMENTS.md` asserts XCUITest and iPad Split View implementations that **do not appear in the iOS target** (no `MeridianOpsUITests`, no `UISplitViewController` usage — grep result empty under `MeridianOps/`).
- **Evidence:** `repo/README.md:91–154`, `repo/run_tests.sh:7–48`, `repo/README.md:18–58`, `repo/REQUIREMENTS.md:114–118` (claims `UISplitViewController` / XCUITest).

#### 1.2 Material deviation from Prompt

- **Conclusion:** **Partial Pass**
- **Rationale:** The **iOS** codebase addresses the **same business domains** (training, clock-in, procurement, audit) as the Prompt. However: (a) **companion** web + API is a second product surface not specified in the Prompt (README presents it as non-production; still a **scope** and **review** expansion). (b) Several **explicit** Prompt items are **missing or only partially reflected** in iOS code: no `UISplitViewController` implementation; **no “unpublish”** path (only `StepUpReason.courseUnpublish` enum case in `StepUpValidator.swift:7–12`, no repository/API); **PDF** bulk import not in `ImportValidator` format switch (`repo/ios/MeridianOps/Services/ImportValidator.swift:72–79`); **step-up** and **new-device** flows incomplete (see Issues).  
- **Evidence:** `repo/README.md:1–7`, `repo/ios/MeridianOps/Coordinators/AppCoordinator.swift:64–118` (tab-based app, no split view), `repo/ios/MeridianOps/Services/ImportValidator.swift:72–79`, `repo/ios/MeridianOps/Services/StepUpValidator.swift:7–12`.

### Delivery Completeness

#### 2.1 Core functional requirements vs Prompt

- **Conclusion:** **Partial Pass** (multiple **High** gaps)
- **Rationale:** Many building blocks exist (Realm models for courses/suppliers/clock-ins, repositories, coordinators, import validator, encrypted Realm config in `RealmManager.swift`). Gaps vs explicit Prompt requirements include: **step-up for critical actions** not integrated in calling code; **new-device** detection/step-up absent in `AuthService.login` (`repo/ios/MeridianOps/Services/AuthService.swift:163–226` stores fingerprint on user but **does not** gate or branch on prior devices); **course unpublish** not implemented; **iPad Split View** not present; **PDF** in bulk import unsupported; **TLS local transfer** not evidenced in iOS code (not searched exhaustively—**Cannot Confirm** for absence of all networking). **Tagging on all domains:** `AuditEntry` has **no** `tagSite`/`tagDepartment`/`tagConfidentiality`/`tagRetentionClass` fields (`repo/ios/MeridianOps/Models/AuditEntry.swift:4–15`), unlike `User`, `Course`, etc. (`grep` tag fields).
- **Evidence:** `repo/ios/MeridianOps/Services/AuthService.swift:163–226`, `repo/ios/MeridianOps/Models/AuditEntry.swift:4–15`, `repo/ios/MeridianOps/Services/ImportValidator.swift:72–79`.

#### 2.2 End-to-end deliverable vs fragment

- **Conclusion:** **Pass** (for “not a single file”), **Partial Pass** (for mocks / shortcuts)
- **Rationale:** The iOS target has **many** Swift files, coordinators, view models, and repositories — not a fragment. **However:** `BackgroundTaskManager.handleBackup` writes a **minimal** `BackupManifest` into Realm rather than demonstrating a full encrypted bundle export path in that handler (`repo/ios/MeridianOps/Infrastructure/BackgroundTaskManager.swift:73–89`) — looks like **placeholder / thin** behavior for that path (runtime completeness **Cannot Confirm**). Duplicate `Services/AuditLogService.swift` on disk is **not** in the Xcode group (`project.pbxproj` lists only `Infrastructure/AuditLogService.swift`) — orphan file risk for maintainers.
- **Evidence:** `repo/ios/MeridianOps/Infrastructure/BackgroundTaskManager.swift:73–89`, `repo/ios/MeridianOps.xcodeproj/project.pbxproj` (Infrastructure group includes `AuditLogService.swift` at `296–314`; Services group does not list a second `AuditLogService` at `316–334`).

### Engineering and Architecture Quality

#### 3.1 Structure and module decomposition

- **Conclusion:** **Pass**
- **Rationale:** Clear separation into Coordinators, ViewModels, Repositories, Services, Infrastructure, Models; appropriate for the described scale.
- **Evidence:** `repo/ios/MeridianOps/` directory layout (see glob listing in review notes).

#### 3.2 Maintainability and extensibility

- **Conclusion:** **Partial Pass**
- **Rationale:** Layering is reasonable. **Tight coupling** risks: authorization is **not always enforced at repository** boundaries for course transitions (see Issues). **Documentation drift** (`REQUIREMENTS.md` vs code) hurts maintainability.
- **Evidence:** `repo/ios/MeridianOps/Repositories/CourseRepository.swift:165–211`, `repo/REQUIREMENTS.md:114–118`.

### Engineering Details and Professionalism

#### 4.1 Errors, logging, validation, APIs

- **Conclusion:** **Partial Pass**
- **Rationale:** Typed errors (`AuthError`, repository errors), validation helpers (`validatePasswordComplexity`), and structured audit logging exist. **Password rules diverge:** `PasswordRule.allRules` uses **≥8** characters (`repo/ios/MeridianOps/Models/AuthModels.swift:26–28`) while `AuthService.validatePasswordComplexity` requires **≥10** (`repo/ios/MeridianOps/Services/AuthService.swift:244–246`). Registration UI uses `PasswordRule` for enabling the button (`repo/ios/MeridianOps/ViewModels/Auth/RegisterViewModel.swift:41–72`) — users can think they meet rules while server-side registration still rejects (handled by error path, but **weak UX consistency**). **Step-up password path** documents itself as non-production UI (`repo/ios/MeridianOps/Services/StepUpValidator.swift:138–140`).
- **Evidence:** `repo/ios/MeridianOps/Models/AuthModels.swift:26–34`, `repo/ios/MeridianOps/Services/AuthService.swift:244–256`, `repo/ios/MeridianOps/Services/StepUpValidator.swift:138–140`.

#### 4.2 Product-like vs demo

- **Conclusion:** **Partial Pass**
- **Rationale:** Substantial UI and domain code. **Demo-like** elements: **hardcoded seeded admin** in `AppDelegate` (`repo/ios/MeridianOps/AppDelegate.swift:23–36`), companion server demo credentials in README (`repo/README.md:156–177`). README warns not to use companion in production — acceptable if reviewers treat companion as dev-only; still affects “product-only” impression.

### Prompt Understanding and Requirement Fit

#### 5.1 Business goal and constraints

- **Conclusion:** **Partial Pass**
- **Rationale:** Core offline/local-first direction matches README’s claims for the iOS app (`repo/README.md:4–7`). **Security-sensitive Prompt items** (step-up, new-device, strict object-level rules for course lifecycle) are **not fully realized** in code paths reviewed—see Issues.

### Aesthetics (frontend / mobile UI)

#### 6.1 Visual and interaction design

- **Conclusion:** **Cannot Confirm Statistically**
- **Rationale:** Static review of Swift UI construction (stack views, system colors, accessibility labels in places such as `CourseListViewController.swift:46–52`) suggests intentional layout, but **without running the app**, hierarchy, spacing consistency, and asset correctness **cannot** be validated. No screenshot or snapshot artifacts were reviewed.

---

## 5. Issues / Suggestions (Severity-Rated)

### Blocker

1. **Course publish/archive lack authorization enforcement (object-level bypass risk)**  
   - **Conclusion:** `CourseRepository.publish` and `archive` **do not** check `canEdit`/author/admin before mutating (`repo/ios/MeridianOps/Repositories/CourseRepository.swift:165–211`). `CourseDetailViewModel` binds **publish** and **archive** without the same `canEdit` gate used for **edit** (`repo/ios/MeridianOps/ViewModels/Training/CourseDetailViewModel.swift:83–133` vs `54–59`, `135–142`). A **Content Editor** can see another author’s course in the same OU (`repo/ios/MeridianOps/Repositories/CourseRepository.swift:112–115`) and may **publish/archive** it—contradicting Prompt (“only the author or an Administrator” for sensitive course actions).  
   - **Evidence:** `repo/ios/MeridianOps/Repositories/CourseRepository.swift:165–211`, `repo/ios/MeridianOps/Repositories/CourseRepository.swift:112–115`, `repo/ios/MeridianOps/ViewModels/Training/CourseDetailViewModel.swift:83–133`  
   - **Impact:** **Privilege escalation / unauthorized lifecycle changes** on shared OU content.  
   - **Minimum fix:** Enforce `canEdit` (or dedicated `canPublish`/`canArchive` including admin override) in **repository** methods and bind UI actions only when permitted.

### High

2. **Step-up authentication not connected to real flows**  
   - **Conclusion:** `StepUpValidator.validate` exists (`repo/ios/MeridianOps/Services/StepUpValidator.swift:61–111`) and `UIViewController.requireStepUp` exists (`repo/ios/MeridianOps/Components/StepUpAlertController.swift:222–236`), but **`requireStepUp(` is never called** outside its definition (grep only hit: same file). **Supplier credit limit “Change”** button resolves to `onChangeLimitTapped` (`repo/ios/MeridianOps/ViewControllers/Procurement/SupplierDetailViewController.swift:525–527`) which is **never assigned** from `ProcurementCoordinator.showSupplierDetail` (`repo/ios/MeridianOps/Coordinators/ProcurementCoordinator.swift:49–59`). Prompt-mandated step-up for credit limits / returns / unpublish **cannot be satisfied** by current wiring.  
   - **Evidence:** `repo/ios/MeridianOps/Components/StepUpAlertController.swift:222–236`, `repo/ios/MeridianOps/Coordinators/ProcurementCoordinator.swift:49–59`, `repo/ios/MeridianOps/ViewControllers/Procurement/SupplierDetailViewController.swift:525–527`

3. **New-device login detection / step-up not implemented on iOS**  
   - **Conclusion:** `login` accepts `deviceFingerprint` and writes it to user/session (`repo/ios/MeridianOps/Services/AuthService.swift:199–214`) but performs **no comparison** against prior fingerprints or sessions to trigger step-up. **Cannot match** Prompt requirement for new-device verification on iOS.  
   - **Evidence:** `repo/ios/MeridianOps/Services/AuthService.swift:163–226`

4. **`AuthService.register(request:)` maps security question fields incorrectly / fragile numeric IDs**  
   - **Conclusion:** Registration Rx path maps `questionText` from `questionId` string and uses `Int($0.questionId) ?? 0` (`repo/ios/MeridianOps/Services/AuthService.swift:141–149`). Non-numeric `questionId` values become **0** for all questions—data integrity risk. `RegisterViewModel` uses this path (`repo/ios/MeridianOps/ViewModels/Auth/RegisterViewModel.swift:120–127`).  
   - **Evidence:** `repo/ios/MeridianOps/Services/AuthService.swift:138–149`, `repo/ios/MeridianOps/ViewModels/Auth/RegisterViewModel.swift:120–127`

5. **`REQUIREMENTS.md` materially overstates implementation and iOS test coverage**  
   - **Conclusion:** Examples: claims `UISplitViewController` and XCUITest (`repo/REQUIREMENTS.md:114–118`) — **no** `UISplitViewController` in app sources (grep), **no** UITest target under `repo/ios`. Claims iOS tests for lockout/biometric/step-up that **do not** appear in `AuthServiceTests.swift` (file is mostly hashing/crypto/geo/IP tests — `repo/ios/MeridianOpsTests/AuthServiceTests.swift:1–130`). This **breaks static verifiability** for reviewers relying on that document.  
   - **Evidence:** `repo/REQUIREMENTS.md:114–118`, `repo/REQUIREMENTS.md:41–42`, `repo/ios/MeridianOpsTests/AuthServiceTests.swift:1–130`

6. **Known default admin credentials seeded on first launch**  
   - **Conclusion:** `AppDelegate` registers `admin` / `Admin@12345!` when no users exist (`repo/ios/MeridianOps/AppDelegate.swift:23–36`), overlapping README companion demo password narrative (`repo/README.md:164–165`). Prompt expects **local** registration—not necessarily a discoverable default admin on every install. **Suspected Risk** for unauthorized access on shared devices / forensic inspection; severity depends on deployment—flagged **High** for enterprise scenarios.  
   - **Evidence:** `repo/ios/MeridianOps/AppDelegate.swift:23–36`

### Medium

7. **Time drift / “trusted sync” not integrated**  
   - **Conclusion:** `TimeDriftService` returns **no drift** until `recordTrustedSync` is called (`repo/ios/MeridianOps/Infrastructure/TimeDriftService.swift:30–37`), but **no production call sites** found—only the service defines `recordTrustedSync` (`grep` under `MeridianOps/`). Prompt’s anti-fraud time comparison vs last trusted sync is **not realized** in wired code.  
   - **Evidence:** `repo/ios/MeridianOps/Infrastructure/TimeDriftService.swift:30–37`, grep scope `MeridianOps/` for `recordTrustedSync`

8. **Bulk import: PDF not supported**  
   - **Conclusion:** `ImportValidator` accepts `.csv` / `.xlsx` only (`repo/ios/MeridianOps/Services/ImportValidator.swift:72–79`). Prompt explicitly includes **PDF** intake.  
   - **Evidence:** `repo/ios/MeridianOps/Services/ImportValidator.swift:72–79`

9. **Unified tagging framework incomplete for audit records**  
   - **Conclusion:** `AuditEntry` lacks tag fields present on other domain objects (`repo/ios/MeridianOps/Models/AuditEntry.swift:4–15`). Prompt requires standardized tags on **audit events** among others.  
   - **Evidence:** `repo/ios/MeridianOps/Models/AuditEntry.swift:4–15`, compare `repo/ios/MeridianOps/Models/User.swift:29–30` (tags)

10. **GDPR delete / audit chain semantics**  
    - **Conclusion:** `DataDeletionService` mutates audit `actorId`/`targetId` in place and **explicitly does not recompute chain hashes** (`repo/ios/MeridianOps/Services/DataDeletionService.swift:94–105`), which **breaks** the prior `verifyChainIntegrity` algorithm that recomputes from stored fields (`repo/ios/MeridianOps/Infrastructure/AuditLogService.swift:52–72`). Prompt asks for tamper-evident auditing; GDPR is also required—this needs a **designed** approach (append compensating audit event, or hash chain variant).  
    - **Evidence:** `repo/ios/MeridianOps/Services/DataDeletionService.swift:94–105`, `repo/ios/MeridianOps/Infrastructure/AuditLogService.swift:52–72`

11. **Performance tests misnamed / proxy**  
    - **Conclusion:** `testMemoryCacheCapIs50MB` asserts `ImportValidator.maxFileSize`, not an in-memory media cache (`repo/ios/MeridianOpsTests/ServiceTests.swift:759–764`). Prompt’s 50 MB **cache** requirement is **not statically demonstrated** here.  
    - **Evidence:** `repo/ios/MeridianOpsTests/ServiceTests.swift:759–764`

12. **README project tree outdated**  
    - **Conclusion:** Misdocuments modules (e.g. Settlement\* vs Procurement/Training\*). Harms onboarding and audit traceability (Hard Gate 1.1).  
    - **Evidence:** `repo/README.md:45–58` vs actual Swift tree under `repo/ios/MeridianOps/`

### Low

13. **Orphan Swift file `Services/AuditLogService.swift`**  
    - **Conclusion:** Not referenced in `project.pbxproj` Services group (`316–334` lists services without `AuditLogService`). Risk of confusion / duplicate definitions if accidentally added later.  
    - **Evidence:** `repo/ios/MeridianOps.xcodeproj/project.pbxproj:316–334`, file exists at `repo/ios/MeridianOps/Services/AuditLogService.swift` (duplicate class name — currently excluded from target).

---

## 6. Security Review Summary

| Area | Conclusion | Evidence / reasoning |
|------|------------|----------------------|
| **Authentication entry points (iOS)** | **Partial Pass** | Local `login` / `register` in `AuthService` (`repo/ios/MeridianOps/Services/AuthService.swift:85–227`); biometric session restore (`repo/ios/MeridianOps/Services/AuthService.swift:357–390`). Password policy enforced at 10+ with digit/symbol (`repo/ios/MeridianOps/Services/AuthService.swift:244–256`). |
| **Route-level authorization (iOS)** | **Cannot Confirm Statistically** | No HTTP routes; app uses in-process calls. Tab/navigation exposure is UI-level—**manual** review needed for every screen. |
| **Object-level authorization (iOS)** | **Fail** | **Course publish/archive** issue (Issue 1). `canEdit` exists (`repo/ios/MeridianOps/Repositories/CourseRepository.swift:215–220`) but **not** used for publish/archive repository methods. |
| **Function-level authorization** | **Partial Pass** | Some checks in repositories (e.g. `canCreatePO` exists in supplier repo per earlier grep); **critical** financial/course actions lack step-up wiring (Issue 2). |
| **Tenant / user isolation** | **Cannot Confirm Statistically** | Single-tenant offline DB; isolation is “one device.” No static proof of cross-user data leak without runtime tests. |
| **Admin / internal / debug protection** | **Partial Pass** | **Companion** API uses JWT + role middleware (`repo/server/src/middleware/auth.ts:30–126`). **Risk:** dev companion not part of Prompt’s production story; **iOS** ships with predictable seeded admin if DB empty (`repo/ios/MeridianOps/AppDelegate.swift:23–36`). |

---

## 7. Tests and Logging Review

| Dimension | Conclusion |
|-----------|------------|
| **Unit tests (iOS)** | **Partial Pass** — `MeridianOpsTests` contains meaningful **crypto/hash/geofence/IP/time-drift/model** tests (`repo/ios/MeridianOpsTests/ServiceTests.swift`, `AuthServiceTests.swift`). **Missing** vs Prompt-risk: RBAC/object-level tests for courses, step-up, new-device lockout on iOS. |
| **API / integration tests (server)** | **Partial Pass** (not executed) — Jest config present (`repo/server/package.json:46–51`); `auth.test.ts` shows structured Supertest cases (`repo/server/tests/auth.test.ts:28–45`). These test the **companion** API, **not** the iOS Realm code paths. |
| **Logging / observability** | **Partial Pass** — `AuditLogService` provides chain hashing and export (`repo/ios/MeridianOps/Infrastructure/AuditLogService.swift`). Server uses `morgan` per dependencies (`repo/server/package.json:20–22`); **not audited** for PII in HTTP logs. |
| **Sensitive data leakage (static)** | **Suspected Risk** — Step-up alert uses secure field for password (`repo/ios/MeridianOps/Services/StepUpValidator.swift:152–154`); audit metadata can include fingerprints (`repo/ios/MeridianOps/Services/AuthService.swift:218–224`). **Manual** review of all `metadata` payloads recommended. |

---

## 8. Test Coverage Assessment (Static Audit)

### 8.1 Test Overview

- **Unit tests:** Present for iOS (`repo/ios/MeridianOpsTests/`) and server (`repo/server/tests/*.test.ts`).
- **Frameworks:** XCTest (iOS), Jest + Supertest (server) (`repo/server/package.json:40–51`).
- **iOS entry points:** Xcode test target (implied by `MeridianOpsTests`); `AuthServiceTests.swift` / `ServiceTests.swift`.
- **Server entry:** `npm test` → Jest (`repo/server/package.json:10–11`).
- **Documented commands:** `./run_tests.sh` for server in Docker (`repo/README.md:138–154`, `repo/run_tests.sh`); iOS tests “Cmd+U” (`repo/README.md:154`). **Gap:** **No** documented one-liner for **Linux** CI for iOS tests (Xcode required—**Cannot Confirm** headless).

**Evidence:** `repo/README.md:138–154`, `repo/run_tests.sh:7–48`, `repo/server/package.json:46–51`, `repo/ios/MeridianOpsTests/ServiceTests.swift:1–40`

### 8.2 Coverage Mapping Table (risk-focused)

| Requirement / risk | Mapped test (`file:line`) | Key assertion / mock | Coverage | Gap | Minimum test addition |
|--------------------|---------------------------|------------------------|----------|-----|------------------------|
| Password 10 + digit + symbol | `repo/ios/MeridianOpsTests/ServiceTests.swift:9–13` (`testMinLength`) | throws / no throw | **Sufficient** for rule math | UX rule uses 8 chars in `PasswordRule` | Align `PasswordRule` with 10 min or test ViewModel gate |
| Account lockout 10 / 15m | **Not found in iOS tests** (`AuthServiceTests` has no lockout test); server has related tests per `REQUIREMENTS.md` reference | N/A | **Insufficient (iOS)** | iOS lockout logic untested | XCTest simulating 10 failures on `AuthService.login` |
| New-device step-up | **None** — feature absent in `AuthService.login` | N/A | **Missing** | No implementation | Implement + XCTest fingerprint mismatch |
| Step-up 2-minute window | **None** on iOS (`StepUpValidator` unused) | N/A | **Missing** | No integration | UI test or unit test with injected clock |
| Course object-level edit | `repo/ios/MeridianOps/Repositories/CourseRepository.swift:215–220` (`canEdit`) — **no test** referencing it | N/A | **Missing** | Publish/archive bypass | Tests that non-author **cannot** `publish`/`archive` |
| Course publish/archive authz | Same | N/A | **Missing** | See Issue 1 | Repository tests for forbidden transitions |
| Geofence distance | `repo/ios/MeridianOpsTests/AuthServiceTests.swift:81–88` | distance &gt; 0 | **Basic** | Edge cases at radius | Site list boundary tests |
| Import 50k / fingerprint | `repo/ios/MeridianOpsTests/ServiceTests.swift:806–807` (`testMaxImportRowsIs50000`) | equals 50_000 | **Basically covered** for constant | CSVImporter duplicate logic vs fingerprint | Integration test importer + fingerprint |
| Encrypted Realm | `repo/ios/MeridianOpsTests/ServiceTests.swift:149–151` (`testGenerateRealmKey`) | 64-byte key | **Basically covered** | Realm open with wrong key | Negative test with corrupted key |
| Audit chain hash | `repo/ios/MeridianOpsTests/ServiceTests.swift:81–100` | deterministic hash | **Basically covered** | Integrity after GDPR edit | Test `verifyChainIntegrity` after anonymize |
| Server JWT auth | `repo/server/tests/auth.test.ts:28–45` (register happy path) | status 201 | **Basically covered** for path | Same | N/A for iOS |

### 8.3 Security Coverage Audit

- **Authentication:** iOS tests cover **password complexity** and **hashing**; **do not** cover lockout/session/new-device—**severe defects possible** if only iOS tests were green.  
- **Route authorization:** Server tests exist for API roles (not fully read—**Partial** static confidence). **iOS** has **no HTTP 401/403** analogue in unit tests.  
- **Object-level authorization:** **Fail** — course lifecycle not covered (see Issue 1).  
- **Tenant isolation:** **Not applicable** (single-device).  
- **Admin/debug:** Companion server has middleware; **iOS** seeded admin weakens assurance.

### 8.4 Final Coverage Judgment

**Fail**

**Explanation:** Positives—broad **algorithmic** unit tests (crypto, hashing, geo, IP) and **server** Jest coverage for the **companion** API. **Negatives—the iOS tests do not exercise the highest-severity Prompt security requirements** (step-up, new-device, **course lifecycle authorization**, lockout). The **server tests do not validate iOS Realm behavior**, so **green server tests cannot prove** iOS security properties.

---

## 9. Final Notes

- The delivery is **not** a thin stub: it is a **large** iOS codebase with plausible domain separation. **Pass/Fail against the Prompt** hinges on **security and authorization completeness**, where static review finds **multiple High/Blocker gaps** and **documentation over-claims** in `REQUIREMENTS.md`.  
- **Companion** stack should be reviewed and tested **in isolation** if the submission is graded as **iOS-only**; otherwise it adds **surface area** (JWT, CORS, etc.) without being the Prompt’s production architecture.  
- Any **runtime** certification of performance, backups, background tasks, and TLS file transfer remains **Manual Verification Required**.

---

*End of report.*
