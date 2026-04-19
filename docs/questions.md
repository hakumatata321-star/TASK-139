# Business Logic Questions Log

1. **Clock-In Time Drift — Baseline When Fully Offline**
   - **Question:** The spec requires flagging device clock drift > 2 minutes "from last trusted sync." Since the app has no internet access, there is no NTP server to establish a trusted sync. The spec says "last trusted sync" but does not define how a trusted sync is obtained when offline. What constitutes a valid trusted sync event in an always-offline deployment?
   - **My Understanding:** A "trusted sync" is a checkpoint timestamp recorded whenever the app determines the device clock appears internally consistent (e.g., on each app foreground when the device clock hasn't jumped since the previous checkpoint). The last stored checkpoint is compared to the current device clock advance. If the gap between elapsed real time (measured by the app) and the clock advance diverges by > 2 minutes, it is flagged.
   - **Solution:** On each app foreground, record the current `Date()` and `ProcessInfo.processInfo.systemUptime` together as a trusted checkpoint in Keychain. At clock-in time, compute expected current time as `checkpointDate + (currentUptime - checkpointUptime)` and compare to `Date()`. If the difference exceeds 120 seconds, flag as drift. If no checkpoint exists (fresh install, no prior foreground), skip the drift check rather than flagging.

2. **Medium Risk Clock-In — Default Disposition**
   - **Question:** The spec states "High Risk" requires manager review, but for "Medium Risk" (1 violation) it says "logged, no action required by default (configurable)." The configurable part is not further defined — configurable by whom, and what are the configuration options?
   - **My Understanding:** Administrators can configure whether Medium Risk clock-ins also require manager review (similar to High Risk) or are auto-approved with a log entry. This is a boolean toggle per site or globally.
   - **Solution:** Implement a `SystemConfig` key `clockin.mediumRiskRequiresReview` (default: `false`). When `true`, Medium Risk clock-ins enter the same pending-review queue as High Risk. Administrators configure this in Settings → Clock-In Policy.

3. **Release Scope — "all" vs. Explicit Lists**
   - **Question:** The spec says release scope is controlled "by role and by organizational unit." It's unclear whether a course with no OUs specified should be visible to all OUs (implicit all) or visible to none.
   - **My Understanding:** An empty OU scope list means the course is visible to all OUs (not restricted by OU), while a non-empty list restricts to only those OUs.
   - **Solution:** Store a boolean `scopeAllOUs: Bool` alongside the `scopeOUs` list. When `scopeAllOUs == true`, OU filtering is skipped. When false, only matching OUs see the course. Same pattern for roles (`scopeAllRoles: Bool`). UI presents this as "All roles" / "Selected roles" toggle.

4. **Mandatory Change Note — Scope of "Regulated Objects"**
   - **Question:** The spec says "mandatory change notes for regulated objects." It specifically mentions courses. Are Purchase Orders, Supplier records, or other objects also "regulated objects" requiring mandatory change notes?
   - **My Understanding:** Based on the spec's language, only Course objects (when Published) and Supplier credit limit changes are explicitly called out as requiring change notes. Other objects are not described as "regulated."
   - **Solution:** Enforce mandatory change notes only for: (a) saving edits to Published courses, and (b) Supplier credit limit changes (where the step-up validation dialog includes a required "reason" field). All other objects allow optional notes.

5. **Version History Snapshot Granularity**
   - **Question:** The spec says "every save/edit of a course creates a version snapshot." Does this include saving a chapter within a course, or only top-level course metadata edits?
   - **My Understanding:** A version snapshot is created any time the course is saved, including when chapters/resources are added, removed, or reordered, since chapters are part of the course content.
   - **Solution:** Version snapshots are created on every write to `CourseRepository.save()` regardless of which field changed (course metadata or chapter structure). The snapshot JSON includes the full course with all chapters and resources.

6. **Supplier Outstanding Balance Calculation**
   - **Question:** The spec mentions `currentOutstanding` for suppliers and credit limit enforcement. It's unclear whether "outstanding" means: (a) total value of all active (non-closed) POs, or (b) only POs that have been received but not yet paid/settled.
   - **My Understanding:** Outstanding balance = sum of all PO totals in states Draft, Submitted, Approved, or Received (i.e., everything not yet Closed). This prevents ordering beyond the limit even for unapproved POs.
   - **Solution:** Credit limit check at PO save time: `SUM(totalAmount WHERE supplierId = X AND status NOT IN ['closed'])` must be ≤ `supplier.creditLimit`. The `currentOutstanding` field on the Supplier object is updated atomically whenever a PO for that supplier changes status.

7. **GDPR "Delete My Data" — Audit Log Anonymization vs. Deletion**
   - **Question:** The spec says audit log entries referencing a deleted user should be "anonymized (user ID replaced with a hash)." However, the audit log uses SHA-256 chain hashing for tamper evidence. Modifying audit log entries (even to anonymize) will break the chain hash for all subsequent entries. How should this conflict be resolved?
   - **My Understanding:** True audit chain integrity and GDPR anonymization are in conflict. The spec prioritizes privacy compliance ("delete my data") while also requiring tamper-evident logs.
   - **Solution:** Rather than modifying existing chain-hashed entries (which would break the chain), append a special `DataAnonymizationEvent` audit entry that records: "User {hash} data anonymized at {timestamp}." The original entries retain the original user ID for chain integrity purposes but are flagged with `isAnonymized: true`. The user-facing audit log UI filters out PII display for anonymized entries. This preserves chain integrity while meeting the spirit of the privacy requirement. Document this trade-off in the disaster recovery flow.

8. **Backup Passphrase — Storage and Recovery**
   - **Question:** The spec states the backup passphrase is "not stored on device." If a user forgets their backup passphrase, there is no recovery mechanism. Should the app warn users about this limitation prominently?
   - **My Understanding:** By design (per spec), the passphrase is not stored and cannot be recovered by the app. The user is solely responsible for remembering or securely storing the passphrase externally.
   - **Solution:** Display a mandatory warning during backup creation: "Your backup passphrase cannot be recovered. If you forget it, this backup cannot be restored. Store it securely outside the app." User must tap "I Understand" to proceed. Also include this warning in the Help & Disaster Recovery section.

9. **AP Report Content — Invoice Tracking**
   - **Question:** The spec mentions "supplier invoices" as part of AP reconciliation reports. However, the procurement data model described does not include an Invoice object or invoice number field. Are invoices expected to be tracked in the system, or is the AP report derived purely from PO + receiving + credit memo records?
   - **My Understanding:** No separate Invoice object is described in the spec. The "supplier invoices" reference in the AP report likely refers to the PO itself serving as the payable document, combined with the receiving record as confirmation of delivery.
   - **Solution:** The AP report will derive payable amounts from: PO approved total + receiving confirmation date + credit memo adjustments + payment terms due dates. No separate Invoice object is implemented. If a future invoice-tracking feature is needed, it would require a schema migration. Document this assumption in the app's Help section.

10. **Device-to-Device TLS Transfer — User Discovery**
    - **Question:** The spec mentions "TLS only for optional device-to-device file transfer within a local network" and mentions "recipient verifies sender certificate fingerprint via out-of-band QR code display." The mechanism for discovering the peer device on the LAN is not specified (mDNS, manual IP entry, Bonjour, etc.).
    - **My Understanding:** Since this is an optional feature and the spec does not prescribe a discovery method, a simple manual IP entry approach is the lowest-complexity implementation.
    - **Solution:** The sender displays their device's IP address and port. The recipient enters this IP and port manually in the "Receive File" screen. Certificate fingerprint is verified via QR code shown on the sender's screen. No automatic discovery (mDNS/Bonjour) is implemented in the initial version.
