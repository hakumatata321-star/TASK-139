import { Router, Request, Response, NextFunction } from 'express';
import { v4 as uuidv4 } from 'uuid';
import { stringify } from 'csv-stringify/sync';
import { getDb } from '../database';
import { authenticate, authorize, JwtPayload } from '../middleware/auth';
import { createError } from '../middleware/errorHandler';

const router = Router();

// All course routes require authentication
router.use(authenticate);

// ─── Types ───────────────────────────────────────────────────────────────────

interface DbUser {
  id: string;
  role: string;
  ou?: string | null;
}

interface DbCourse {
  id: string;
  title: string;
  description: string | null;
  category: string | null;
  status?: string;
  version?: number;
  target_roles?: string | null;
  target_ous?: string | null;
  is_active: number;
  created_by: string;
  created_at: string;
  updated_at: string;
}

interface DbChapter {
  id: string;
  course_id: string;
  title: string;
  content: string | null;
  chapter_order: number;
  created_at: string;
  updated_at: string;
}

interface DbResource {
  id: string;
  chapter_id: string;
  title: string;
  resource_type: string;
  file_path: string | null;
  url: string | null;
  resource_order: number;
  created_at: string;
}

interface DbProgress {
  id: string;
  user_id: string;
  course_id: string;
  chapter_id: string | null;
  percent_complete: number;
  completed_at: string | null;
  updated_at: string;
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

function getCourseOrFail(courseId: string): DbCourse {
  const db = getDb();
  const course = db.prepare('SELECT * FROM courses WHERE id = ?').get(courseId) as DbCourse | undefined;
  if (!course) throw createError('Course not found', 404, 'NOT_FOUND');
  return course;
}

function assertCourseVisibility(course: DbCourse, user: JwtPayload): void {
  const isPrivileged = ['admin', 'manager', 'editor'].includes(user.role);

  // Archived or inactive courses are not visible to unprivileged users
  if ((course.is_active === 0 || course.status === 'archived') && !isPrivileged && course.created_by !== user.userId) {
    throw createError('Course not found', 404, 'NOT_FOUND');
  }

  // Draft courses are only visible to privileged users and the author
  if (course.status === 'draft' && !isPrivileged && course.created_by !== user.userId) {
    throw createError('Course not found', 404, 'NOT_FOUND');
  }

  // Published courses: enforce target_roles and target_ous scope for unprivileged users
  if (course.status === 'published' && course.is_active === 1 && !isPrivileged) {
    if (course.target_roles) {
      try {
        const roles = JSON.parse(course.target_roles) as string[];
        if (roles.length > 0 && !roles.includes(user.role)) {
          throw createError('Course not found', 404, 'NOT_FOUND');
        }
      } catch (e) {
        if ((e as { code?: string }).code === 'NOT_FOUND') throw e;
        // malformed JSON — do not block
      }
    }

    if (course.target_ous) {
      try {
        const ous = JSON.parse(course.target_ous) as string[];
        if (ous.length > 0 && (!user.ou || !ous.includes(user.ou))) {
          throw createError('Course not found', 404, 'NOT_FOUND');
        }
      } catch (e) {
        if ((e as { code?: string }).code === 'NOT_FOUND') throw e;
        // malformed JSON — do not block
      }
    }
  }
}

function getChaptersWithResources(courseId: string): Array<DbChapter & { resources: DbResource[] }> {
  const db = getDb();
  const chapters = db.prepare('SELECT * FROM chapters WHERE course_id = ? ORDER BY chapter_order').all(courseId) as DbChapter[];
  return chapters.map(ch => {
    const resources = db.prepare('SELECT * FROM resources WHERE chapter_id = ? ORDER BY resource_order').all(ch.id) as DbResource[];
    return { ...ch, resources };
  });
}

// ─── GET /api/courses ─────────────────────────────────────────────────────────

router.get('/', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const user = req.user!;

    const { status, category, page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];

    // Non-admins only see active, published courses
    if (!['admin', 'manager', 'editor'].includes(user.role)) {
      where += ' AND is_active = 1 AND status = \'published\'';
    }

    if (status) {
      where += ' AND status = ?';
      params.push(status);
    }

    if (category) {
      where += ' AND category = ?';
      params.push(category);
    }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM courses ${where}`).get(...params) as { total: number };
    const courses = db.prepare(`SELECT * FROM courses ${where} ORDER BY created_at DESC LIMIT ? OFFSET ?`).all(...params, limitNum, offset) as DbCourse[];

    res.json({
      success: true,
      data: courses,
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

// ─── POST /api/courses ────────────────────────────────────────────────────────

router.post('/', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const { title, description, category, target_roles, target_ous } = req.body as {
      title: string;
      description?: string;
      category?: string;
      target_roles?: string[];
      target_ous?: string[];
    };

    if (!title) {
      return next(createError('title is required', 400, 'VALIDATION_ERROR'));
    }

    const db = getDb();
    const id = uuidv4();
    const now = new Date().toISOString();

    db.prepare(`
      INSERT INTO courses (id, title, description, category, status, version, target_roles, target_ous, is_active, created_by, created_at, updated_at)
      VALUES (?, ?, ?, ?, 'draft', 1, ?, ?, 1, ?, ?, ?)
    `).run(id, title, description ?? null, category ?? null, target_roles ? JSON.stringify(target_roles) : null, target_ous ? JSON.stringify(target_ous) : null, req.user!.userId, now, now);

    const course = db.prepare('SELECT * FROM courses WHERE id = ?').get(id) as DbCourse;

    res.status(201).json({ success: true, data: course });
  } catch (err) {
    next(err);
  }
});

// ─── GET /api/courses/:id ─────────────────────────────────────────────────────

router.get('/:id', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    assertCourseVisibility(course, req.user!);
    const chapters = getChaptersWithResources(course.id);

    res.json({ success: true, data: { ...course, chapters } });
  } catch (err) {
    next(err);
  }
});

// ─── PUT /api/courses/:id ─────────────────────────────────────────────────────

router.put('/:id', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    const user = req.user!;
    if (user.role !== 'admin' && course.created_by !== user.userId) {
      return next(createError('Forbidden: you are not the course author', 403, 'FORBIDDEN'));
    }
    const db = getDb();

    const { title, description, category, target_roles, target_ous } = req.body as {
      title?: string;
      description?: string;
      category?: string;
      target_roles?: string[];
      target_ous?: string[];
    };

    const newTitle = title ?? course.title;
    const newDescription = description !== undefined ? description : course.description;
    const newCategory = category !== undefined ? category : course.category;
    const newTargetRoles = target_roles !== undefined ? JSON.stringify(target_roles) : course.target_roles ?? null;
    const newTargetOus = target_ous !== undefined ? JSON.stringify(target_ous) : course.target_ous ?? null;

    db.prepare(`
      UPDATE courses SET title = ?, description = ?, category = ?, target_roles = ?, target_ous = ?, updated_at = datetime('now') WHERE id = ?
    `).run(newTitle, newDescription, newCategory, newTargetRoles, newTargetOus, course.id);

    const updated = db.prepare('SELECT * FROM courses WHERE id = ?').get(course.id) as DbCourse;
    res.json({ success: true, data: updated });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/courses/:id/publish ───────────────────────────────────────────

router.post('/:id/publish', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    const user = req.user!;
    if (user.role !== 'admin' && course.created_by !== user.userId) {
      return next(createError('Forbidden: you are not the course author', 403, 'FORBIDDEN'));
    }
    const db = getDb();

    if (course.is_active === 0) {
      return next(createError('Cannot publish an archived course', 409, 'INVALID_STATE'));
    }

    // Snapshot into course_versions if table exists (schema may use it)
    const versionCount = (db.prepare('SELECT COUNT(*) as c FROM sqlite_master WHERE type=\'table\' AND name=\'course_versions\'').get() as { c: number }).c;
    const currentVersion = (course as unknown as Record<string, unknown>).version as number | undefined ?? 1;
    const nextVersion = currentVersion + 1;

    if (versionCount > 0) {
      const chapters = getChaptersWithResources(course.id);
      db.prepare(`
        INSERT OR IGNORE INTO course_versions (id, course_id, version, snapshot, changed_by, changed_at)
        VALUES (?, ?, ?, ?, ?, datetime('now'))
      `).run(uuidv4(), course.id, nextVersion, JSON.stringify({ ...course, chapters }), req.user!.userId);
    }

    db.prepare("UPDATE courses SET is_active = 1, status = 'published', updated_at = datetime('now') WHERE id = ?").run(course.id);

    res.json({ success: true, message: 'Course published', data: { courseId: course.id, version: nextVersion } });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/courses/:id/archive ───────────────────────────────────────────

router.post('/:id/archive', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    const user = req.user!;
    if (user.role !== 'admin' && course.created_by !== user.userId) {
      return next(createError('Forbidden: you are not the course author', 403, 'FORBIDDEN'));
    }
    const db = getDb();

    db.prepare("UPDATE courses SET is_active = 0, status = 'archived', updated_at = datetime('now') WHERE id = ?").run(course.id);

    res.json({ success: true, message: 'Course archived', data: { courseId: course.id } });
  } catch (err) {
    next(err);
  }
});

// ─── GET /api/courses/:id/versions ───────────────────────────────────────────

router.get('/:id/versions', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    assertCourseVisibility(course, req.user!);
    const db = getDb();

    // Check if course_versions table exists
    const tableExists = (db.prepare('SELECT COUNT(*) as c FROM sqlite_master WHERE type=\'table\' AND name=\'course_versions\'').get() as { c: number }).c > 0;
    if (!tableExists) {
      res.json({ success: true, data: [] });
      return;
    }

    const versions = db.prepare(`
      SELECT cv.id, cv.course_id, cv.version, cv.changed_by, cv.changed_at,
             u.username as changed_by_username
      FROM course_versions cv
      LEFT JOIN users u ON cv.changed_by = u.id
      WHERE cv.course_id = ?
      ORDER BY cv.version DESC
    `).all(req.params.id) as unknown[];

    res.json({ success: true, data: versions });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/courses/:id/chapters ──────────────────────────────────────────

router.post('/:id/chapters', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    const user = req.user!;
    if (user.role !== 'admin' && course.created_by !== user.userId) {
      return next(createError('Forbidden: you are not the course author', 403, 'FORBIDDEN'));
    }
    const db = getDb();

    const { title, content, chapter_order } = req.body as {
      title: string;
      content?: string;
      chapter_order?: number;
    };

    if (!title) {
      return next(createError('title is required', 400, 'VALIDATION_ERROR'));
    }

    const maxOrder = db.prepare('SELECT MAX(chapter_order) as max FROM chapters WHERE course_id = ?').get(course.id) as { max: number | null };
    const order = chapter_order ?? (maxOrder.max !== null ? maxOrder.max + 1 : 0);

    const id = uuidv4();
    db.prepare(`
      INSERT INTO chapters (id, course_id, title, content, chapter_order, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, datetime('now'), datetime('now'))
    `).run(id, course.id, title, content ?? null, order);

    const chapter = db.prepare('SELECT * FROM chapters WHERE id = ?').get(id) as DbChapter;

    res.status(201).json({ success: true, data: chapter });
  } catch (err) {
    next(err);
  }
});

// ─── PUT /api/courses/:id/chapters/:chapterId ────────────────────────────────

router.put('/:id/chapters/:chapterId', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    const user = req.user!;
    if (user.role !== 'admin' && course.created_by !== user.userId) {
      return next(createError('Forbidden: you are not the course author', 403, 'FORBIDDEN'));
    }
    const db = getDb();

    const chapter = db.prepare('SELECT * FROM chapters WHERE id = ? AND course_id = ?').get(req.params.chapterId, req.params.id) as DbChapter | undefined;
    if (!chapter) {
      return next(createError('Chapter not found', 404, 'NOT_FOUND'));
    }

    const { title, content, chapter_order } = req.body as {
      title?: string;
      content?: string;
      chapter_order?: number;
    };

    const newTitle = title ?? chapter.title;
    const newContent = content !== undefined ? content : chapter.content;
    const newOrder = chapter_order !== undefined ? chapter_order : chapter.chapter_order;

    db.prepare(`
      UPDATE chapters SET title = ?, content = ?, chapter_order = ?, updated_at = datetime('now') WHERE id = ?
    `).run(newTitle, newContent, newOrder, chapter.id);

    const updated = db.prepare('SELECT * FROM chapters WHERE id = ?').get(chapter.id) as DbChapter;
    res.json({ success: true, data: updated });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/courses/:id/chapters/:chapterId/resources ─────────────────────

router.post('/:id/chapters/:chapterId/resources', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    getCourseOrFail(req.params.id);
    const db = getDb();

    const chapter = db.prepare('SELECT * FROM chapters WHERE id = ? AND course_id = ?').get(req.params.chapterId, req.params.id) as DbChapter | undefined;
    if (!chapter) {
      return next(createError('Chapter not found', 404, 'NOT_FOUND'));
    }

    const { title, resource_type, url, file_path, resource_order } = req.body as {
      title: string;
      resource_type: string;
      url?: string;
      file_path?: string;
      resource_order?: number;
    };

    if (!title || !resource_type) {
      return next(createError('title and resource_type are required', 400, 'VALIDATION_ERROR'));
    }

    const maxOrder = db.prepare('SELECT MAX(resource_order) as max FROM resources WHERE chapter_id = ?').get(chapter.id) as { max: number | null };
    const order = resource_order ?? (maxOrder.max !== null ? maxOrder.max + 1 : 0);

    const id = uuidv4();
    db.prepare(`
      INSERT INTO resources (id, chapter_id, title, resource_type, file_path, url, resource_order, created_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, datetime('now'))
    `).run(id, chapter.id, title, resource_type, file_path ?? null, url ?? null, order);

    const resource = db.prepare('SELECT * FROM resources WHERE id = ?').get(id) as DbResource;

    res.status(201).json({ success: true, data: resource });
  } catch (err) {
    next(err);
  }
});

// ─── GET /api/courses/:id/progress ───────────────────────────────────────────

router.get('/:id/progress', (req: Request, res: Response, next: NextFunction): void => {
  try {
    const course = getCourseOrFail(req.params.id);
    assertCourseVisibility(course, req.user!);
    const db = getDb();
    const userId = req.user!.userId;

    // Admins can view any user's progress via ?userId=
    const targetUserId = (['admin', 'manager'].includes(req.user!.role) && req.query.userId)
      ? String(req.query.userId)
      : userId;

    const progress = db.prepare(`
      SELECT cp.*, u.username
      FROM course_progress cp
      LEFT JOIN users u ON cp.user_id = u.id
      WHERE cp.course_id = ? AND cp.user_id = ?
    `).get(req.params.id, targetUserId) as (DbProgress & { username: string }) | undefined;

    res.json({ success: true, data: progress ?? null });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/courses/:id/progress ──────────────────────────────────────────

router.post('/:id/progress', (req: Request, res: Response, next: NextFunction): void => {
  try {
    getCourseOrFail(req.params.id);
    const db = getDb();
    const userId = req.user!.userId;

    const { chapter_id, percent_complete } = req.body as {
      chapter_id?: string;
      percent_complete: number;
    };

    if (percent_complete === undefined || percent_complete < 0 || percent_complete > 100) {
      return next(createError('percent_complete must be between 0 and 100', 400, 'VALIDATION_ERROR'));
    }

    const tableExists = (db.prepare('SELECT COUNT(*) as c FROM sqlite_master WHERE type=\'table\' AND name=\'course_progress\'').get() as { c: number }).c > 0;

    if (!tableExists) {
      // Fall back to analytics_events to record progress
      db.prepare(`
        INSERT INTO analytics_events (id, event_name, user_id, properties, occurred_at)
        VALUES (?, 'course.progress', ?, ?, datetime('now'))
      `).run(uuidv4(), userId, JSON.stringify({ course_id: req.params.id, chapter_id, percent_complete }));

      res.json({ success: true, message: 'Progress recorded' });
      return;
    }

    const completedAt = percent_complete >= 100 ? new Date().toISOString() : null;
    const id = uuidv4();

    db.prepare(`
      INSERT INTO course_progress (id, user_id, course_id, chapter_id, percent_complete, completed_at, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, datetime('now'))
      ON CONFLICT(user_id, course_id) DO UPDATE SET
        chapter_id = excluded.chapter_id,
        percent_complete = excluded.percent_complete,
        completed_at = COALESCE(excluded.completed_at, course_progress.completed_at),
        updated_at = datetime('now')
    `).run(id, userId, req.params.id, chapter_id ?? null, percent_complete, completedAt);

    const progress = db.prepare('SELECT * FROM course_progress WHERE user_id = ? AND course_id = ?').get(userId, req.params.id) as DbProgress;

    res.json({ success: true, data: progress });
  } catch (err) {
    next(err);
  }
});

export default router;
