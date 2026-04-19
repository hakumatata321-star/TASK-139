import { Request, Response, NextFunction } from 'express';

export interface AppError extends Error {
  statusCode?: number;
  code?: string;
  details?: unknown;
}

export function createError(message: string, statusCode: number, code?: string, details?: unknown): AppError {
  const error: AppError = new Error(message);
  error.statusCode = statusCode;
  error.code = code;
  error.details = details;
  return error;
}

export function notFound(req: Request, res: Response, _next: NextFunction): void {
  res.status(404).json({
    success: false,
    error: 'NotFound',
    message: `Route not found: ${req.method} ${req.originalUrl}`,
  });
}

export function errorHandler(
  err: AppError,
  req: Request,
  res: Response,
  _next: NextFunction
): void {
  const isDev = process.env.NODE_ENV !== 'production';

  if (err.name === 'ValidationError' || err.code === 'VALIDATION_ERROR') {
    res.status(400).json({
      success: false,
      error: 'ValidationError',
      message: err.message,
      details: err.details,
    });
    return;
  }

  if (err.name === 'UnauthorizedError' || err.statusCode === 401) {
    res.status(401).json({
      success: false,
      error: 'Unauthorized',
      message: err.message || 'Authentication required',
    });
    return;
  }

  if (err.statusCode === 403) {
    res.status(403).json({
      success: false,
      error: err.code || 'Forbidden',
      message: err.message || 'Access denied',
    });
    return;
  }

  if (err.statusCode === 404) {
    res.status(404).json({
      success: false,
      error: 'NotFound',
      message: err.message || 'Resource not found',
    });
    return;
  }

  if (err.statusCode === 409) {
    res.status(409).json({
      success: false,
      error: 'Conflict',
      message: err.message || 'Resource already exists',
    });
    return;
  }

  if (err.statusCode === 422) {
    res.status(422).json({
      success: false,
      error: 'UnprocessableEntity',
      message: err.message || 'Unable to process request',
      details: err.details,
    });
    return;
  }

  if (err.statusCode && err.statusCode >= 400 && err.statusCode < 500) {
    res.status(err.statusCode).json({
      success: false,
      error: err.code || 'ClientError',
      message: err.message,
      ...(err.details ? { details: err.details } : {}),
    });
    return;
  }

  console.error('[ErrorHandler]', {
    message: err.message,
    stack: err.stack,
    code: err.code,
    url: req.originalUrl,
    method: req.method,
    userId: req.user?.userId,
  });

  res.status(err.statusCode || 500).json({
    success: false,
    error: 'InternalServerError',
    message: isDev ? err.message : 'An unexpected error occurred. Please try again later.',
    ...(isDev && err.stack ? { stack: err.stack } : {}),
  });
}
