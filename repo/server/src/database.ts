import Database from 'better-sqlite3';
import path from 'path';
import bcrypt from 'bcryptjs';
import { v4 as uuidv4 } from 'uuid';

const DB_PATH = process.env.DB_PATH || path.join(process.cwd(), 'data', 'meridianops.db');

let db: Database.Database | null = null;

export function getDb(): Database.Database {
  if (!db) {
    db = new Database(DB_PATH);
    db.pragma('journal_mode = WAL');
    db.pragma('foreign_keys = ON');
    db.pragma('busy_timeout = 5000');
    initializeSchema(db);
    seedDefaultData(db);
  }
  return db;
}

export function closeDb(): void {
  if (db) {
    db.close();
    db = null;
  }
}

export function initDb(): void {
  getDb(); // triggers schema init and seeding on first call
}

function initializeSchema(database: Database.Database): void {
  database.exec(`
    CREATE TABLE IF NOT EXISTS users (
      id TEXT PRIMARY KEY,
      username TEXT UNIQUE NOT NULL,
      password_hash TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'employee',
      is_active INTEGER NOT NULL DEFAULT 1,
      failed_attempts INTEGER NOT NULL DEFAULT 0,
      lockout_until TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS sessions (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      token_hash TEXT NOT NULL,
      expires_at TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    );

    CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);
    CREATE INDEX IF NOT EXISTS idx_sessions_token_hash ON sessions(token_hash);

    CREATE TABLE IF NOT EXISTS security_questions (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      question TEXT NOT NULL,
      answer_hash TEXT NOT NULL,
      question_order INTEGER NOT NULL,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    );

    CREATE INDEX IF NOT EXISTS idx_security_questions_user_id ON security_questions(user_id);

    CREATE TABLE IF NOT EXISTS courses (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      description TEXT,
      category TEXT,
      status TEXT NOT NULL DEFAULT 'draft',
      version INTEGER NOT NULL DEFAULT 1,
      target_roles TEXT,
      target_ous TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_by TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (created_by) REFERENCES users(id)
    );

    CREATE TABLE IF NOT EXISTS chapters (
      id TEXT PRIMARY KEY,
      course_id TEXT NOT NULL,
      title TEXT NOT NULL,
      content TEXT,
      chapter_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE
    );

    CREATE INDEX IF NOT EXISTS idx_chapters_course_id ON chapters(course_id);

    CREATE TABLE IF NOT EXISTS resources (
      id TEXT PRIMARY KEY,
      chapter_id TEXT NOT NULL,
      title TEXT NOT NULL,
      resource_type TEXT NOT NULL,
      file_path TEXT,
      url TEXT,
      resource_order INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (chapter_id) REFERENCES chapters(id) ON DELETE CASCADE
    );

    CREATE INDEX IF NOT EXISTS idx_resources_chapter_id ON resources(chapter_id);

    CREATE TABLE IF NOT EXISTS sites (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      address TEXT,
      latitude REAL,
      longitude REAL,
      radius_meters REAL DEFAULT 152.4,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS ip_allowlist (
      id TEXT PRIMARY KEY,
      label TEXT NOT NULL,
      ip_address TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS clock_ins (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      site_id TEXT,
      clock_in_at TEXT NOT NULL,
      clock_out_at TEXT,
      latitude REAL,
      longitude REAL,
      ip_address TEXT,
      notes TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (user_id) REFERENCES users(id),
      FOREIGN KEY (site_id) REFERENCES sites(id)
    );

    CREATE INDEX IF NOT EXISTS idx_clock_ins_user_id ON clock_ins(user_id);
    CREATE INDEX IF NOT EXISTS idx_clock_ins_clock_in_at ON clock_ins(clock_in_at);

    CREATE TABLE IF NOT EXISTS suppliers (
      id TEXT PRIMARY KEY,
      name TEXT NOT NULL,
      contact_name TEXT,
      contact_email TEXT,
      contact_phone TEXT,
      address TEXT,
      payment_terms TEXT DEFAULT 'net30',
      credit_limit REAL NOT NULL DEFAULT 25000.00,
      outstanding_balance REAL NOT NULL DEFAULT 0.00,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS purchasing_plans (
      id TEXT PRIMARY KEY,
      title TEXT NOT NULL,
      description TEXT,
      status TEXT NOT NULL DEFAULT 'draft',
      planned_date TEXT,
      created_by TEXT NOT NULL,
      approved_by TEXT,
      approved_at TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (created_by) REFERENCES users(id),
      FOREIGN KEY (approved_by) REFERENCES users(id)
    );

    CREATE TABLE IF NOT EXISTS purchase_orders (
      id TEXT PRIMARY KEY,
      order_number TEXT UNIQUE NOT NULL,
      supplier_id TEXT NOT NULL,
      plan_id TEXT,
      status TEXT NOT NULL DEFAULT 'draft',
      order_date TEXT NOT NULL,
      expected_delivery TEXT,
      total_amount REAL DEFAULT 0,
      currency TEXT DEFAULT 'USD',
      notes TEXT,
      created_by TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (supplier_id) REFERENCES suppliers(id),
      FOREIGN KEY (plan_id) REFERENCES purchasing_plans(id),
      FOREIGN KEY (created_by) REFERENCES users(id)
    );

    CREATE INDEX IF NOT EXISTS idx_purchase_orders_supplier_id ON purchase_orders(supplier_id);
    CREATE INDEX IF NOT EXISTS idx_purchase_orders_status ON purchase_orders(status);

    CREATE TABLE IF NOT EXISTS po_line_items (
      id TEXT PRIMARY KEY,
      po_id TEXT NOT NULL,
      description TEXT NOT NULL,
      quantity REAL NOT NULL,
      unit_price REAL NOT NULL,
      unit TEXT,
      total_price REAL NOT NULL,
      notes TEXT,
      FOREIGN KEY (po_id) REFERENCES purchase_orders(id) ON DELETE CASCADE
    );

    CREATE INDEX IF NOT EXISTS idx_po_line_items_po_id ON po_line_items(po_id);

    CREATE TABLE IF NOT EXISTS receiving_records (
      id TEXT PRIMARY KEY,
      po_id TEXT NOT NULL,
      received_by TEXT NOT NULL,
      received_at TEXT NOT NULL,
      notes TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (po_id) REFERENCES purchase_orders(id),
      FOREIGN KEY (received_by) REFERENCES users(id)
    );

    CREATE INDEX IF NOT EXISTS idx_receiving_records_po_id ON receiving_records(po_id);

    CREATE TABLE IF NOT EXISTS purchase_returns (
      id TEXT PRIMARY KEY,
      po_id TEXT NOT NULL,
      return_number TEXT UNIQUE NOT NULL,
      reason TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending',
      returned_by TEXT NOT NULL,
      returned_at TEXT NOT NULL,
      notes TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (po_id) REFERENCES purchase_orders(id),
      FOREIGN KEY (returned_by) REFERENCES users(id)
    );

    CREATE TABLE IF NOT EXISTS credit_memos (
      id TEXT PRIMARY KEY,
      return_id TEXT NOT NULL,
      memo_number TEXT UNIQUE NOT NULL,
      amount REAL NOT NULL,
      issued_at TEXT NOT NULL,
      notes TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (return_id) REFERENCES purchase_returns(id)
    );

    CREATE TABLE IF NOT EXISTS settlement_records (
      id TEXT PRIMARY KEY,
      credit_memo_id TEXT NOT NULL,
      settled_by TEXT NOT NULL,
      settled_at TEXT NOT NULL,
      amount REAL NOT NULL,
      method TEXT,
      notes TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (credit_memo_id) REFERENCES credit_memos(id),
      FOREIGN KEY (settled_by) REFERENCES users(id)
    );

    CREATE TABLE IF NOT EXISTS analytics_events (
      id TEXT PRIMARY KEY,
      event_name TEXT NOT NULL,
      user_id TEXT,
      session_id TEXT,
      properties TEXT,
      occurred_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (user_id) REFERENCES users(id)
    );

    CREATE INDEX IF NOT EXISTS idx_analytics_events_user_id ON analytics_events(user_id);
    CREATE INDEX IF NOT EXISTS idx_analytics_events_event_name ON analytics_events(event_name);
    CREATE INDEX IF NOT EXISTS idx_analytics_events_occurred_at ON analytics_events(occurred_at);

    CREATE TABLE IF NOT EXISTS audit_entries (
      id TEXT PRIMARY KEY,
      event_type TEXT NOT NULL,
      actor_id TEXT,
      target_id TEXT,
      metadata TEXT,
      chain_hash TEXT NOT NULL,
      previous_hash TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE INDEX IF NOT EXISTS idx_audit_entries_event_type ON audit_entries(event_type);
    CREATE INDEX IF NOT EXISTS idx_audit_entries_actor_id ON audit_entries(actor_id);
    CREATE INDEX IF NOT EXISTS idx_audit_entries_created_at ON audit_entries(created_at);

    CREATE TABLE IF NOT EXISTS tag_definitions (
      id TEXT PRIMARY KEY,
      name TEXT UNIQUE NOT NULL,
      color TEXT,
      category TEXT,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS system_config (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL,
      description TEXT,
      updated_at TEXT NOT NULL DEFAULT (datetime('now'))
    );

    CREATE TABLE IF NOT EXISTS course_progress (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      course_id TEXT NOT NULL,
      chapter_id TEXT,
      percent_complete REAL NOT NULL DEFAULT 0,
      completed_at TEXT,
      updated_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (user_id) REFERENCES users(id),
      FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE,
      UNIQUE(user_id, course_id)
    );
    CREATE INDEX IF NOT EXISTS idx_course_progress_user_id ON course_progress(user_id);
    CREATE INDEX IF NOT EXISTS idx_course_progress_course_id ON course_progress(course_id);

    CREATE TABLE IF NOT EXISTS device_fingerprints (
      id TEXT PRIMARY KEY,
      user_id TEXT NOT NULL,
      fingerprint TEXT NOT NULL,
      created_at TEXT NOT NULL DEFAULT (datetime('now')),
      FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
      UNIQUE(user_id, fingerprint)
    );
    CREATE INDEX IF NOT EXISTS idx_device_fingerprints_user_id ON device_fingerprints(user_id);
  `);

  const alterStatements = [
    "ALTER TABLE courses ADD COLUMN status TEXT NOT NULL DEFAULT 'draft'",
    "ALTER TABLE courses ADD COLUMN version INTEGER NOT NULL DEFAULT 1",
    "ALTER TABLE courses ADD COLUMN target_roles TEXT",
    "ALTER TABLE courses ADD COLUMN target_ous TEXT",
    "ALTER TABLE users ADD COLUMN ou TEXT",
  ];
  for (const stmt of alterStatements) {
    try { database.exec(stmt); } catch { /* column already exists */ }
  }
}

