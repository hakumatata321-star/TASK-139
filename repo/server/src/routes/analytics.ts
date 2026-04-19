import { Router, Request, Response, NextFunction } from 'express';
import { v4 as uuidv4 } from 'uuid';
import { stringify } from 'csv-stringify/sync';
import { getDb } from '../database';
import { authenticate, authorize } from '../middleware/auth';
import { createError } from '../middleware/errorHandler';

const router = Router();

router.use(authenticate);

// ─── Types ────────────────────────────────────────────────────────────────────

interface DashboardMetrics {
  period: { from: string; to: string };
  userGrowth: {
    totalUsers: number;
    newUsersThisPeriod: number;
    activeUsersThisPeriod: number;
  };
  courseMetrics: {
    totalCourses: number;
    activeCourses: number;
    totalPageReads: number;
    courseReadsThisPeriod: number;
    avgCompletionRate: number | null;
  };
  clockInVolume: {
    totalClockIns: number;
    clockInsThisPeriod: number;
    highRiskThisPeriod: number;
    pendingReview: number;
  };
  topCourses: Array<{ courseId: string; title: string; reads: number }>;
}

interface CourseMetrics {
  courseId: string;
  title: string;
  totalReads: number;
  uniqueReaders: number;
  avgProgress: number | null;
  completions: number;
  completionRate: number | null;
  eventBreakdown: Record<string, number>;
}

interface FunnelStage {
  stage: string;
  count: number;
  conversionRate: number | null;
}

// ─── Helper: build date clause ────────────────────────────────────────────────

function buildDateRange(from?: string, to?: string): { fromDate: string; toDate: string } {
  const today = new Date();
  const fromDate = from ?? new Date(today.getFullYear(), today.getMonth(), 1).toISOString().split('T')[0];
  const toDate = to ?? today.toISOString().split('T')[0];
  return { fromDate, toDate };
}

// ─── GET /api/analytics/dashboard ────────────────────────────────────────────

router.get('/dashboard', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { from, to } = req.query as Record<string, string>;
    const { fromDate, toDate } = buildDateRange(from, to);

    // User growth
    const totalUsers = (db.prepare('SELECT COUNT(*) as c FROM users').get() as { c: number }).c;
    const newUsersThisPeriod = (db.prepare(`
      SELECT COUNT(*) as c FROM users WHERE created_at >= ? AND created_at <= ?
    `).get(fromDate, toDate + ' 23:59:59') as { c: number }).c;

    // Active users: had any analytics event in period
    const activeUsersThisPeriod = (db.prepare(`
      SELECT COUNT(DISTINCT user_id) as c FROM analytics_events
      WHERE occurred_at >= ? AND occurred_at <= ? AND user_id IS NOT NULL
    `).get(fromDate, toDate + ' 23:59:59') as { c: number }).c;

    // Course metrics
    const totalCourses = (db.prepare('SELECT COUNT(*) as c FROM courses').get() as { c: number }).c;
    const activeCourses = (db.prepare('SELECT COUNT(*) as c FROM courses WHERE is_active = 1').get() as { c: number }).c;

    const totalPageReads = (db.prepare(`
      SELECT COUNT(*) as c FROM analytics_events WHERE event_name = 'course.page_read'
    `).get() as { c: number }).c;

    const courseReadsThisPeriod = (db.prepare(`
      SELECT COUNT(*) as c FROM analytics_events
      WHERE event_name = 'course.page_read' AND occurred_at >= ? AND occurred_at <= ?
    `).get(fromDate, toDate + ' 23:59:59') as { c: number }).c;

    // Average completion (from course_progress if it exists)
    let avgCompletionRate: number | null = null;
    const cpExists = (db.prepare("SELECT COUNT(*) as c FROM sqlite_master WHERE type='table' AND name='course_progress'").get() as { c: number }).c > 0;
    if (cpExists) {
      const avgRow = db.prepare('SELECT AVG(percent_complete) as avg FROM course_progress').get() as { avg: number | null };
      avgCompletionRate = avgRow.avg !== null ? Math.round(avgRow.avg) : null;
    }

    // Clock-in volume
    const totalClockIns = (db.prepare('SELECT COUNT(*) as c FROM clock_ins').get() as { c: number }).c;
    const clockInsThisPeriod = (db.prepare(`
      SELECT COUNT(*) as c FROM clock_ins WHERE clock_in_at >= ? AND clock_in_at <= ?
    `).get(fromDate, toDate + ' 23:59:59') as { c: number }).c;

    // High-risk: notes JSON has riskScore >= 2
    const allClockInsInPeriod = db.prepare(`
      SELECT notes FROM clock_ins WHERE clock_in_at >= ? AND clock_in_at <= ? AND notes IS NOT NULL
    `).all(fromDate, toDate + ' 23:59:59') as Array<{ notes: string }>;

    let highRiskThisPeriod = 0;
    let pendingReview = 0;
    for (const row of allClockInsInPeriod) {
      try {
        const data = JSON.parse(row.notes) as { riskScore?: number; status?: string };
        if ((data.riskScore ?? 0) >= 2) highRiskThisPeriod++;
        if (data.status === 'pending_review') pendingReview++;
      } catch { /* ignore */ }
    }

    // Also count all-time pending (in case they span dates)
    const allPendingNotes = db.prepare("SELECT notes FROM clock_ins WHERE notes IS NOT NULL").all() as Array<{ notes: string }>;
    let totalPending = 0;
    for (const row of allPendingNotes) {
      try {
        const data = JSON.parse(row.notes) as { status?: string };
        if (data.status === 'pending_review') totalPending++;
      } catch { /* ignore */ }
    }

    // Top courses by reads
    const topCoursesRows = db.prepare(`
      SELECT ae.properties, COUNT(*) as reads
      FROM analytics_events ae
      WHERE ae.event_name = 'course.page_read' AND ae.properties IS NOT NULL
      GROUP BY ae.properties
      ORDER BY reads DESC
      LIMIT 5
    `).all() as Array<{ properties: string; reads: number }>;

    const topCourses: DashboardMetrics['topCourses'] = [];
    for (const row of topCoursesRows) {
      try {
        const props = JSON.parse(row.properties) as { course_id?: string };
        if (props.course_id) {
          const course = db.prepare('SELECT id, title FROM courses WHERE id = ?').get(props.course_id) as { id: string; title: string } | undefined;
          if (course) {
            topCourses.push({ courseId: course.id, title: course.title, reads: row.reads });
          }
        }
      } catch { /* ignore */ }
    }

    const metrics: DashboardMetrics = {
      period: { from: fromDate, to: toDate },
      userGrowth: { totalUsers, newUsersThisPeriod, activeUsersThisPeriod },
      courseMetrics: { totalCourses, activeCourses, totalPageReads, courseReadsThisPeriod, avgCompletionRate },
      clockInVolume: { totalClockIns, clockInsThisPeriod, highRiskThisPeriod, pendingReview: totalPending },
      topCourses,
    };

    res.json({ success: true, data: metrics });
  } catch (err) { next(err); }
});

