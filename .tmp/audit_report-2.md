# MeridianOps Static Delivery Acceptance + Architecture Audit

Date: 2026-04-19  
Mode: Static-only review (no runtime execution)

## 1) Executive Verdict

Status: **Partial Pass (majority of features implemented; material risks remain)**

- The delivered repo materially diverges from the strict offline-only iOS scope by shipping and documenting a Node/Express API + React admin web UI + Docker runtime path.
- Security posture includes seeded default admin credentials and default JWT fallback secrets in source-controlled runtime configs.
- Multiple authorization and requirement-fit gaps exist in backend routes (object-level access, role model mismatch, critical-action controls).
- iOS layer contains substantial compliant implementation work (encrypted Realm, local auth, step-up service, import validation, backup/restore, audit), but overall acceptance is blocked by the above issues and cross-layer inconsistencies.

## 2) Scope, Method, and Constraints

- Scope reviewed: `repo/` (iOS app, server, UI, tests, docs).
- Method: source-only inspection with file:line evidence.
- Not performed: app launch, API execution, Docker/test runs, performance profiling, penetration tests.
- Any runtime claims are marked **Cannot Confirm Statistically**.

## 3) Requirement Mapping (1.x–6.x)

### 1.x Platform & Offline Architecture

- **Fail**: Product framing is explicitly fullstack, not iOS-only offline.
  - Evidence: `repo/README.md:3`, `repo/README.md:10`, `repo/README.md:11`, `repo/README.md:110`, `repo/docker-compose.yml:1`, `repo/docker-compose.yml:24`.

### 2.x Identity, Roles, RBAC, Step-Up

- **Partial Pass**: iOS implements local auth/password complexity/security-question flows and step-up windowing.
  - Evidence: `repo/ios/MeridianOps/Services/AuthService.swift:103`, `repo/ios/MeridianOps/Services/AuthService.swift:244`, `repo/ios/MeridianOps/Services/StepUpValidator.swift:40`, `repo/ios/MeridianOps/Services/StepUpValidator.swift:61`.
- **Fail** (cross-layer inconsistency): backend role model differs from prompt/iOS model.
  - Evidence: `repo/server/src/database.ts:39`, `repo/server/src/routes/auth.ts:35`, `repo/ios/MeridianOps/Models/User.swift:4`.

### 3.x Training/Course Controls

- **Partial Pass**: author/admin edit checks exist on update/publish/archive mutation endpoints.
  - Evidence: `repo/server/src/routes/courses.ts:185`, `repo/server/src/routes/courses.ts:221`, `repo/server/src/routes/courses.ts:257`.
- **Fail**: course read/detail endpoint does not enforce release-scope/object-level visibility rules.
  - Evidence: `repo/server/src/routes/courses.ts:168`, `repo/server/src/routes/courses.ts:173`.

### 4.x Clock-In Anti-Fraud

- **Partial Pass**: geofence/IP/device/time-drift scoring exists.
  - Evidence: `repo/server/src/services/clockinService.ts:126`, `repo/server/src/services/clockinService.ts:161`, `repo/server/src/services/clockinService.ts:169`, `repo/server/src/services/clockinService.ts:188`.
- **Fail**: GPS is required by prompt, but endpoint allows missing GPS and coerces zeros.
  - Evidence: `repo/server/src/routes/clockin.ts:50`, `repo/server/src/routes/clockin.ts:54`, `repo/server/src/services/clockinService.ts:157`.

### 5.x Procurement & Critical Controls

- **Partial Pass**: procurement lifecycle is implemented (supplier/PO/receiving/returns/AP report).
  - Evidence: `repo/server/src/routes/procurement.ts:96`, `repo/server/src/routes/procurement.ts:203`, `repo/server/src/routes/procurement.ts:384`, `repo/server/src/routes/procurement.ts:608`.
- **Partial Pass**: return approval enforces step-up token.
  - Evidence: `repo/server/src/routes/procurement.ts:487`, `repo/server/src/routes/procurement.ts:492`.
