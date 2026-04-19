import { Request, Response, NextFunction } from 'express';
import jwt from 'jsonwebtoken';
import { getDb } from '../database';

const _jwtSecretRaw = process.env.JWT_SECRET;
if (!_jwtSecretRaw && process.env.NODE_ENV !== 'test') {
  throw new Error(
    'JWT_SECRET environment variable must be set. ' +
    'Generate a strong random value (e.g. openssl rand -hex 32) and export it before starting the server.'
  );
}
const JWT_SECRET = _jwtSecretRaw ?? 'meridianops-test-only-secret-not-for-production';

export interface JwtPayload {
  userId: string;
  username: string;
  role: string;
  ou?: string;
  iat?: number;
  exp?: number;
}

declare global {
  namespace Express {
    interface Request {
      user?: JwtPayload;
    }
  }
}

export function authenticate(req: Request, res: Response, next: NextFunction): void {
  const authHeader = req.headers.authorization;

  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    res.status(401).json({
      success: false,
      error: 'Unauthorized',
      message: 'Missing or invalid Authorization header. Expected: Bearer <token>',
    });
    return;
  }

  const token = authHeader.slice(7);

  try {
    const payload = jwt.verify(token, JWT_SECRET) as JwtPayload;

    const db = getDb();
    const user = db
      .prepare('SELECT id, username, role, is_active, ou FROM users WHERE id = ?')
      .get(payload.userId) as { id: string; username: string; role: string; is_active: number; ou: string | null } | undefined;

    if (!user) {
      res.status(401).json({
        success: false,
        error: 'Unauthorized',
        message: 'User associated with this token no longer exists',
      });
      return;
    }

    if (!user.is_active) {
      res.status(403).json({
        success: false,
        error: 'Forbidden',
        message: 'This account has been deactivated',
      });
      return;
    }

    req.user = {
      userId: user.id,
      username: user.username,
      role: user.role,
      ou: user.ou ?? undefined,
    };

    next();
  } catch (err) {
    if (err instanceof jwt.TokenExpiredError) {
      res.status(401).json({
        success: false,
        error: 'TokenExpired',
        message: 'Your session has expired. Please log in again.',
      });
      return;
    }

    if (err instanceof jwt.JsonWebTokenError) {
      res.status(401).json({
        success: false,
        error: 'InvalidToken',
        message: 'The provided token is invalid.',
      });
      return;
    }

    res.status(500).json({
      success: false,
      error: 'InternalServerError',
      message: 'An unexpected error occurred while verifying authentication.',
    });
  }
}

export function authorize(roles: string[]): (req: Request, res: Response, next: NextFunction) => void {
  return (req: Request, res: Response, next: NextFunction): void => {
    if (!req.user) {
      res.status(401).json({
        success: false,
        error: 'Unauthorized',
        message: 'Authentication required before authorization.',
      });
      return;
    }

    if (!roles.includes(req.user.role)) {
      res.status(403).json({
        success: false,
        error: 'Forbidden',
        message: `Access denied. Required role(s): ${roles.join(', ')}. Your role: ${req.user.role}`,
      });
      return;
    }

    next();
  };
}

export function generateToken(payload: Omit<JwtPayload, 'iat' | 'exp'>): string {
  const db = getDb();
  const expiryConfig = db
    .prepare("SELECT value FROM system_config WHERE key = 'jwt_expiry_hours'")
    .get() as { value: string } | undefined;

  const expiryHours = expiryConfig ? parseInt(expiryConfig.value, 10) : 24;

  return jwt.sign(payload, JWT_SECRET, { expiresIn: `${expiryHours}h` });
}
