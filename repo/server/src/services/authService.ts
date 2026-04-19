import bcrypt from 'bcryptjs';
import { v4 as uuidv4 } from 'uuid';
import { getDb } from '../database';
import { generateToken } from '../middleware/auth';

export interface SecurityQuestion {
  question: string;
  answer: string;
}

export interface RegisterResult {
  userId: string;
  username: string;
  role: string;
}

export interface LoginResult {
  token: string;
  userId: string;
  username: string;
  role: string;
  expiresIn: string;
}

export interface PasswordValidationResult {
  valid: boolean;
  errors: string[];
}

function getConfigValue(key: string, defaultValue: string): string {
  const db = getDb();
  const row = db.prepare('SELECT value FROM system_config WHERE key = ?').get(key) as
    | { value: string }
    | undefined;
  return row ? row.value : defaultValue;
}

function validatePasswordComplexity(password: string): PasswordValidationResult {
  const errors: string[] = [];
  const minLength = parseInt(getConfigValue('password_min_length', '10'), 10);

  if (password.length < minLength) {
    errors.push(`Password must be at least ${minLength} characters long`);
  }

  if (!/\d/.test(password)) {
    errors.push('Password must contain at least one digit');
  }

  if (!/[!@#$%^&*()_+\-=\[\]{};':"\\|,.<>\/?`~]/.test(password)) {
    errors.push('Password must contain at least one special character');
  }

  if (!/[A-Z]/.test(password)) {
    errors.push('Password must contain at least one uppercase letter');
  }

  if (!/[a-z]/.test(password)) {
    errors.push('Password must contain at least one lowercase letter');
  }

  return { valid: errors.length === 0, errors };
}

export async function register(
  username: string,
  password: string,
  securityQuestions: SecurityQuestion[],
  role: string = 'employee',
  ou: string | null = null
): Promise<RegisterResult> {
  const db = getDb();

  const existingUser = db.prepare('SELECT id FROM users WHERE username = ?').get(username);
  if (existingUser) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      `Username '${username}' is already taken`
    );
    error.statusCode = 409;
    error.code = 'USERNAME_TAKEN';
    throw error;
  }

  const passwordValidation = validatePasswordComplexity(password);
  if (!passwordValidation.valid) {
    const error: Error & { statusCode?: number; code?: string; details?: unknown } = new Error(
      'Password does not meet complexity requirements'
    );
    error.statusCode = 400;
    error.code = 'WEAK_PASSWORD';
    error.details = passwordValidation.errors;
    throw error;
  }

  const requireSecurityQuestions = getConfigValue('require_security_questions', 'true') === 'true';
  if (requireSecurityQuestions && (!securityQuestions || securityQuestions.length < 3)) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      'Exactly 3 security questions are required for registration'
    );
    error.statusCode = 400;
    error.code = 'SECURITY_QUESTIONS_REQUIRED';
    throw error;
  }

  const passwordHash = await bcrypt.hash(password, 12);
  const userId = uuidv4();

  const insertUser = db.prepare(`
    INSERT INTO users (id, username, password_hash, role, is_active, ou)
    VALUES (?, ?, ?, ?, 1, ?)
  `);

  const insertQuestion = db.prepare(`
    INSERT INTO security_questions (id, user_id, question, answer_hash, question_order)
    VALUES (?, ?, ?, ?, ?)
  `);

  const transaction = db.transaction(async () => {
    insertUser.run(userId, username, passwordHash, role, ou);

    for (let i = 0; i < securityQuestions.length; i++) {
      const sq = securityQuestions[i];
      const answerHash = await bcrypt.hash(sq.answer.toLowerCase().trim(), 10);
      insertQuestion.run(uuidv4(), userId, sq.question, answerHash, i + 1);
    }
  });

  await transaction();

  return { userId, username, role };
}