- **Fail**: supplier credit-limit changes are not explicitly step-up protected at supplier update path.
  - Evidence: `repo/server/src/routes/procurement.ts:160`, `repo/server/src/routes/procurement.ts:167`, `repo/server/src/routes/procurement.ts:169`.

### 6.x Data Security, Privacy, Retention, Backup, Testing

- **Partial Pass**: encrypted Realm + Keychain key flow present in iOS.
  - Evidence: `repo/ios/MeridianOps/Infrastructure/RealmManager.swift:10`, `repo/ios/MeridianOps/Infrastructure/RealmManager.swift:72`.
- **Partial Pass**: backup/restore encryption with PBKDF2 + AES-GCM exists.
  - Evidence: `repo/ios/MeridianOps/Services/BackupService.swift:43`, `repo/ios/MeridianOps/Services/BackupService.swift:67`, `repo/ios/MeridianOps/Services/RestoreService.swift:41`, `repo/ios/MeridianOps/Services/RestoreService.swift:141`.
- **Fail**: iOS password hashing uses PBKDF2 despite requirement specifying bcrypt.
  - Evidence: `repo/ios/MeridianOps/Infrastructure/HashingService.swift:18`, `repo/ios/MeridianOps/Infrastructure/HashingService.swift:22`.
- **Partial Pass**: test suites exist, but coverage for critical authz/scope paths is incomplete.
  - Evidence: `repo/server/tests/courses.test.ts:113`, `repo/server/tests/courses.test.ts:236`, `repo/server/tests/procurement.test.ts:154`, `repo/server/tests/clockin.test.ts:90`.

## 4) Security Audit (Priority)

### Authentication Entry Points

- **High**: JWT secret fallback hardcoded in middleware.
  - Evidence: `repo/server/src/middleware/auth.ts:5`.
- **High**: docker-compose provides default JWT secret fallback in environment.
  - Evidence: `repo/docker-compose.yml:12`.
- **High**: seeded default admin credentials (`admin` / `Admin@12345!`) in DB initialization and docs.
  - Evidence: `repo/server/src/database.ts:353`, `repo/server/src/database.ts:356`, `repo/README.md:160`.

### Authorization (Route/Object/Function)

- **High**: `GET /api/courses/:id` lacks per-user visibility checks for role/OU/scope/archive state.
  - Evidence: `repo/server/src/routes/courses.ts:168`, `repo/server/src/routes/courses.ts:173`.
- **Medium**: step-up is enforced for return approval but not clearly for supplier credit-limit updates.
  - Evidence: `repo/server/src/routes/procurement.ts:160`, `repo/server/src/routes/procurement.ts:492`.

### Tenant/User Isolation

- **Medium**: single-tenant local DB with no tenant boundary model; acceptable for pure single-tenant device usage, but conflicts with multi-role backend administration model.
  - Evidence: `repo/server/src/database.ts:35`, `repo/server/src/index.ts:29`.

### Admin/Internal/Debug Surfaces

- **Medium**: broad operational settings endpoints under `/api` depend entirely on role checks; no additional environment hardening/isolation boundary is visible statically.
  - Evidence: `repo/server/src/routes/settings.ts:14`, `repo/server/src/routes/settings.ts:249`, `repo/server/src/routes/settings.ts:265`.

## 5) Architecture & Compliance Fit

- **Blocker**: delivery intent says offline iOS with no cloud/backend dependency, while repo and docs operationalize backend/UI services as first-class components.
  - Evidence: `repo/README.md:3`, `repo/README.md:110`, `repo/docker-compose.yml:1`.
- iOS architecture itself generally follows expected layering (services/repositories/models/infrastructure).
  - Evidence: `repo/ios/MeridianOps/Infrastructure/RealmManager.swift:4`, `repo/ios/MeridianOps/Services/AuthService.swift:66`.