// ─── GET /api/analytics/courses/:id/metrics ───────────────────────────────────

router.get('/courses/:id/metrics', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const courseId = req.params.id;

    const course = db.prepare('SELECT id, title FROM courses WHERE id = ?').get(courseId) as { id: string; title: string } | undefined;
    if (!course) return next(createError('Course not found', 404, 'NOT_FOUND'));

    const { from, to } = req.query as Record<string, string>;
    const { fromDate, toDate } = buildDateRange(from, to);

    // All analytics events for this course
    const events = db.prepare(`
      SELECT event_name, user_id, properties
      FROM analytics_events
      WHERE properties LIKE ? AND occurred_at >= ? AND occurred_at <= ?
    `).all(`%"course_id":"${courseId}"%`, fromDate, toDate + ' 23:59:59') as Array<{
      event_name: string;
      user_id: string | null;
      properties: string | null;
    }>;

    const eventBreakdown: Record<string, number> = {};
    const uniqueReaders = new Set<string>();

    for (const ev of events) {
      eventBreakdown[ev.event_name] = (eventBreakdown[ev.event_name] ?? 0) + 1;
      if (ev.user_id && ev.event_name === 'course.page_read') {
        uniqueReaders.add(ev.user_id);
      }
    }

    const totalReads = eventBreakdown['course.page_read'] ?? 0;

    // Progress from course_progress if table exists
    let avgProgress: number | null = null;
    let completions = 0;
    let completionRate: number | null = null;

    const cpExists = (db.prepare("SELECT COUNT(*) as c FROM sqlite_master WHERE type='table' AND name='course_progress'").get() as { c: number }).c > 0;
    if (cpExists) {
      const progressRows = db.prepare('SELECT percent_complete, completed_at FROM course_progress WHERE course_id = ?').all(courseId) as Array<{ percent_complete: number; completed_at: string | null }>;
      if (progressRows.length > 0) {
        const sum = progressRows.reduce((acc, r) => acc + r.percent_complete, 0);
        avgProgress = Math.round(sum / progressRows.length);
        completions = progressRows.filter(r => r.completed_at !== null || r.percent_complete >= 100).length;
        completionRate = Math.round((completions / progressRows.length) * 100);
      }
    }

    const metrics: CourseMetrics = {
      courseId: course.id,
      title: course.title,
      totalReads,
      uniqueReaders: uniqueReaders.size,
      avgProgress,
      completions,
      completionRate,
      eventBreakdown,
    };

    res.json({ success: true, data: metrics });
  } catch (err) { next(err); }
});

// ─── GET /api/analytics/engagement-funnel ────────────────────────────────────

