import { Router, Request, Response, NextFunction } from 'express';
import { v4 as uuidv4 } from 'uuid';
import { stringify } from 'csv-stringify/sync';
import path from 'path';
import fs from 'fs';
import { getDb } from '../database';
import { authenticate, authorize } from '../middleware/auth';
import { createError } from '../middleware/errorHandler';
import * as auditService from '../services/auditService';

const router = Router();

// All settings routes require authentication; most require admin
router.use(authenticate);

// ─── Types ────────────────────────────────────────────────────────────────────

interface DbSite {
  id: string;
  name: string;
  address: string | null;
  latitude: number | null;
  longitude: number | null;
  radius_meters: number;
  is_active: number;
  created_at: string;
  updated_at: string;
}

interface DbIpAllowlist {
  id: string;
  label: string;
  ip_address: string;
  is_active: number;
  created_at: string;
}

interface DbTag {
  id: string;
  name: string;
  color: string | null;
  category: string | null;
  is_active: number;
  created_at: string;
}

interface DbAuditEntry {
  id: string;
  event_type: string;
  actor_id: string | null;
  target_id: string | null;
  metadata: string | null;
  chain_hash: string;
  previous_hash: string | null;
  created_at: string;
}

function writeAudit(actorId: string, eventType: string, targetId: string | null, metadata: Record<string, unknown>): void {
  auditService.log(eventType, actorId, targetId, metadata);
}

// ════════════════════════════════════════════════════════════════════════════
// GEOFENCE SITES
// ════════════════════════════════════════════════════════════════════════════

// GET /api/settings/sites
router.get('/sites', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const sites = db.prepare('SELECT * FROM sites ORDER BY name').all() as DbSite[];
    res.json({ success: true, data: sites });
  } catch (err) { next(err); }
});

// POST /api/settings/sites
router.post('/sites', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { name, address, latitude, longitude, radius_meters } = req.body as {
      name: string;
      address?: string;
      latitude?: number;
      longitude?: number;
      radius_meters?: number;
    };

    if (!name) return next(createError('name is required', 400, 'VALIDATION_ERROR'));

    const MIN_RADIUS_M = 152.4; // 500 ft
    const MAX_RADIUS_M = 304.8; // 1000 ft
    if (radius_meters !== undefined && (radius_meters < MIN_RADIUS_M || radius_meters > MAX_RADIUS_M)) {
      return next(createError(`radius_meters must be between ${MIN_RADIUS_M} and ${MAX_RADIUS_M} meters (500-1000 ft)`, 400, 'VALIDATION_ERROR'));
    }

    const id = uuidv4();
    db.prepare(`
      INSERT INTO sites (id, name, address, latitude, longitude, radius_meters, is_active)
      VALUES (?, ?, ?, ?, ?, ?, 1)
    `).run(id, name, address ?? null, latitude ?? null, longitude ?? null, radius_meters ?? 152.4);

    const site = db.prepare('SELECT * FROM sites WHERE id = ?').get(id) as DbSite;
    writeAudit(req.user!.userId, 'settings.site.created', id, { name });
    res.status(201).json({ success: true, data: site });
  } catch (err) { next(err); }
});

// PUT /api/settings/sites/:id
router.put('/sites/:id', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const site = db.prepare('SELECT * FROM sites WHERE id = ?').get(req.params.id) as DbSite | undefined;
    if (!site) return next(createError('Site not found', 404, 'NOT_FOUND'));

    const { name, address, latitude, longitude, radius_meters, is_active } = req.body as Partial<{
      name: string;
      address: string;
      latitude: number;
      longitude: number;
      radius_meters: number;
      is_active: boolean;
    }>;

    const MIN_RADIUS_M = 152.4; // 500 ft
    const MAX_RADIUS_M = 304.8; // 1000 ft
    if (radius_meters !== undefined && (radius_meters < MIN_RADIUS_M || radius_meters > MAX_RADIUS_M)) {
      return next(createError(`radius_meters must be between ${MIN_RADIUS_M} and ${MAX_RADIUS_M} meters (500-1000 ft)`, 400, 'VALIDATION_ERROR'));
    }

    db.prepare(`
      UPDATE sites SET
        name = ?, address = ?, latitude = ?, longitude = ?,
        radius_meters = ?, is_active = ?, updated_at = datetime('now')
      WHERE id = ?
    `).run(
      name ?? site.name,
      address !== undefined ? address : site.address,
      latitude !== undefined ? latitude : site.latitude,
      longitude !== undefined ? longitude : site.longitude,
      radius_meters ?? site.radius_meters,
      is_active !== undefined ? (is_active ? 1 : 0) : site.is_active,
      site.id,
    );

    const updated = db.prepare('SELECT * FROM sites WHERE id = ?').get(site.id) as DbSite;
    writeAudit(req.user!.userId, 'settings.site.updated', site.id, {});
    res.json({ success: true, data: updated });
  } catch (err) { next(err); }
});