export async function login(username: string, password: string): Promise<LoginResult> {
  const db = getDb();

  const maxAttempts = parseInt(getConfigValue('max_login_attempts', '10'), 10);
  const lockoutMinutes = parseInt(getConfigValue('lockout_duration_minutes', '15'), 10);

  const user = db
    .prepare(
      'SELECT id, username, password_hash, role, is_active, failed_attempts, lockout_until, ou FROM users WHERE username = ?'
    )
    .get(username) as
    | {
        id: string;
        username: string;
        password_hash: string;
        role: string;
        is_active: number;
        failed_attempts: number;
        lockout_until: string | null;
        ou: string | null;
      }
    | undefined;

  if (!user) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      'Invalid username or password'
    );
    error.statusCode = 401;
    error.code = 'INVALID_CREDENTIALS';
    throw error;
  }

  if (!user.is_active) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      'This account has been deactivated. Please contact an administrator.'
    );
    error.statusCode = 403;
    error.code = 'ACCOUNT_DEACTIVATED';
    throw error;
  }

  if (user.lockout_until) {
    const lockoutExpiry = new Date(user.lockout_until);
    if (lockoutExpiry > new Date()) {
      const remainingMs = lockoutExpiry.getTime() - Date.now();
      const remainingMinutes = Math.ceil(remainingMs / 60000);
      const error: Error & { statusCode?: number; code?: string; details?: unknown } = new Error(
        `Account is temporarily locked due to too many failed attempts. Try again in ${remainingMinutes} minute(s).`
      );
      error.statusCode = 429;
      error.code = 'ACCOUNT_LOCKED';
      error.details = { lockoutUntil: user.lockout_until, remainingMinutes };
      throw error;
    } else {
      db.prepare(
        "UPDATE users SET failed_attempts = 0, lockout_until = NULL, updated_at = datetime('now') WHERE id = ?"
      ).run(user.id);
    }
  }

  const passwordMatch = await bcrypt.compare(password, user.password_hash);

  if (!passwordMatch) {
    const newAttempts = user.failed_attempts + 1;
    let lockoutUntil: string | null = null;

    if (newAttempts >= maxAttempts) {
      const lockoutDate = new Date(Date.now() + lockoutMinutes * 60 * 1000);
      lockoutUntil = lockoutDate.toISOString();
    }

    db.prepare(
      "UPDATE users SET failed_attempts = ?, lockout_until = ?, updated_at = datetime('now') WHERE id = ?"
    ).run(newAttempts, lockoutUntil, user.id);

    if (lockoutUntil) {
      const error: Error & { statusCode?: number; code?: string; details?: unknown } = new Error(
        `Too many failed login attempts. Account locked for ${lockoutMinutes} minutes.`
      );
      error.statusCode = 429;
      error.code = 'ACCOUNT_LOCKED';
      error.details = { lockoutUntil, remainingAttempts: 0 };
      throw error;
    }

    const remainingAttempts = maxAttempts - newAttempts;
    const error: Error & { statusCode?: number; code?: string; details?: unknown } = new Error(
      `Invalid username or password. ${remainingAttempts} attempt(s) remaining before lockout.`
    );
    error.statusCode = 401;
    error.code = 'INVALID_CREDENTIALS';
    error.details = { remainingAttempts };
    throw error;
  }

  db.prepare(
    "UPDATE users SET failed_attempts = 0, lockout_until = NULL, updated_at = datetime('now') WHERE id = ?"
  ).run(user.id);

  const jwtExpiryHours = parseInt(getConfigValue('jwt_expiry_hours', '24'), 10);
  const token = generateToken({
    userId: user.id,
    username: user.username,
    role: user.role,
    ou: user.ou ?? undefined,
  });

  return {
    token,
    userId: user.id,
    username: user.username,
    role: user.role,
    expiresIn: `${jwtExpiryHours}h`,
  };
}