router.get('/engagement-funnel', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { from, to } = req.query as Record<string, string>;
    const { fromDate, toDate } = buildDateRange(from, to);

    const dateFilter = 'occurred_at >= ? AND occurred_at <= ?';
    const dateParams = [fromDate, toDate + ' 23:59:59'];

    const registered = (db.prepare(`SELECT COUNT(*) as c FROM users WHERE created_at >= ? AND created_at <= ?`).get(...dateParams) as { c: number }).c;

    const loggedIn = (db.prepare(`
      SELECT COUNT(DISTINCT user_id) as c FROM analytics_events
      WHERE event_name = 'auth.login_success' AND ${dateFilter} AND user_id IS NOT NULL
    `).get(...dateParams) as { c: number }).c;

    const courseOpened = (db.prepare(`
      SELECT COUNT(DISTINCT user_id) as c FROM analytics_events
      WHERE event_name = 'course.opened' AND ${dateFilter} AND user_id IS NOT NULL
    `).get(...dateParams) as { c: number }).c;

    const courseRead = (db.prepare(`
      SELECT COUNT(DISTINCT user_id) as c FROM analytics_events
      WHERE event_name = 'course.page_read' AND ${dateFilter} AND user_id IS NOT NULL
    `).get(...dateParams) as { c: number }).c;

    let courseCompleted = 0;
    const cpExists = (db.prepare("SELECT COUNT(*) as c FROM sqlite_master WHERE type='table' AND name='course_progress'").get() as { c: number }).c > 0;
    if (cpExists) {
      courseCompleted = (db.prepare(`
        SELECT COUNT(DISTINCT user_id) as c FROM course_progress
        WHERE completed_at IS NOT NULL AND updated_at >= ? AND updated_at <= ?
      `).get(...dateParams) as { c: number }).c;
    }

    const stages: FunnelStage[] = [
      { stage: 'registered', count: registered, conversionRate: null },
      { stage: 'logged_in', count: loggedIn, conversionRate: registered > 0 ? Math.round((loggedIn / registered) * 100) : null },
      { stage: 'course_opened', count: courseOpened, conversionRate: loggedIn > 0 ? Math.round((courseOpened / loggedIn) * 100) : null },
      { stage: 'course_page_read', count: courseRead, conversionRate: courseOpened > 0 ? Math.round((courseRead / courseOpened) * 100) : null },
      { stage: 'course_completed', count: courseCompleted, conversionRate: courseRead > 0 ? Math.round((courseCompleted / courseRead) * 100) : null },
    ];

    res.json({ success: true, data: { period: { from: fromDate, to: toDate }, stages } });
  } catch (err) { next(err); }
});

// ─── GET /api/analytics/export ───────────────────────────────────────────────

router.get('/export', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { from, to, event_type } = req.query as Record<string, string>;
    const { fromDate, toDate } = buildDateRange(from, to);

    let where = 'WHERE ae.occurred_at >= ? AND ae.occurred_at <= ?';
    const params: unknown[] = [fromDate, toDate + ' 23:59:59'];

    if (event_type) {
      where += ' AND ae.event_name = ?';
      params.push(event_type);
    }

    const rows = db.prepare(`
      SELECT ae.id, ae.event_name, ae.user_id, u.username, ae.session_id, ae.properties, ae.occurred_at
      FROM analytics_events ae
      LEFT JOIN users u ON ae.user_id = u.id
      ${where}
      ORDER BY ae.occurred_at ASC
    `).all(...params) as Array<{
      id: string;
      event_name: string;
      user_id: string | null;
      username: string | null;
      session_id: string | null;
      properties: string | null;
      occurred_at: string;
    }>;

    const csvData = rows.map(row => {
      let props: Record<string, unknown> = {};
      try { if (row.properties) props = JSON.parse(row.properties) as Record<string, unknown>; } catch { /* ignore */ }
      return {
        id: row.id,
        event_name: row.event_name,
        user_id: row.user_id ?? '',
        username: row.username ?? '',
        session_id: row.session_id ?? '',
        properties: JSON.stringify(props),
        occurred_at: row.occurred_at,
      };
    });

    const csv = stringify(csvData, {
      header: true,
      columns: ['id', 'event_name', 'user_id', 'username', 'session_id', 'properties', 'occurred_at'],
    });

    const filename = `analytics-export-${fromDate}-to-${toDate}.csv`;
    res.setHeader('Content-Type', 'text/csv');
    res.setHeader('Content-Disposition', `attachment; filename="${filename}"`);
    res.send(csv);
  } catch (err) { next(err); }
});

// ─── POST /api/analytics/event ────────────────────────────────────────────────

router.post('/event', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { event_name, session_id, properties } = req.body as {
      event_name: string;
      session_id?: string;
      properties?: Record<string, unknown>;
    };

    if (!event_name) return next(createError('event_name is required', 400, 'VALIDATION_ERROR'));

    const id = uuidv4();
    const userId = req.user!.userId;

    db.prepare(`
      INSERT INTO analytics_events (id, event_name, user_id, session_id, properties, occurred_at)
      VALUES (?, ?, ?, ?, ?, datetime('now'))
    `).run(id, event_name, userId, session_id ?? null, properties ? JSON.stringify(properties) : null);

    res.status(201).json({ success: true, data: { id, event_name, userId, occurred_at: new Date().toISOString() } });
  } catch (err) { next(err); }
});

export default router;