// DELETE /api/settings/sites/:id
router.delete('/sites/:id', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const site = db.prepare('SELECT * FROM sites WHERE id = ?').get(req.params.id) as DbSite | undefined;
    if (!site) return next(createError('Site not found', 404, 'NOT_FOUND'));

    // Soft-delete: mark inactive, preserve history
    db.prepare("UPDATE sites SET is_active = 0, updated_at = datetime('now') WHERE id = ?").run(site.id);
    writeAudit(req.user!.userId, 'settings.site.deleted', site.id, { name: site.name });
    res.json({ success: true, message: 'Site deactivated' });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// IP ALLOWLIST
// ════════════════════════════════════════════════════════════════════════════

// GET /api/settings/ip-allowlist
router.get('/ip-allowlist', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const entries = db.prepare('SELECT * FROM ip_allowlist ORDER BY created_at DESC').all() as DbIpAllowlist[];
    res.json({ success: true, data: entries });
  } catch (err) { next(err); }
});

// POST /api/settings/ip-allowlist
router.post('/ip-allowlist', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { ip_address, label } = req.body as { ip_address: string; label?: string };

    if (!ip_address) return next(createError('ip_address is required', 400, 'VALIDATION_ERROR'));

    // Basic IP/CIDR format check
    const ipCidrRegex = /^(\d{1,3}\.){3}\d{1,3}(\/\d{1,2})?$/;
    if (!ipCidrRegex.test(ip_address)) {
      return next(createError('ip_address must be a valid IPv4 address or CIDR range', 400, 'VALIDATION_ERROR'));
    }

    const id = uuidv4();
    db.prepare('INSERT INTO ip_allowlist (id, label, ip_address, is_active) VALUES (?, ?, ?, 1)').run(id, label ?? ip_address, ip_address);

    const entry = db.prepare('SELECT * FROM ip_allowlist WHERE id = ?').get(id) as DbIpAllowlist;
    writeAudit(req.user!.userId, 'settings.ip_allowlist.added', id, { ip_address, label });
    res.status(201).json({ success: true, data: entry });
  } catch (err) { next(err); }
});

// DELETE /api/settings/ip-allowlist/:id
router.delete('/ip-allowlist/:id', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const entry = db.prepare('SELECT * FROM ip_allowlist WHERE id = ?').get(req.params.id) as DbIpAllowlist | undefined;
    if (!entry) return next(createError('IP allowlist entry not found', 404, 'NOT_FOUND'));

    db.prepare('DELETE FROM ip_allowlist WHERE id = ?').run(entry.id);
    writeAudit(req.user!.userId, 'settings.ip_allowlist.removed', entry.id, { ip_address: entry.ip_address });
    res.json({ success: true, message: 'IP allowlist entry removed' });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// TAGS
// ════════════════════════════════════════════════════════════════════════════

// GET /api/settings/tags
router.get('/tags', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const tags = db.prepare('SELECT * FROM tag_definitions ORDER BY name').all() as DbTag[];
    res.json({ success: true, data: tags });
  } catch (err) { next(err); }
});

