/**
 * Canonical role mapping between the iOS app (local Realm model)
 * and the companion server (SQLite backend).
 *
 * iOS role enum            Server role string   Capabilities
 * ─────────────────────────────────────────────────────────────
 * UserRole.administrator   "admin"              Full access: all routes, user management, settings
 * UserRole.contentEditor   "editor"             Create/edit own courses; read procurement (no approve)
 *                          "manager"            Approve POs/returns; manage suppliers; view all courses
 * UserRole.standardUser    "employee"           Clock-in, view own records, view published+scoped courses
 *
 * The server "manager" role has no direct iOS equivalent — it is a server-only privilege
 * for backend administrators who approve procurement workflows but are not full system admins.
 *
 * When an iOS user authenticates against the companion server (dev/admin use only),
 * map iOS roles to server roles as follows:
 *   administrator  → admin
 *   contentEditor  → editor
 *   standardUser   → employee
 */
export const IOS_TO_SERVER_ROLE: Record<string, string> = {
  administrator: 'admin',
  contentEditor: 'editor',
  standardUser: 'employee',
};

export const SERVER_TO_IOS_ROLE: Record<string, string> = {
  admin: 'administrator',
  manager: 'administrator',
  editor: 'contentEditor',
  employee: 'standardUser',
};

export const ALL_SERVER_ROLES = ['admin', 'manager', 'editor', 'employee'] as const;
export type ServerRole = typeof ALL_SERVER_ROLES[number];
