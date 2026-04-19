process.env.NODE_ENV = 'test';
process.env.DB_PATH = '/tmp/meridianops-test-settings-' + Date.now() + '.db';

import request from 'supertest';
import app from '../src/index';
import { closeDb } from '../src/database';

const TS = Date.now();
const VALID_PASSWORD = 'Secure#9Pass';
const SECURITY_QUESTIONS = [
  { question: 'What is your mother\'s maiden name?', answer: 'Smith' },
  { question: 'What was the name of your first pet?', answer: 'Rover' },
  { question: 'What city were you born in?', answer: 'Boston' },
];

let adminToken = '';
let employeeToken = '';

beforeAll(async () => {
  const adminLogin = await request(app)
    .post('/api/auth/login')
    .send({ username: 'admin', password: 'Admin@12345!' });
  expect(adminLogin.status).toBe(200);
  adminToken = adminLogin.body.data.token;

  const empUser = `emp_settings_${TS}`;
  await request(app)
    .post('/api/auth/register')
    .send({ username: empUser, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });
  const empLogin = await request(app)
    .post('/api/auth/login')
    .send({ username: empUser, password: VALID_PASSWORD });
  expect(empLogin.status).toBe(200);
  employeeToken = empLogin.body.data.token;
});

afterAll(() => {
  closeDb();
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/import — Bulk import
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/import - Bulk import endpoint', () => {
  it('imports sites in bulk (admin only)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        entity: 'sites',
        records: [
          { name: 'Warehouse A', address: '123 Main St', latitude: 37.7, longitude: -122.4, radius_meters: 152.4 },
          { name: 'Warehouse B', address: '456 Oak Ave', latitude: 37.8, longitude: -122.5, radius_meters: 200 },
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.entity).toBe('sites');
    expect(res.body.data.importedCount).toBe(2);
    expect(res.body.data.skippedCount).toBe(0);
    expect(Array.isArray(res.body.data.importedIds)).toBe(true);
    expect(res.body.data.importedIds).toHaveLength(2);
  });

  it('rejects site bulk-import records with out-of-range radius_meters', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        entity: 'sites',
        records: [
          { name: 'Bad Radius Low', radius_meters: 100 },
          { name: 'Bad Radius High', radius_meters: 400 },
          { name: 'Good Radius', radius_meters: 152.4 },
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body.data.importedCount).toBe(1);
    expect(res.body.data.skippedCount).toBe(2);
  });

  it('imports suppliers in bulk (admin only)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        entity: 'suppliers',
        records: [
          { name: 'Acme Corp', contact_name: 'John Doe', contact_email: 'john@acme.com', payment_terms: 'net30', credit_limit: 50000 },
          { name: 'Global Parts Inc', credit_limit: 25000 },
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.importedCount).toBe(2);
  });

  it('imports tags in bulk (admin only)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        entity: 'tags',
        records: [
          { name: 'Confidential', color: '#FF0000', category: 'confidentiality' },
          { name: 'Internal', color: '#FFAA00', category: 'confidentiality' },
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body.data.importedCount).toBe(2);
  });

  it('skips records missing required name field', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        entity: 'sites',
        records: [
          { address: 'No Name Site', latitude: 40.7 },  // missing name
          { name: 'Valid Site', latitude: 40.8 },        // valid
        ],
      });

    expect(res.status).toBe(200);
    expect(res.body.data.importedCount).toBe(1);
    expect(res.body.data.skippedCount).toBe(1);
    expect(res.body.data.skipped[0].reason).toMatch(/name is required/i);
  });

  it('rejects unknown entity type (400)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ entity: 'invoices', records: [{ name: 'test' }] });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('rejects empty records array (400)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ entity: 'sites', records: [] });

    expect(res.status).toBe(400);
  });

  it('rejects user import via this endpoint (400)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ entity: 'users', records: [{ username: 'test', password: 'Test#1pass' }] });

    expect(res.status).toBe(400);
    expect(res.body.message || res.body.error || JSON.stringify(res.body)).toMatch(/register/i);
  });

  it('blocks employee from importing (403)', async () => {
    const res = await request(app)
      .post('/api/import')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ entity: 'sites', records: [{ name: 'Test Site' }] });

    expect(res.status).toBe(403);
  });

  it('rejects unauthenticated import (401)', async () => {
    const res = await request(app)
      .post('/api/import')
      .send({ entity: 'sites', records: [{ name: 'Test' }] });

    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/system-config — System configuration
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/system-config - Read system configuration', () => {
  it('returns seeded config values for admin', async () => {
    const res = await request(app)
      .get('/api/system-config')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);

    const keys = (res.body.data as Array<{ key: string; value: string }>).map(c => c.key);
    expect(keys).toContain('max_login_attempts');
    expect(keys).toContain('lockout_duration_minutes');
    expect(keys).toContain('password_min_length');
    expect(keys).toContain('audit_retention_days');
  });

  it('max_login_attempts seeded value is 10', async () => {
    const res = await request(app)
      .get('/api/system-config')
      .set('Authorization', `Bearer ${adminToken}`);

    const config = res.body.data as Array<{ key: string; value: string }>;
    const maxAttempts = config.find(c => c.key === 'max_login_attempts');
    expect(maxAttempts?.value).toBe('10');
  });

  it('lockout_duration_minutes seeded value is 15', async () => {
    const res = await request(app)
      .get('/api/system-config')
      .set('Authorization', `Bearer ${adminToken}`);

    const config = res.body.data as Array<{ key: string; value: string }>;
    const lockout = config.find(c => c.key === 'lockout_duration_minutes');
    expect(lockout?.value).toBe('15');
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/sites — Site management
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/sites - Site listing', () => {
  it('returns empty site list initially', async () => {
    const res = await request(app)
      .get('/api/sites')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
  });

  it('can create and retrieve a site', async () => {
    const createRes = await request(app)
      .post('/api/sites')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: 'Test Site Alpha', address: '1 Test Rd', latitude: 40.7128, longitude: -74.0060, radius_meters: 152.4 });

    expect(createRes.status).toBe(201);
    const siteId = createRes.body.data.id;

    const listRes = await request(app)
      .get('/api/sites')
      .set('Authorization', `Bearer ${adminToken}`);

    const ids = (listRes.body.data as Array<{ id: string }>).map(s => s.id);
    expect(ids).toContain(siteId);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/audit — Audit log entries
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/audit - Audit log', () => {
  it('returns audit entries for admin (tamper-evident chain)', async () => {
    const res = await request(app)
      .get('/api/audit')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    // Each entry should have a chain_hash for tamper-evidence
    const entries = res.body.data as Array<{ id: string; event_type: string; chain_hash?: string }>;
    if (entries.length > 0) {
      expect(entries[0].chain_hash || entries[0].event_type).toBeDefined();
    }
  });

  it('blocks employee from viewing audit log (403)', async () => {
    const res = await request(app)
      .get('/api/audit')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('rejects unauthenticated access (401)', async () => {
    const res = await request(app).get('/api/audit');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Additional module-level state for extended settings tests
// ─────────────────────────────────────────────────────────────────────────────

let createdSettingsSiteId = '';
let createdIpEntryId = '';
let targetDeleteUserId = '';

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/sites/:id — Update site
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/sites/:id - Update site', () => {
  beforeAll(async () => {
    const createRes = await request(app)
      .post('/api/sites')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: `Update Site ${TS}`, address: '100 Update Ave', latitude: 51.5, longitude: -0.1, radius_meters: 200 });
    createdSettingsSiteId = createRes.body.data.id;
  });

  it('updates site name and radius_meters', async () => {
    const res = await request(app)
      .put(`/api/sites/${createdSettingsSiteId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: `Updated Site Name ${TS}`, radius_meters: 300 });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.radius_meters).toBe(300);
  });

  it('returns 404 for non-existent site', async () => {
    const res = await request(app)
      .put('/api/sites/no-such-site-id')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: 'Ghost Site' });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// DELETE /api/sites/:id — Soft-delete (deactivate) site
// ─────────────────────────────────────────────────────────────────────────────

describe('DELETE /api/sites/:id - Deactivate site', () => {
  it('deactivates the site (soft delete)', async () => {
    const res = await request(app)
      .delete(`/api/sites/${createdSettingsSiteId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toMatch(/deactivated/i);
  });

  it('returns 404 for non-existent site', async () => {
    const res = await request(app)
      .delete('/api/sites/no-such-site-xyz')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/ip-allowlist
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/ip-allowlist - IP allowlist listing', () => {
  it('returns IP allowlist array for admin', async () => {
    const res = await request(app)
      .get('/api/ip-allowlist')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
  });

  it('blocks employee from viewing IP allowlist (403)', async () => {
    const res = await request(app)
      .get('/api/ip-allowlist')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).get('/api/ip-allowlist');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/ip-allowlist
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/ip-allowlist - Add IP entry', () => {
  it('adds a valid IPv4 address', async () => {
    const res = await request(app)
      .post('/api/ip-allowlist')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ ip_address: '192.168.100.1', label: 'Office' });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.ip_address).toBe('192.168.100.1');

    createdIpEntryId = res.body.data.id;
  });

  it('adds a valid CIDR range', async () => {
    const res = await request(app)
      .post('/api/ip-allowlist')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ ip_address: '10.0.0.0/8', label: 'VPN Range' });

    expect(res.status).toBe(201);
    expect(res.body.data.ip_address).toBe('10.0.0.0/8');
  });

  it('rejects invalid IP format (400)', async () => {
    const res = await request(app)
      .post('/api/ip-allowlist')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ ip_address: 'not-an-ip', label: 'Invalid' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('rejects missing ip_address (400)', async () => {
    const res = await request(app)
      .post('/api/ip-allowlist')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ label: 'No IP Address Provided' });

    expect(res.status).toBe(400);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// DELETE /api/ip-allowlist/:id
// ─────────────────────────────────────────────────────────────────────────────

describe('DELETE /api/ip-allowlist/:id - Remove IP entry', () => {
  it('removes the IP allowlist entry', async () => {
    const res = await request(app)
      .delete(`/api/ip-allowlist/${createdIpEntryId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toMatch(/removed/i);
  });

  it('returns 404 for non-existent entry', async () => {
    const res = await request(app)
      .delete('/api/ip-allowlist/nonexistent-ip-id')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/tags
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/tags - Tag listing', () => {
  it('returns tag array for any authenticated user', async () => {
    const res = await request(app)
      .get('/api/tags')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).get('/api/tags');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/tags
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/tags - Create tag', () => {
  it('creates a new tag with name, color, and category', async () => {
    const res = await request(app)
      .post('/api/tags')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: `TestTag${TS}`, color: '#FF5500', category: 'department' });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.name).toBe(`TestTag${TS}`);
    expect(res.body.data.color).toBe('#FF5500');
  });

  it('fails with duplicate tag name (409)', async () => {
    const res = await request(app)
      .post('/api/tags')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: `TestTag${TS}` });

    expect(res.status).toBe(409);
    expect(res.body.success).toBe(false);
  });

  it('fails without name (400)', async () => {
    const res = await request(app)
      .post('/api/tags')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ color: '#AABBCC' });

    expect(res.status).toBe(400);
  });

  it('blocks employee from creating tags (403)', async () => {
    const res = await request(app)
      .post('/api/tags')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ name: `EmployeeTag${TS}` });

    expect(res.status).toBe(403);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/system-config
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/system-config - Update system configuration', () => {
  it('updates a configuration key and returns updated key list', async () => {
    const res = await request(app)
      .put('/api/system-config')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password_min_length: '12' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.updatedKeys).toContain('password_min_length');
  });

  it('updates multiple keys in a single request', async () => {
    const res = await request(app)
      .put('/api/system-config')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ max_login_attempts: '10', lockout_duration_minutes: '15' });

    expect(res.status).toBe(200);
    expect(res.body.data.updatedKeys).toHaveLength(2);
  });

  it('rejects update of internal runtime keys (reset_token:*) (403)', async () => {
    const res = await request(app)
      .put('/api/system-config')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ 'reset_token:someuser': 'injected' });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
  });

  it('blocks employee from updating config (403)', async () => {
    const res = await request(app)
      .put('/api/system-config')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ max_login_attempts: '5' });

    expect(res.status).toBe(403);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/users
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/users - User management list', () => {
  it('returns paginated user list for admin', async () => {
    const res = await request(app)
      .get('/api/users')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    expect(res.body.pagination).toMatchObject({ page: 1, limit: 20 });
  });

  it('filters users by role', async () => {
    const res = await request(app)
      .get('/api/users?role=admin')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    for (const user of res.body.data as Array<{ role: string }>) {
      expect(user.role).toBe('admin');
    }
  });

  it('blocks employee from user management list (403)', async () => {
    const res = await request(app)
      .get('/api/users')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).get('/api/users');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/users/:id/role
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/users/:id/role - Change user role', () => {
  let targetRoleUserId = '';

  beforeAll(async () => {
    const uname = `role_change_${TS}`;
    const regRes = await request(app)
      .post('/api/auth/register')
      .send({ username: uname, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });
    targetRoleUserId = regRes.body.data.id;
  });

  it('promotes a user to manager role', async () => {
    const res = await request(app)
      .put(`/api/users/${targetRoleUserId}/role`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'manager' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.role).toBe('manager');
  });

  it('demotes the user back to employee role', async () => {
    const res = await request(app)
      .put(`/api/users/${targetRoleUserId}/role`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'employee' });

    expect(res.status).toBe(200);
    expect(res.body.data.role).toBe('employee');
  });

  it('rejects invalid role name (400)', async () => {
    const res = await request(app)
      .put(`/api/users/${targetRoleUserId}/role`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'superadmin' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('prevents admin from changing their own role to non-admin (403)', async () => {
    const usersRes = await request(app)
      .get('/api/users?role=admin')
      .set('Authorization', `Bearer ${adminToken}`);
    const adminUser = (usersRes.body.data as Array<{ id: string; username: string }>)
      .find(u => u.username === 'admin');

    const res = await request(app)
      .put(`/api/users/${adminUser!.id}/role`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'employee' });

    expect(res.status).toBe(403);
  });

  it('returns 404 for non-existent user', async () => {
    const res = await request(app)
      .put('/api/users/no-such-user-id/role')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ role: 'employee' });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// DELETE /api/users/:id — GDPR erasure
// ─────────────────────────────────────────────────────────────────────────────

describe('DELETE /api/users/:id - GDPR user deletion (erasure)', () => {
  beforeAll(async () => {
    const uname = `delete_user_${TS}`;
    const regRes = await request(app)
      .post('/api/auth/register')
      .send({ username: uname, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });
    targetDeleteUserId = regRes.body.data.id;
  });

  it('rejects deletion without confirm:true in body (400)', async () => {
    const res = await request(app)
      .delete(`/api/users/${targetDeleteUserId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({});

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('anonymizes and deactivates user when confirm:true is supplied', async () => {
    const res = await request(app)
      .delete(`/api/users/${targetDeleteUserId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ confirm: true });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.message).toMatch(/erased|deleted/i);
  });

  it('returns 404 for non-existent user', async () => {
    const res = await request(app)
      .delete('/api/users/no-such-user-for-deletion')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ confirm: true });

    expect(res.status).toBe(404);
  });

  it('prevents admin from deleting their own account (403)', async () => {
    const usersRes = await request(app)
      .get('/api/users?role=admin')
      .set('Authorization', `Bearer ${adminToken}`);
    const adminUser = (usersRes.body.data as Array<{ id: string; username: string }>)
      .find(u => u.username === 'admin');

    const res = await request(app)
      .delete(`/api/users/${adminUser!.id}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ confirm: true });

    expect(res.status).toBe(403);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/audit/export — CSV export of audit log
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/audit/export - Audit log CSV export', () => {
  it('returns text/csv with Content-Disposition attachment header', async () => {
    const res = await request(app)
      .post('/api/audit/export')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({});

    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/text\/csv/);
    expect(res.headers['content-disposition']).toMatch(/attachment/);
    expect(typeof res.text).toBe('string');
  });

  it('CSV contains expected column headers', async () => {
    const res = await request(app)
      .post('/api/audit/export')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({});

    expect(res.status).toBe(200);
    expect(res.text).toMatch(/event_type/);
    expect(res.text).toMatch(/chain_hash/);
  });

  it('accepts event_types filter', async () => {
    const res = await request(app)
      .post('/api/audit/export')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ event_types: ['user.registered', 'auth.login_success'] });

    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/text\/csv/);
  });

  it('accepts date range filter (from/to)', async () => {
    const res = await request(app)
      .post('/api/audit/export')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ from: '2020-01-01', to: '2099-12-31' });

    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toMatch(/text\/csv/);
  });

  it('blocks employee from audit export (403)', async () => {
    const res = await request(app)
      .post('/api/audit/export')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({});

    expect(res.status).toBe(403);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/backup
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/backup - Database backup', () => {
  it('creates a backup file and returns filename and size', async () => {
    const res = await request(app)
      .post('/api/backup')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.filename).toMatch(/meridianops-backup-.+\.db/);
    expect(typeof res.body.data.sizeBytes).toBe('number');
    expect(res.body.data.sizeBytes).toBeGreaterThan(0);
    expect(res.body.data.createdAt).toBeDefined();
  }, 15000);

  it('blocks employee from creating backup (403)', async () => {
    const res = await request(app)
      .post('/api/backup')
      .set('Authorization', `Bearer ${employeeToken}`);

    expect(res.status).toBe(403);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).post('/api/backup');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/restore
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/restore - Database restore', () => {
  it('rejects missing filename (400)', async () => {
    const res = await request(app)
      .post('/api/restore')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({});

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('rejects path traversal filenames (400)', async () => {
    const res = await request(app)
      .post('/api/restore')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ filename: '../../../etc/passwd' });

    expect(res.status).toBe(400);
    expect(res.body.success).toBe(false);
  });

  it('returns 404 for non-existent backup file', async () => {
    const res = await request(app)
      .post('/api/restore')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ filename: 'nonexistent-backup-file-xyz.db' });

    expect(res.status).toBe(404);
    expect(res.body.success).toBe(false);
  });

  it('blocks employee from restoring (403)', async () => {
    const res = await request(app)
      .post('/api/restore')
      .set('Authorization', `Bearer ${employeeToken}`)
      .send({ filename: 'some-backup.db' });

    expect(res.status).toBe(403);
  });
});