// POST /api/settings/tags
router.post('/tags', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { name, color, category } = req.body as { name: string; color?: string; category?: string };

    if (!name) return next(createError('name is required', 400, 'VALIDATION_ERROR'));

    const existing = db.prepare('SELECT id FROM tag_definitions WHERE name = ?').get(name);
    if (existing) return next(createError('Tag name already exists', 409, 'CONFLICT'));

    const id = uuidv4();
    db.prepare('INSERT INTO tag_definitions (id, name, color, category, is_active) VALUES (?, ?, ?, ?, 1)').run(id, name, color ?? null, category ?? null);

    const tag = db.prepare('SELECT * FROM tag_definitions WHERE id = ?').get(id) as DbTag;
    res.status(201).json({ success: true, data: tag });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// SYSTEM CONFIG
// ════════════════════════════════════════════════════════════════════════════

// GET /api/settings/system-config
router.get('/system-config', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const configs = db.prepare('SELECT key, value, description, updated_at FROM system_config ORDER BY key').all() as Array<{
      key: string;
      value: string;
      description: string | null;
      updated_at: string;
    }>;
    // Redact sensitive keys
    const safe = configs.filter(c => !c.key.startsWith('reset_token:') && !c.key.startsWith('stepup_token:'));
    res.json({ success: true, data: safe });
  } catch (err) { next(err); }
});