export async function validateSecurityAnswers(
  username: string,
  answers: Array<{ question: string; answer: string }>
): Promise<boolean> {
  const db = getDb();

  const user = db.prepare('SELECT id FROM users WHERE username = ?').get(username) as
    | { id: string }
    | undefined;

  if (!user) {
    const error: Error & { statusCode?: number; code?: string } = new Error('User not found');
    error.statusCode = 404;
    error.code = 'USER_NOT_FOUND';
    throw error;
  }

  const storedQuestions = db
    .prepare(
      'SELECT question, answer_hash FROM security_questions WHERE user_id = ? ORDER BY question_order'
    )
    .all(user.id) as Array<{ question: string; answer_hash: string }>;

  if (storedQuestions.length === 0) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      'No security questions found for this user'
    );
    error.statusCode = 400;
    error.code = 'NO_SECURITY_QUESTIONS';
    throw error;
  }

  let correctCount = 0;

  for (const answer of answers) {
    const stored = storedQuestions.find(
      (sq) => sq.question.toLowerCase() === answer.question.toLowerCase()
    );
    if (stored) {
      const isMatch = await bcrypt.compare(answer.answer.toLowerCase().trim(), stored.answer_hash);
      if (isMatch) {
        correctCount++;
      }
    }
  }

  return correctCount >= 2;
}

export async function changePassword(
  userId: string,
  oldPassword: string,
  newPassword: string
): Promise<void> {
  const db = getDb();

  const user = db
    .prepare('SELECT id, password_hash FROM users WHERE id = ?')
    .get(userId) as { id: string; password_hash: string } | undefined;

  if (!user) {
    const error: Error & { statusCode?: number; code?: string } = new Error('User not found');
    error.statusCode = 404;
    error.code = 'USER_NOT_FOUND';
    throw error;
  }

  const passwordMatch = await bcrypt.compare(oldPassword, user.password_hash);
  if (!passwordMatch) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      'Current password is incorrect'
    );
    error.statusCode = 401;
    error.code = 'INVALID_CURRENT_PASSWORD';
    throw error;
  }

  const samePassword = await bcrypt.compare(newPassword, user.password_hash);
  if (samePassword) {
    const error: Error & { statusCode?: number; code?: string } = new Error(
      'New password must be different from the current password'
    );
    error.statusCode = 400;
    error.code = 'SAME_PASSWORD';
    throw error;
  }

  const passwordValidation = validatePasswordComplexity(newPassword);
  if (!passwordValidation.valid) {
    const error: Error & { statusCode?: number; code?: string; details?: unknown } = new Error(
      'New password does not meet complexity requirements'
    );
    error.statusCode = 400;
    error.code = 'WEAK_PASSWORD';
    error.details = passwordValidation.errors;
    throw error;
  }

  const newHash = await bcrypt.hash(newPassword, 12);
  db.prepare(
    "UPDATE users SET password_hash = ?, updated_at = datetime('now') WHERE id = ?"
  ).run(newHash, userId);
}

export async function resetPassword(userId: string, newPassword: string): Promise<void> {
  const db = getDb();

  const user = db.prepare('SELECT id FROM users WHERE id = ?').get(userId) as
    | { id: string }
    | undefined;

  if (!user) {
    const error: Error & { statusCode?: number; code?: string } = new Error('User not found');
    error.statusCode = 404;
    error.code = 'USER_NOT_FOUND';
    throw error;
  }

  const passwordValidation = validatePasswordComplexity(newPassword);
  if (!passwordValidation.valid) {
    const error: Error & { statusCode?: number; code?: string; details?: unknown } = new Error(
      'Password does not meet complexity requirements'
    );
    error.statusCode = 400;
    error.code = 'WEAK_PASSWORD';
    error.details = passwordValidation.errors;
    throw error;
  }

  const newHash = await bcrypt.hash(newPassword, 12);
  db.prepare(
    "UPDATE users SET password_hash = ?, failed_attempts = 0, lockout_until = NULL, updated_at = datetime('now') WHERE id = ?"
  ).run(newHash, userId);
}

export function unlockAccount(userId: string): void {
  const db = getDb();
  db.prepare(
    "UPDATE users SET failed_attempts = 0, lockout_until = NULL, updated_at = datetime('now') WHERE id = ?"
  ).run(userId);
}
