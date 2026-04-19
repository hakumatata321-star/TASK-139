import { Router, Request, Response, NextFunction } from 'express';
import { getDb } from '../database';
import { authenticate, authorize } from '../middleware/auth';
import { createError } from '../middleware/errorHandler';
import { validateClockIn, recordClockIn } from '../services/clockinService';
import * as auditService from '../services/auditService';

const router = Router();

router.use(authenticate);

// ─── Types ────────────────────────────────────────────────────────────────────

interface DbClockIn {
  id: string;
  user_id: string;
  site_id: string | null;
  clock_in_at: string;
  clock_out_at: string | null;
  latitude: number | null;
  longitude: number | null;
  ip_address: string | null;
  notes: string | null;
  created_at: string;
}

// ─── POST /api/clockin ────────────────────────────────────────────────────────

router.post('/', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const { lat, lon, deviceIp, deviceFingerprint, submittedAt } = req.body as {
      lat?: number;
      lon?: number;
      deviceIp?: string;
      deviceFingerprint?: string;
      submittedAt?: string;
    };

    const userId = req.user!.userId;

    // Derive IP from request if not explicitly provided (allow spoofing in body for mobile)
    const resolvedIp =
      deviceIp ??
      (req.headers['x-forwarded-for'] as string | undefined)?.split(',')[0]?.trim() ??
      req.socket.remoteAddress ??
      '';

    const resolvedSubmittedAt = submittedAt ?? new Date().toISOString();

    // Enforce GPS policy
    const gpsDb = getDb();
    const requireGpsRow = gpsDb.prepare("SELECT value FROM system_config WHERE key = 'require_gps'").get() as { value: string } | undefined;
    const requireGps = requireGpsRow ? requireGpsRow.value === 'true' : true;

    if (requireGps && (lat === undefined || lat === null || lon === undefined || lon === null)) {
      return next(createError('GPS coordinates (lat, lon) are required for clock-in', 400, 'GPS_REQUIRED'));
    }

    const record = recordClockIn({
      userId,
      lat: lat ?? null,
      lon: lon ?? null,
      deviceIp: resolvedIp,
      deviceFingerprint: deviceFingerprint ?? '',
      submittedAt: resolvedSubmittedAt,
    });

    const statusCode = record.riskScore === 0 ? 201 : 202;

    res.status(statusCode).json({
      success: true,
      message: record.riskScore === 0
        ? 'Clock-in recorded and auto-approved'
        : 'Clock-in recorded and flagged for review',
      data: record,
    });
  } catch (err) {
    next(err);
  }
});

// ─── GET /api/clockin/history ─────────────────────────────────────────────────

router.get('/history', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const userId = req.user!.userId;

    const { from, to, page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE ci.user_id = ?';
    const params: unknown[] = [userId];

    if (from) { where += ' AND ci.clock_in_at >= ?'; params.push(from); }
    if (to)   { where += ' AND ci.clock_in_at <= ?'; params.push(to); }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM clock_ins ci ${where}`).get(...params) as { total: number };

    const records = db.prepare(`
      SELECT ci.*, s.name as site_name
      FROM clock_ins ci
      LEFT JOIN sites s ON ci.site_id = s.id
      ${where}
      ORDER BY ci.clock_in_at DESC
      LIMIT ? OFFSET ?
    `).all(...params, limitNum, offset) as Array<DbClockIn & { site_name: string | null }>;

    const enriched = records.map(r => ({
      ...r,
      riskData: r.notes ? (() => { try { return JSON.parse(r.notes!); } catch { return null; } })() : null,
    }));

    res.json({
      success: true,
      data: enriched,
      pagination: {
        total: countRow.total,
        page: pageNum,
        limit: limitNum,
        pages: Math.ceil(countRow.total / limitNum),
      },
    });
  } catch (err) {
    next(err);
  }
});

// ─── GET /api/clockin/review-queue ───────────────────────────────────────────

router.get('/review-queue', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();

    const { page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    // Pending-review records are those with risk data noting status = 'pending_review'
    // We store it in the notes JSON field
    const allRecords = db.prepare(`
      SELECT ci.*, u.username, s.name as site_name
      FROM clock_ins ci
      LEFT JOIN users u ON ci.user_id = u.id
      LEFT JOIN sites s ON ci.site_id = s.id
      WHERE ci.notes IS NOT NULL
      ORDER BY ci.clock_in_at DESC
    `).all() as Array<DbClockIn & { username: string; site_name: string | null }>;

    const pending = allRecords.filter(r => {
      if (!r.notes) return false;
      try {
        const data = JSON.parse(r.notes) as { status?: string; riskScore?: number };
        return data.status === 'pending_review';
      } catch { return false; }
    });

    const total = pending.length;
    const paginated = pending.slice(offset, offset + limitNum);

    const enriched = paginated.map(r => ({
      ...r,
      riskData: (() => { try { return JSON.parse(r.notes!); } catch { return null; } })(),
    }));

    res.json({
      success: true,
      data: enriched,
      pagination: {
        total,
        page: pageNum,
        limit: limitNum,
        pages: Math.ceil(total / limitNum),
      },
    });
  } catch (err) {
    next(err);
  }
});

// ─── GET /api/clockin/:id ─────────────────────────────────────────────────────

router.get('/:id', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const user = req.user!;

    const record = db.prepare(`
      SELECT ci.*, u.username, s.name as site_name
      FROM clock_ins ci
      LEFT JOIN users u ON ci.user_id = u.id
      LEFT JOIN sites s ON ci.site_id = s.id
      WHERE ci.id = ?
    `).get(req.params.id) as (DbClockIn & { username: string; site_name: string | null }) | undefined;

    if (!record) {
      return next(createError('Clock-in record not found', 404, 'NOT_FOUND'));
    }

    // Non-admins can only view their own records
    if (!['admin', 'manager'].includes(user.role) && record.user_id !== user.userId) {
      return next(createError('Access denied', 403, 'FORBIDDEN'));
    }

    const enriched = {
      ...record,
      riskData: record.notes ? (() => { try { return JSON.parse(record.notes!); } catch { return null; } })() : null,
    };

    res.json({ success: true, data: enriched });
  } catch (err) {
    next(err);
  }
});

// ─── PUT /api/clockin/:id/review ─────────────────────────────────────────────

router.put('/:id/review', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { action, note } = req.body as { action: 'approve' | 'reject'; note?: string };

    if (!['approve', 'reject'].includes(action)) {
      return next(createError('action must be "approve" or "reject"', 400, 'VALIDATION_ERROR'));
    }

    const record = db.prepare('SELECT * FROM clock_ins WHERE id = ?').get(req.params.id) as DbClockIn | undefined;
    if (!record) {
      return next(createError('Clock-in record not found', 404, 'NOT_FOUND'));
    }

    let currentData: Record<string, unknown> = {};
    try { currentData = record.notes ? JSON.parse(record.notes) as Record<string, unknown> : {}; } catch { /* ignore */ }

    const newStatus = action === 'approve' ? 'approved' : 'rejected';
    currentData.status = newStatus;
    currentData.reviewed_by = req.user!.userId;
    currentData.reviewed_at = new Date().toISOString();
    if (note) currentData.review_note = note;

    db.prepare("UPDATE clock_ins SET notes = ? WHERE id = ?")
      .run(JSON.stringify(currentData), record.id);

    auditService.log('clockin.reviewed', req.user!.userId, record.id, { action, note });

    res.json({
      success: true,
      message: `Clock-in ${newStatus}`,
      data: { id: record.id, status: newStatus },
    });
  } catch (err) {
    next(err);
  }
});

export default router;