// PUT /api/settings/system-config
router.put('/system-config', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const updates = req.body as Record<string, string>;

    if (!updates || typeof updates !== 'object' || Array.isArray(updates)) {
      return next(createError('Body must be a key-value object of config updates', 400, 'VALIDATION_ERROR'));
    }

    // Deny updating internal runtime keys
    const forbidden = Object.keys(updates).filter(k => k.startsWith('reset_token:') || k.startsWith('stepup_token:'));
    if (forbidden.length > 0) {
      return next(createError(`Cannot update internal keys: ${forbidden.join(', ')}`, 403, 'FORBIDDEN'));
    }

    const upsert = db.prepare(`
      INSERT INTO system_config (key, value, updated_at) VALUES (?, ?, datetime('now'))
      ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
    `);

    const tx = db.transaction(() => {
      for (const [key, value] of Object.entries(updates)) {
        upsert.run(key, String(value));
      }
    });
    tx();

    writeAudit(req.user!.userId, 'settings.system_config.updated', null, { keys: Object.keys(updates) });
    res.json({ success: true, message: 'System configuration updated', data: { updatedKeys: Object.keys(updates) } });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// USER MANAGEMENT
// ════════════════════════════════════════════════════════════════════════════

// GET /api/settings/users
router.get('/users', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { role, page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];
    if (role) { where += ' AND role = ?'; params.push(role); }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM users ${where}`).get(...params) as { total: number };
    const users = db.prepare(`
      SELECT id, username, role, is_active, failed_attempts, lockout_until, created_at, updated_at
      FROM users ${where}
      ORDER BY created_at DESC LIMIT ? OFFSET ?
    `).all(...params, limitNum, offset) as unknown[];

    res.json({
      success: true,
      data: users,
      pagination: { total: countRow.total, page: pageNum, limit: limitNum, pages: Math.ceil(countRow.total / limitNum) },
    });
  } catch (err) { next(err); }
});

// PUT /api/settings/users/:id/role
router.put('/users/:id/role', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { role } = req.body as { role: string };

    const allowedRoles = ['admin', 'manager', 'editor', 'employee', 'viewer'];
    if (!role || !allowedRoles.includes(role)) {
      return next(createError(`role must be one of: ${allowedRoles.join(', ')}`, 400, 'VALIDATION_ERROR'));
    }

    const user = db.prepare('SELECT id, username, role FROM users WHERE id = ?').get(req.params.id) as {
      id: string;
      username: string;
      role: string;
    } | undefined;

    if (!user) return next(createError('User not found', 404, 'NOT_FOUND'));

    // Prevent admin from demoting their own account
    if (user.id === req.user!.userId && role !== 'admin') {
      return next(createError('You cannot change your own role', 403, 'FORBIDDEN'));
    }

    const previousRole = user.role;
    db.prepare("UPDATE users SET role = ?, updated_at = datetime('now') WHERE id = ?").run(role, user.id);

    writeAudit(req.user!.userId, 'user.role_changed', user.id, { previousRole, newRole: role, username: user.username });
    res.json({ success: true, message: `User role updated to ${role}`, data: { id: user.id, username: user.username, role } });
  } catch (err) { next(err); }
});

// DELETE /api/settings/users/:id  (GDPR erasure)
router.delete('/users/:id', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const user = db.prepare('SELECT id, username FROM users WHERE id = ?').get(req.params.id) as {
      id: string;
      username: string;
    } | undefined;

    if (!user) return next(createError('User not found', 404, 'NOT_FOUND'));

    if (user.id === req.user!.userId) {
      return next(createError('You cannot delete your own account', 403, 'FORBIDDEN'));
    }

    const { confirm } = req.body as { confirm?: boolean };
    if (!confirm) {
      return next(createError('Set confirm:true in the request body to confirm GDPR deletion', 400, 'CONFIRMATION_REQUIRED'));
    }

    // GDPR: anonymize PII, mark inactive, delete sensitive records
    const tx = db.transaction(() => {
      // Anonymize username
      const anonymizedName = `deleted_${user.id.substring(0, 8)}`;
      db.prepare(`
        UPDATE users SET
          username = ?, password_hash = '[DELETED]', is_active = 0, updated_at = datetime('now')
        WHERE id = ?
      `).run(anonymizedName, user.id);

      // Remove security questions
      db.prepare('DELETE FROM security_questions WHERE user_id = ?').run(user.id);

      // Remove device fingerprints if table exists
      const fpExists = (db.prepare("SELECT COUNT(*) as c FROM sqlite_master WHERE type='table' AND name='device_fingerprints'").get() as { c: number }).c > 0;
      if (fpExists) {
        db.prepare('DELETE FROM device_fingerprints WHERE user_id = ?').run(user.id);
      }

      // Remove active sessions
      db.prepare('DELETE FROM sessions WHERE user_id = ?').run(user.id);
    });

    tx();
    writeAudit(req.user!.userId, 'user.gdpr_deleted', user.id, { username: user.username });
    res.json({ success: true, message: 'User data erased (GDPR)' });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// AUDIT LOG
// ════════════════════════════════════════════════════════════════════════════

// GET /api/audit
router.get('/audit', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { event_type, actor_id, from, to, page = '1', limit = '50' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(200, Math.max(1, parseInt(limit, 10) || 50));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];

    if (event_type) { where += ' AND ae.event_type = ?'; params.push(event_type); }
    if (actor_id)   { where += ' AND ae.actor_id = ?'; params.push(actor_id); }
    if (from)       { where += ' AND ae.created_at >= ?'; params.push(from); }
    if (to)         { where += ' AND ae.created_at <= ?'; params.push(to + ' 23:59:59'); }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM audit_entries ae ${where}`).get(...params) as { total: number };

    const entries = db.prepare(`
      SELECT ae.*, u.username as actor_username
      FROM audit_entries ae
      LEFT JOIN users u ON ae.actor_id = u.id
      ${where}
      ORDER BY ae.created_at DESC LIMIT ? OFFSET ?
    `).all(...params, limitNum, offset) as Array<DbAuditEntry & { actor_username: string | null }>;

    res.json({
      success: true,
      data: entries,
      pagination: { total: countRow.total, page: pageNum, limit: limitNum, pages: Math.ceil(countRow.total / limitNum) },
    });
  } catch (err) { next(err); }
});