function seedDefaultData(database: Database.Database): void {
  const existingAdmin = database.prepare('SELECT id FROM users WHERE username = ?').get('admin');
  if (!existingAdmin) {
    const initialPassword = process.env.ADMIN_INITIAL_PASSWORD;
    if (!initialPassword && process.env.NODE_ENV !== 'test') {
      throw new Error(
        'ADMIN_INITIAL_PASSWORD environment variable must be set for initial admin bootstrapping. ' +
        'Set it to a strong random password and change it after first login. Never commit this value.'
      );
    }
    const password = initialPassword ?? 'Admin@12345!';
    const adminId = uuidv4();
    const passwordHash = bcrypt.hashSync(password, 12);
    database.prepare(`
      INSERT INTO users (id, username, password_hash, role, is_active)
      VALUES (?, ?, ?, ?, ?)
    `).run(adminId, 'admin', passwordHash, 'admin', 1);
  }

  const configDefaults: Array<{ key: string; value: string; description: string }> = [
    {
      key: 'jwt_expiry_hours',
      value: '24',
      description: 'JWT token expiry in hours',
    },
    {
      key: 'max_login_attempts',
      value: '10',
      description: 'Maximum failed login attempts before lockout',
    },
    {
      key: 'lockout_duration_minutes',
      value: '15',
      description: 'Account lockout duration in minutes after max attempts exceeded',
    },
    {
      key: 'password_min_length',
      value: '10',
      description: 'Minimum password length',
    },
    {
      key: 'audit_retention_days',
      value: '365',
      description: 'Number of days to retain audit log entries',
    },
    {
      key: 'site_check_in_radius_meters',
      value: '152.4',
      description: 'Default geofence radius in meters for site check-in (152.4m = 500ft, max 304.8m = 1000ft)',
    },
    {
      key: 'app_name',
      value: 'MeridianOps',
      description: 'Application display name',
    },
    {
      key: 'app_version',
      value: '1.0.0',
      description: 'Application version',
    },
    {
      key: 'allow_ip_restriction',
      value: 'false',
      description: 'Whether to restrict logins to allowlisted IP addresses',
    },
    {
      key: 'require_security_questions',
      value: 'true',
      description: 'Whether security questions are required on registration',
    },
    {
      key: 'require_gps',
      value: 'true',
      description: 'Reject clock-ins that lack GPS coordinates when set to true',
    },
  ];

  const insertConfig = database.prepare(`
    INSERT OR IGNORE INTO system_config (key, value, description)
    VALUES (?, ?, ?)
  `);

  for (const config of configDefaults) {
    insertConfig.run(config.key, config.value, config.description);
  }
}