- Cross-surface contract mismatch likely to cause acceptance ambiguity (iOS role enum vs backend role strings).
  - Evidence: `repo/ios/MeridianOps/Models/User.swift:4`, `repo/server/src/database.ts:39`, `repo/server/src/routes/auth.ts:35`.

## 6) Tests, Coverage, and Observability (Static)

- Server and iOS test files are present and non-trivial.
  - Evidence: `repo/server/tests/courses.test.ts:1`, `repo/server/tests/procurement.test.ts:1`, `repo/ios/MeridianOpsTests/AuthServiceTests.swift:1`, `repo/ios/MeridianOpsTests/ServiceTests.swift:1`.
- Coverage gap: no explicit server tests proving course detail endpoint enforces release-scope/object-level visibility for non-author users.
  - Evidence: `repo/server/tests/courses.test.ts:113`.
- Coverage gap: clock-in tests explicitly accept missing GPS submissions, contrary to strict requirement.
  - Evidence: `repo/server/tests/clockin.test.ts:90`, `repo/server/tests/clockin.test.ts:98`.
- UI test scope is shallow and primarily component-state level for admin page tabs.
  - Evidence: `repo/ui/src/App.test.jsx:32`, `repo/ui/src/App.test.jsx:165`.

## 7) Severity-Rated Findings (Consolidated)

1. **Blocker** — Scope deviation: fullstack runtime included where delivery is specified as offline iOS with no internet/backend dependency.  
   - Impact: Fails core acceptance intent and architecture contract.  
   - Minimum fix: Re-scope to iOS-only deliverable or formally amend requirements/acceptance to include backend/UI.

2. **High** — Default secrets and seeded admin credentials present in source/runtime defaults.  
   - Impact: Credential compromise and predictable auth material in test/prod-like environments.  
   - Minimum fix: Remove seeded default admin password, enforce mandatory first-boot secret provisioning, fail-fast when JWT secret is unset.

3. **High** — Missing object-level authorization on course detail read path.  
   - Impact: Unauthorized visibility of course metadata/content beyond release scope.  
   - Minimum fix: Apply author/admin/scope checks consistently for `GET /api/courses/:id` and versions/resources endpoints.

4. **High** — Password hashing requirement mismatch in iOS layer (PBKDF2 vs required bcrypt).  
   - Impact: Non-compliance with explicit acceptance criterion.  
   - Minimum fix: Replace password hasher with bcrypt cost >= 12 and migration strategy for existing hashes.

5. **Medium** — Critical-action step-up not consistently enforced for supplier credit-limit changes.  
   - Impact: Sensitive financial controls may be changed without re-authentication.  
   - Minimum fix: Require valid step-up token when modifying credit-limit fields and log explicit step-up outcome.

6. **Medium** — GPS requirement weakened (missing GPS accepted and coerced to zero coordinates).  
   - Impact: Anti-fraud efficacy reduced; requirements non-conformance.  
   - Minimum fix: Reject clock-ins without location when policy requires GPS; optionally add explicit policy toggle.

## 8) Static Confidence and Manual Verification Required

- **Cannot Confirm Statistically**: performance targets (cold start <1.5s, memory cap behavior), end-to-end background task execution, real biometric UX behavior on devices, backup recovery timings, and 30-second data deletion SLA.
- Manual verification required on physical iPhone/iPad for all runtime SLAs and biometric/device-keychain behaviors.

## 9) Final Acceptance Decision

- **Decision**: **Partial Pass** — implementation breadth is strong and most requested capabilities are present, but acceptance should be **conditional** on remediating the listed Blocker/High findings and reconciling scope.
- **Re-review gate**:
  1. Resolve architecture scope (offline iOS-only vs fullstack) in docs + code boundary.
  2. Eliminate default credentials/secrets and enforce secure bootstrapping.
  3. Implement and test object-level access controls for course and sensitive procurement paths.
  4. Align password hashing and role model with acceptance requirements.