// POST /api/audit/export
router.post('/audit/export', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { from, to, event_types } = req.body as { from?: string; to?: string; event_types?: string[] };

    let where = 'WHERE 1=1';
    const params: unknown[] = [];

    if (from) { where += ' AND ae.created_at >= ?'; params.push(from); }
    if (to)   { where += ' AND ae.created_at <= ?'; params.push(to + ' 23:59:59'); }
    if (Array.isArray(event_types) && event_types.length > 0) {
      where += ` AND ae.event_type IN (${event_types.map(() => '?').join(',')})`;
      params.push(...event_types);
    }

    const entries = db.prepare(`
      SELECT ae.id, ae.event_type, ae.actor_id, u.username as actor_username,
             ae.target_id, ae.metadata, ae.chain_hash, ae.created_at
      FROM audit_entries ae
      LEFT JOIN users u ON ae.actor_id = u.id
      ${where}
      ORDER BY ae.created_at ASC
    `).all(...params) as Array<{
      id: string;
      event_type: string;
      actor_id: string | null;
      actor_username: string | null;
      target_id: string | null;
      metadata: string | null;
      chain_hash: string;
      created_at: string;
    }>;

    const csv = stringify(entries, {
      header: true,
      columns: ['id', 'event_type', 'actor_id', 'actor_username', 'target_id', 'metadata', 'chain_hash', 'created_at'],
    });

    writeAudit(req.user!.userId, 'audit.exported', null, { count: entries.length });

    const filename = `audit-export-${new Date().toISOString().split('T')[0]}.csv`;
    res.setHeader('Content-Type', 'text/csv');
    res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
    res.send(csv);
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// IMPORT
// ════════════════════════════════════════════════════════════════════════════

// POST /api/import  — bulk import sites or suppliers from a JSON payload
router.post('/import', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { entity, records } = req.body as { entity: string; records: Record<string, unknown>[] };

    const allowedEntities = ['sites', 'suppliers', 'users', 'tags'];
    if (!entity || !allowedEntities.includes(entity)) {
      return next(createError(`entity must be one of: ${allowedEntities.join(', ')}`, 400, 'VALIDATION_ERROR'));
    }
    if (!Array.isArray(records) || records.length === 0) {
      return next(createError('records must be a non-empty array', 400, 'VALIDATION_ERROR'));
    }
    if (records.length > 1000) {
      return next(createError('Maximum 1000 records per import', 400, 'VALIDATION_ERROR'));
    }

    const imported: string[] = [];
    const skipped: Array<{ index: number; reason: string }> = [];

    if (entity === 'sites') {
      const stmt = db.prepare(`
        INSERT OR IGNORE INTO sites (id, name, address, latitude, longitude, radius_meters, is_active)
        VALUES (?, ?, ?, ?, ?, ?, 1)
      `);
      for (let i = 0; i < records.length; i++) {
        const r = records[i] as { name?: string; address?: string; latitude?: number; longitude?: number; radius_meters?: number };
        if (!r.name) { skipped.push({ index: i, reason: 'name is required' }); continue; }
        const MIN_RADIUS_M = 152.4;
        const MAX_RADIUS_M = 304.8;
        const radius = r.radius_meters !== undefined ? r.radius_meters : MIN_RADIUS_M;
        if (radius < MIN_RADIUS_M || radius > MAX_RADIUS_M) {
          skipped.push({ index: i, reason: `radius_meters ${radius} out of allowed range 152.4–304.8m (500–1000ft)` });
          continue;
        }
        const id = uuidv4();
        stmt.run(id, r.name, r.address ?? null, r.latitude ?? null, r.longitude ?? null, radius);
        imported.push(id);
      }
    } else if (entity === 'suppliers') {
      const stmt = db.prepare(`
        INSERT OR IGNORE INTO suppliers (id, name, contact_name, contact_email, contact_phone, address, payment_terms, credit_limit, is_active)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)
      `);
      for (let i = 0; i < records.length; i++) {
        const r = records[i] as { name?: string; contact_name?: string; contact_email?: string; contact_phone?: string; address?: string; payment_terms?: string; credit_limit?: number };
        if (!r.name) { skipped.push({ index: i, reason: 'name is required' }); continue; }
        const id = uuidv4();
        stmt.run(id, r.name, r.contact_name ?? null, r.contact_email ?? null, r.contact_phone ?? null, r.address ?? null, r.payment_terms ?? 'net30', r.credit_limit ?? 25000);
        imported.push(id);
      }
    } else if (entity === 'tags') {
      const stmt = db.prepare(`
        INSERT OR IGNORE INTO tag_definitions (id, name, color, category, is_active)
        VALUES (?, ?, ?, ?, 1)
      `);
      for (let i = 0; i < records.length; i++) {
        const r = records[i] as { name?: string; color?: string; category?: string };
        if (!r.name) { skipped.push({ index: i, reason: 'name is required' }); continue; }
        const id = uuidv4();
        stmt.run(id, r.name, r.color ?? null, r.category ?? null);
        imported.push(id);
      }
    } else if (entity === 'users') {
      return next(createError('User import via this endpoint is not supported; use POST /api/auth/register', 400, 'NOT_SUPPORTED'));
    }

    auditService.log('settings.import.completed', req.user!.userId, entity, { entity, importedCount: imported.length, skippedCount: skipped.length });

    res.json({
      success: true,
      data: { entity, importedCount: imported.length, skippedCount: skipped.length, importedIds: imported, skipped },
    });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// BACKUP / RESTORE
// ════════════════════════════════════════════════════════════════════════════

// POST /api/backup
router.post('/backup', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const backupDir = process.env.BACKUP_DIR || path.join(process.cwd(), 'backups');

    if (!fs.existsSync(backupDir)) {
      fs.mkdirSync(backupDir, { recursive: true });
    }

    const timestamp = new Date().toISOString().replace(/[:.]/g, '-');
    const backupFilename = `meridianops-backup-${timestamp}.db`;
    const backupPath = path.join(backupDir, backupFilename);

    // Use better-sqlite3's built-in backup API
    db.backup(backupPath).then(() => {
      const stats = fs.statSync(backupPath);

      auditService.log('settings.backup.created', req.user!.userId, backupFilename, { path: backupPath, sizeBytes: stats.size });

      res.json({
        success: true,
        message: 'Backup created successfully',
        data: {
          filename: backupFilename,
          path: backupPath,
          sizeBytes: stats.size,
          createdAt: new Date().toISOString(),
        },
      });
    }).catch((err: Error) => {
      next(createError(`Backup failed: ${err.message}`, 500, 'BACKUP_FAILED'));
    });
  } catch (err) { next(err); }
});

