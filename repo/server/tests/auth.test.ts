process.env.NODE_ENV = 'test';
process.env.DB_PATH = '/tmp/meridianops-test-' + Date.now() + '.db';

import request from 'supertest';
import app from '../src/index';
import { closeDb } from '../src/database';

// Use a unique suffix per test run so parallel runs don't collide
const TS = Date.now();

const SECURITY_QUESTIONS = [
  { question: 'What is your mother\'s maiden name?', answer: 'Smith' },
  { question: 'What was the name of your first pet?', answer: 'Rover' },
  { question: 'What city were you born in?', answer: 'Boston' },
];

// A valid password satisfying all rules: 10+ chars, digit, symbol, upper, lower
const VALID_PASSWORD = 'Secure#9Pass';

afterAll(() => {
  closeDb();
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/auth/register
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/register', () => {
  it('succeeds with valid username, valid password, and 3 security questions', async () => {
    const res = await request(app)
      .post('/api/auth/register')
      .send({
        username: `user_valid_${TS}`,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data).toMatchObject({
      username: `user_valid_${TS}`,
      role: 'employee',
    });
    expect(res.body.data.id).toBeDefined();
  });

  it('fails when password is too short (< 10 chars)', async () => {
    const res = await request(app)
      .post('/api/auth/register')
      .send({
        username: `user_short_${TS}`,
        password: 'Ab1!xyz',  // 7 chars
        securityQuestions: SECURITY_QUESTIONS,
      });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('fails when password has no digit', async () => {
    const res = await request(app)
      .post('/api/auth/register')
      .send({
        username: `user_nodigit_${TS}`,
        password: 'SecurePass!!',  // no digit
        securityQuestions: SECURITY_QUESTIONS,
      });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('fails when password has no symbol', async () => {
    const res = await request(app)
      .post('/api/auth/register')
      .send({
        username: `user_nosymbol_${TS}`,
        password: 'SecurePass9A',  // no special char
        securityQuestions: SECURITY_QUESTIONS,
      });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('fails with duplicate username (409)', async () => {
    const dupUsername = `user_dup_${TS}`;

    // First registration succeeds
    await request(app)
      .post('/api/auth/register')
      .send({
        username: dupUsername,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });

    // Second registration with same username fails
    const res = await request(app)
      .post('/api/auth/register')
      .send({
        username: dupUsername,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });

    expect(res.status).toBe(409);
    expect(res.body.success).toBe(false);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/auth/login
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/login', () => {
  const loginUser = `user_login_${TS}`;

  beforeAll(async () => {
    await request(app)
      .post('/api/auth/register')
      .send({
        username: loginUser,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });
  });

  it('succeeds with correct credentials and returns a token', async () => {
    const res = await request(app)
      .post('/api/auth/login')
      .send({ username: loginUser, password: VALID_PASSWORD });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.token).toBeDefined();
    expect(typeof res.body.data.token).toBe('string');
    expect(res.body.data.user).toMatchObject({ username: loginUser });
  });

  it('fails with wrong password (401)', async () => {
    const res = await request(app)
      .post('/api/auth/login')
      .send({ username: loginUser, password: 'WrongPass#1!' });

    expect(res.status).toBe(401);
    expect(res.body.success).toBe(false);
  });

  it('fails with nonexistent username (401)', async () => {
    const res = await request(app)
      .post('/api/auth/login')
      .send({ username: `nonexistent_${TS}_xyz`, password: VALID_PASSWORD });

    expect(res.status).toBe(401);
    expect(res.body.success).toBe(false);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/auth/forgot-password
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/forgot-password', () => {
  const forgotUser = `user_forgot_${TS}`;

  beforeAll(async () => {
    await request(app)
      .post('/api/auth/register')
      .send({
        username: forgotUser,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });
  });

  it('succeeds when at least 2 of 3 security answers are correct', async () => {
    const res = await request(app)
      .post('/api/auth/forgot-password')
      .send({
        username: forgotUser,
        answers: [
          { question: 'What is your mother\'s maiden name?', answer: 'Smith' },
          { question: 'What was the name of your first pet?', answer: 'Rover' },
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.resetToken).toBeDefined();
  });

  it('fails when security answers are wrong', async () => {
    const res = await request(app)
      .post('/api/auth/forgot-password')
      .send({
        username: forgotUser,
        answers: [
          { question: 'What is your mother\'s maiden name?', answer: 'WrongAnswer' },
          { question: 'What was the name of your first pet?', answer: 'AlsoWrong' },
        ],
      });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Account lockout after 10 failed attempts
// ─────────────────────────────────────────────────────────────────────────────

describe('Account lockout after max failed login attempts', () => {
  const lockoutUser = `user_lockout_${TS}`;

  beforeAll(async () => {
    await request(app)
      .post('/api/auth/register')
      .send({
        username: lockoutUser,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });
  });

  it('locks account after 10 consecutive failed login attempts', async () => {
    // Make 10 failed attempts (default max_login_attempts = 10)
    let lastRes: request.Response | null = null;
    for (let i = 0; i < 10; i++) {
      lastRes = await request(app)
        .post('/api/auth/login')
        .send({ username: lockoutUser, password: 'WrongPass#9!' });
    }

    // The 10th attempt should trigger lockout (401) or rate-limit (429)
    expect([401, 429]).toContain(lastRes!.status);
    expect(lastRes!.body.success).toBe(false);
  }, 60000); // Allow up to 60s for 10 bcrypt comparisons

  it('returns locked-account or rate-limit error on subsequent login attempt after lockout', async () => {
    const res = await request(app)
      .post('/api/auth/login')
      .send({ username: lockoutUser, password: VALID_PASSWORD }); // correct password

    // Account is locked (401) or rate-limited (429) — either indicates protection is active
    expect([401, 429]).toContain(res.status);
    expect(res.body.success).toBe(false);
  }, 30000);
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/auth/step-up — Re-authentication
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/step-up - Step-up re-authentication', () => {
  const stepUpUser = `user_stepup_${TS}`;
  let stepUpToken = '';

  beforeAll(async () => {
    await request(app)
      .post('/api/auth/register')
      .send({
        username: stepUpUser,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });

    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: stepUpUser, password: VALID_PASSWORD });

    stepUpToken = loginRes.body.data.token;
  });

  it('issues a step-up token on correct password re-entry', async () => {
    const res = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${stepUpToken}`)
      .send({ password: VALID_PASSWORD });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.stepUpToken).toBeDefined();
    expect(typeof res.body.data.stepUpToken).toBe('string');
    expect(res.body.data.expiresAt).toBeDefined();
    // Expiry should be in the future
    expect(new Date(res.body.data.expiresAt).getTime()).toBeGreaterThan(Date.now());
  }, 30000);

  it('rejects step-up with wrong password (401)', async () => {
    const res = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${stepUpToken}`)
      .send({ password: 'WrongPass#9!' });

    expect(res.status).toBe(401);
    expect(res.body.success).toBe(false);
  }, 30000);

  it('requires auth token for step-up (401 without token)', async () => {
    const res = await request(app)
      .post('/api/auth/step-up')
      .send({ password: VALID_PASSWORD });

    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Security: role escalation prevention at registration
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/register - role escalation prevention', () => {
  it('ignores privileged role in registration body and assigns employee', async () => {
    const res = await request(app)
      .post('/api/auth/register')
      .send({
        username: `escalate_test_${TS}`,
        password: VALID_PASSWORD,
        role: 'admin',
        securityQuestions: SECURITY_QUESTIONS,
      });
    expect(res.status).toBe(201);
    expect(res.body.data.role).toBe('employee');
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Step-up token expiry check (≤ 120 seconds)
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/step-up - step-up token expires within 120 seconds', () => {
  let adminToken = '';

  beforeAll(async () => {
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: 'admin', password: 'Admin@12345!' });
    adminToken = loginRes.body.data.token;
  });

  it('step-up token expires within 120 seconds', async () => {
    const stepUpRes = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password: 'Admin@12345!' });
    expect(stepUpRes.status).toBe(200);
    const expiresAt = new Date(stepUpRes.body.data.expiresAt).getTime();
    const now = Date.now();
    expect(expiresAt - now).toBeLessThanOrEqual(120 * 1000 + 1000); // allow 1s margin
    expect(expiresAt - now).toBeGreaterThan(0);
  }, 30000);
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/auth/change-password
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/auth/change-password', () => {
  const cpUser = `user_cp_${TS}`;
  let cpToken = '';
  const NEW_PASSWORD = 'NewSecure#8Pass';

  beforeAll(async () => {
    await request(app)
      .post('/api/auth/register')
      .send({
        username: cpUser,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });

    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: cpUser, password: VALID_PASSWORD });

    cpToken = loginRes.body.data.token;
  });

  it('changes password successfully using currentPassword flow', async () => {
    const res = await request(app)
      .post('/api/auth/change-password')
      .set('Authorization', `Bearer ${cpToken}`)
      .send({ currentPassword: VALID_PASSWORD, newPassword: NEW_PASSWORD });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);

    // Verify the new password works for login
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: cpUser, password: NEW_PASSWORD });
    expect(loginRes.status).toBe(200);
  });

  it('fails when currentPassword is incorrect', async () => {
    // Re-login with updated password to get a fresh valid token
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: cpUser, password: NEW_PASSWORD });
    const freshToken = loginRes.body.data.token;

    const res = await request(app)
      .post('/api/auth/change-password')
      .set('Authorization', `Bearer ${freshToken}`)
      .send({ currentPassword: 'WrongPass#1!', newPassword: 'AnotherNew#9!' });

    expect(res.status).toBe(401);
    expect(res.body.success).toBe(false);
  });

  it('fails when neither currentPassword nor resetToken is provided (400)', async () => {
    const res = await request(app)
      .post('/api/auth/change-password')
      .set('Authorization', `Bearer ${cpToken}`)
      .send({ newPassword: 'SomeNew#8Pass' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('fails when newPassword is missing (400)', async () => {
    const res = await request(app)
      .post('/api/auth/change-password')
      .set('Authorization', `Bearer ${cpToken}`)
      .send({ currentPassword: VALID_PASSWORD });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('requires auth token (401 without token)', async () => {
    const res = await request(app)
      .post('/api/auth/change-password')
      .send({ currentPassword: VALID_PASSWORD, newPassword: NEW_PASSWORD });

    expect(res.status).toBe(401);
  });

  it('changes password successfully using resetToken flow', async () => {
    const rtUser = `user_rt_${TS}`;
    await request(app)
      .post('/api/auth/register')
      .send({
        username: rtUser,
        password: VALID_PASSWORD,
        securityQuestions: SECURITY_QUESTIONS,
      });

    // Obtain a reset token via forgot-password
    const fpRes = await request(app)
      .post('/api/auth/forgot-password')
      .send({
        username: rtUser,
        answers: [
          { question: "What is your mother's maiden name?", answer: 'Smith' },
          { question: 'What was the name of your first pet?', answer: 'Rover' },
        ],
      });
    expect(fpRes.status).toBe(200);
    const resetToken = fpRes.body.data.resetToken as string;

    // Login to get a bearer token (change-password requires authentication)
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: rtUser, password: VALID_PASSWORD });
    const rtToken = loginRes.body.data.token as string;

    const res = await request(app)
      .post('/api/auth/change-password')
      .set('Authorization', `Bearer ${rtToken}`)
      .send({ resetToken, newPassword: 'Reset#9NewPass' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
  });

  it('rejects an invalid or already-consumed resetToken (400)', async () => {
    const res = await request(app)
      .post('/api/auth/change-password')
      .set('Authorization', `Bearer ${cpToken}`)
      .send({ resetToken: 'totally-invalid-reset-token', newPassword: 'AnyNew#9Pass' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });
});
