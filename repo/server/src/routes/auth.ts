import { Router, Request, Response, NextFunction } from 'express';
import crypto from 'crypto';
import { getDb } from '../database';
import { authenticate } from '../middleware/auth';
import { createError } from '../middleware/errorHandler';
import * as authService from '../services/authService';
import * as auditService from '../services/auditService';

const router = Router();

// ─── POST /api/auth/register ─────────────────────────────────────────────────

router.post('/register', async (req: Request, res: Response, next: NextFunction): Promise<void> => {
  try {
    const { username, password, securityQuestions } = req.body as {
      username: string;
      password: string;
      securityQuestions: Array<{ question: string; answer: string }>;
    };

    if (!username || !password) {
      return next(createError('username and password are required', 400, 'VALIDATION_ERROR'));
    }

    if (!Array.isArray(securityQuestions) || securityQuestions.length !== 3) {
      return next(createError('Exactly 3 security questions are required', 400, 'VALIDATION_ERROR'));
    }

    for (const sq of securityQuestions) {
      if (!sq.question || !sq.answer) {
        return next(createError('Each security question must have a question and answer', 400, 'VALIDATION_ERROR'));
      }
    }

    const assignedRole = 'employee';

    const result = await authService.register(username, password, securityQuestions, assignedRole);

    auditService.log('user.registered', null, result.userId, { username, role: assignedRole });

    res.status(201).json({
      success: true,
      message: 'User registered successfully',
      data: { id: result.userId, username: result.username, role: result.role },
    });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/auth/login ─────────────────────────────────────────────────────

router.post('/login', async (req: Request, res: Response, next: NextFunction): Promise<void> => {
  try {
    const { username, password } = req.body as { username: string; password: string };

    if (!username || !password) {
      return next(createError('username and password are required', 400, 'VALIDATION_ERROR'));
    }

    const result = await authService.login(username, password);
    auditService.log('auth.login_success', result.userId, result.userId, { username });

    res.json({
      success: true,
      data: {
        token: result.token,
        expiresIn: result.expiresIn,
        user: { id: result.userId, username: result.username, role: result.role },
      },
    });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/auth/forgot-password ──────────────────────────────────────────

router.post('/forgot-password', async (req: Request, res: Response, next: NextFunction): Promise<void> => {
  try {
    const { username, answers } = req.body as {
      username: string;
      answers: Array<{ question: string; answer: string }>;
    };

    if (!username || !Array.isArray(answers) || answers.length < 2) {
      return next(createError('username and at least 2 security question answers are required', 400, 'VALIDATION_ERROR'));
    }

    // Intentionally vague to avoid user enumeration
    let verified = false;
    let userId: string | null = null;

    const db = getDb();
    const user = db.prepare('SELECT id, is_active FROM users WHERE username = ?').get(username) as {
      id: string;
      is_active: number;
    } | undefined;

    if (user && user.is_active) {
      userId = user.id;
      try {
        verified = await authService.validateSecurityAnswers(username, answers);
      } catch {
        verified = false;
      }
    }

    if (!verified || !userId) {
      auditService.log('auth.forgot_password_failed', userId, userId, { username });
      return next(createError('Security question verification failed', 400, 'VERIFICATION_FAILED'));
    }

    // Generate a short-lived reset token
    const resetToken = crypto.randomBytes(32).toString('hex');
    const expiresAt = new Date(Date.now() + 15 * 60 * 1000).toISOString();

    db.prepare(`
      INSERT OR REPLACE INTO system_config (key, value, updated_at)
      VALUES (?, ?, datetime('now'))
    `).run(`reset_token:${userId}`, JSON.stringify({ token: resetToken, expiresAt }));

    auditService.log('auth.forgot_password_success', userId, userId, {});

    res.json({
      success: true,
      message: 'Security questions verified successfully',
      data: { resetToken, expiresAt },
    });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/auth/change-password ──────────────────────────────────────────

router.post('/change-password', authenticate, async (req: Request, res: Response, next: NextFunction): Promise<void> => {
  try {
    const { currentPassword, newPassword, resetToken } = req.body as {
      currentPassword?: string;
      newPassword: string;
      resetToken?: string;
    };

    if (!newPassword) {
      return next(createError('newPassword is required', 400, 'VALIDATION_ERROR'));
    }

    const userId = req.user!.userId;
    const db = getDb();

    if (resetToken) {
      // Verify reset token
      const configRow = db.prepare('SELECT value FROM system_config WHERE key = ?').get(`reset_token:${userId}`) as { value: string } | undefined;
      if (!configRow) {
        return next(createError('Invalid or expired reset token', 400, 'INVALID_RESET_TOKEN'));
      }
      const { token: storedToken, expiresAt } = JSON.parse(configRow.value) as { token: string; expiresAt: string };
      if (storedToken !== resetToken || new Date(expiresAt) < new Date()) {
        return next(createError('Invalid or expired reset token', 400, 'INVALID_RESET_TOKEN'));
      }

      // Consume the reset token
      db.prepare('DELETE FROM system_config WHERE key = ?').run(`reset_token:${userId}`);

      await authService.resetPassword(userId, newPassword);
    } else if (currentPassword) {
      await authService.changePassword(userId, currentPassword, newPassword);
    } else {
      return next(createError('Either currentPassword or resetToken is required', 400, 'VALIDATION_ERROR'));
    }

    auditService.log('auth.password_changed', userId, userId, {});
    res.json({ success: true, message: 'Password changed successfully' });
  } catch (err) {
    next(err);
  }
});

// ─── POST /api/auth/step-up ───────────────────────────────────────────────────

router.post('/step-up', authenticate, async (req: Request, res: Response, next: NextFunction): Promise<void> => {
  try {
    const { password } = req.body as { password: string };

    if (!password) {
      return next(createError('password is required for step-up validation', 400, 'VALIDATION_ERROR'));
    }

    const userId = req.user!.userId;

    // Re-authenticate by attempting login with the user's known username
    const db = getDb();
    const user = db.prepare('SELECT username, is_active FROM users WHERE id = ?').get(userId) as {
      username: string;
      is_active: number;
    } | undefined;

    if (!user || !user.is_active) {
      return next(createError('User not found or inactive', 403, 'FORBIDDEN'));
    }

    try {
      await authService.login(user.username, password);
    } catch {
      auditService.log('auth.step_up_failed', userId, userId, {});
      return next(createError('Step-up authentication failed: incorrect password', 401, 'STEP_UP_FAILED'));
    }

    // Issue a short-lived step-up token
    const stepUpToken = crypto.randomBytes(32).toString('hex');
    const expiresAt = new Date(Date.now() + 2 * 60 * 1000).toISOString();

    db.prepare(`
      INSERT OR REPLACE INTO system_config (key, value, updated_at)
      VALUES (?, ?, datetime('now'))
    `).run(`stepup_token:${userId}`, JSON.stringify({ token: stepUpToken, expiresAt }));

    auditService.log('auth.step_up_success', userId, userId, {});

    res.json({
      success: true,
      message: 'Step-up authentication successful',
      data: { stepUpToken, expiresAt },
    });
  } catch (err) {
    next(err);
  }
});

export default router;