// POST /api/restore
router.post('/restore', authorize(['admin']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const { filename } = req.body as { filename: string };

    if (!filename) return next(createError('filename is required', 400, 'VALIDATION_ERROR'));

    // Sanitize: only allow basename, no path traversal
    const safeFilename = path.basename(filename);
    if (safeFilename !== filename) {
      return next(createError('Invalid filename: path traversal not allowed', 400, 'VALIDATION_ERROR'));
    }

    const backupDir = process.env.BACKUP_DIR || path.join(process.cwd(), 'backups');
    const backupPath = path.join(backupDir, safeFilename);

    if (!fs.existsSync(backupPath)) {
      return next(createError(`Backup file not found: ${safeFilename}`, 404, 'NOT_FOUND'));
    }

    // Validate it's a SQLite file (starts with SQLite magic bytes)
    const fd = fs.openSync(backupPath, 'r');
    const magic = Buffer.alloc(16);
    fs.readSync(fd, magic, 0, 16, 0);
    fs.closeSync(fd);

    if (!magic.toString('utf8').startsWith('SQLite format 3')) {
      return next(createError('The specified file does not appear to be a valid SQLite database', 400, 'INVALID_BACKUP'));
    }

    // Use better-sqlite3 restore (copy file)
    const dbPath = process.env.DB_PATH || path.join(process.cwd(), 'data', 'meridianops.db');
    const restoreBackupOfCurrent = dbPath + `.pre-restore-${Date.now()}.bak`;

    // Backup current DB before overwriting
    fs.copyFileSync(dbPath, restoreBackupOfCurrent);

    try {
      fs.copyFileSync(backupPath, dbPath);
    } catch (copyErr) {
      // Attempt rollback
      fs.copyFileSync(restoreBackupOfCurrent, dbPath);
      return next(createError(`Restore failed, rolled back: ${(copyErr as Error).message}`, 500, 'RESTORE_FAILED'));
    }

    writeAudit(req.user!.userId, 'settings.restore.completed', safeFilename, {});

    res.json({
      success: true,
      message: 'Database restored. Server restart may be required to reload the new database.',
      data: { restoredFrom: safeFilename, currentDbBackup: path.basename(restoreBackupOfCurrent) },
    });
  } catch (err) { next(err); }
});

export default router;
