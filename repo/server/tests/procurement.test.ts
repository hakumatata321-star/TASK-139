process.env.NODE_ENV = 'test';
process.env.DB_PATH = '/tmp/meridianops-test-' + Date.now() + '.db';

import request from 'supertest';
import app from '../src/index';
import { closeDb, getDb } from '../src/database';

const TS = Date.now();

let adminToken = '';
let createdSupplierId = '';
let createdPoId = '';

beforeAll(async () => {
  // Log in as seeded admin
  const loginRes = await request(app)
    .post('/api/auth/login')
    .send({ username: 'admin', password: 'Admin@12345!' });

  expect(loginRes.status).toBe(200);
  adminToken = loginRes.body.data.token;
});

afterAll(() => {
  closeDb();
});

// ─────────────────────────────────────────────────────────────────────────────
// Suppliers
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/suppliers - Create supplier', () => {
  it('creates a supplier successfully', async () => {
    const res = await request(app)
      .post('/api/suppliers')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        name: `Acme Corp ${TS}`,
        contact_name: 'John Doe',
        contact_email: 'john@acme.test',
        contact_phone: '555-1234',
        address: '1 Acme Way',
        payment_terms: 'Net30',
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.name).toBe(`Acme Corp ${TS}`);
    expect(res.body.data.id).toBeDefined();

    createdSupplierId = res.body.data.id;
  });

  it('fails without name (400)', async () => {
    const res = await request(app)
      .post('/api/suppliers')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ contact_name: 'No Name Corp' });

    expect(res.status).toBe(400);
  });

  it('fails without auth (401)', async () => {
    const res = await request(app)
      .post('/api/suppliers')
      .send({ name: 'Unauthorized Corp' });

    expect(res.status).toBe(401);
  });
});

describe('GET /api/suppliers - Get supplier list', () => {
  it('returns a paginated list of suppliers', async () => {
    const res = await request(app)
      .get('/api/suppliers')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    expect(res.body.pagination).toMatchObject({ page: 1, limit: 20 });
  });

  it('filters by active=true', async () => {
    const res = await request(app)
      .get('/api/suppliers?active=true')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    for (const s of res.body.data) {
      expect(s.is_active).toBe(1);
    }
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Purchase Orders
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/purchase-orders - Create purchase order', () => {
  it('creates a PO with line items', async () => {
    const res = await request(app)
      .post('/api/purchase-orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        supplier_id: createdSupplierId,
        notes: 'Test order',
        lineItems: [
          { description: 'Widget A', quantity: 10, unit_price: 5.0, unit: 'pcs' },
          { description: 'Widget B', quantity: 2, unit_price: 25.0, unit: 'pcs' },
        ],
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.supplier_id).toBe(createdSupplierId);
    expect(res.body.data.status).toBe('draft');
    expect(res.body.data.lineItems).toHaveLength(2);
    expect(res.body.data.total_amount).toBeCloseTo(100, 2); // 10*5 + 2*25

    createdPoId = res.body.data.id;
  });

  it('fails without supplier_id (400)', async () => {
    const res = await request(app)
      .post('/api/purchase-orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ notes: 'Missing supplier' });

    expect(res.status).toBe(400);
  });
});

describe('POST /api/purchase-orders/:id/submit - Submit PO', () => {
  it('submits the PO for approval', async () => {
    const res = await request(app)
      .post(`/api/purchase-orders/${createdPoId}/submit`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('pending');
  });

  it('fails to submit again (already pending)', async () => {
    const res = await request(app)
      .post(`/api/purchase-orders/${createdPoId}/submit`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(409);
  });
});

describe('POST /api/purchase-orders/:id/approve - Approve PO', () => {
  it('approves the pending PO', async () => {
    const res = await request(app)
      .post(`/api/purchase-orders/${createdPoId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('approved');
  });

  it('fails to approve again (already approved)', async () => {
    const res = await request(app)
      .post(`/api/purchase-orders/${createdPoId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(409);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Credit limit validation
// ─────────────────────────────────────────────────────────────────────────────

describe('Credit limit validation', () => {
  it('rejects a PO whose total would exceed the supplier credit limit', async () => {
    // The suppliers table schema does not include credit_limit in the base DDL,
    // so we add the column if it does not exist and then set a low limit.
    const db = getDb();

    try {
      db.prepare('ALTER TABLE suppliers ADD COLUMN credit_limit REAL DEFAULT 0').run();
    } catch {
      // Column already exists — ignore
    }

    // Set a credit limit of $50 on the test supplier.
    // The existing approved PO already has total_amount = $100, so outstanding = $100 > $50 limit.
    db.prepare('UPDATE suppliers SET credit_limit = 50 WHERE id = ?').run(createdSupplierId);

    // Attempting another PO for the same supplier should be rejected (422)
    const res = await request(app)
      .post('/api/purchase-orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        supplier_id: createdSupplierId,
        lineItems: [
          { description: 'Expensive Item', quantity: 1, unit_price: 10.0 },
        ],
      });

    expect(res.status).toBe(422);
    expect(res.body.success).toBe(false);

    // Reset credit_limit back to 0 (unlimited) so subsequent tests are unaffected
    db.prepare('UPDATE suppliers SET credit_limit = 0 WHERE id = ?').run(createdSupplierId);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// AP Report
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/procurement/ap-report - AP Report', () => {
  it('returns AP report with expected structure', async () => {
    const res = await request(app)
      .get('/api/procurement/ap-report')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data).toMatchObject({
      generatedAt: expect.any(String),
      dateRange: expect.objectContaining({ from: expect.any(String), to: expect.any(String) }),
      totalOutstanding: expect.any(Number),
      totalOverdue: expect.any(Number),
      lines: expect.any(Array),
      summary: expect.any(Object),
    });
  });

  it('accepts from/to query params', async () => {
    const res = await request(app)
      .get('/api/procurement/ap-report?from=2020-01-01&to=2099-12-31')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.data.dateRange).toEqual({ from: '2020-01-01', to: '2099-12-31' });
  });

  it('blocks non-admin/manager access (403)', async () => {
    const VALID_PASSWORD = 'Secure#9Pass';
    const SECURITY_QUESTIONS = [
      { question: 'What is your mother\'s maiden name?', answer: 'Smith' },
      { question: 'What was the name of your first pet?', answer: 'Rover' },
      { question: 'What city were you born in?', answer: 'Boston' },
    ];

    const empUser = `emp_ap_${TS}`;
    await request(app)
      .post('/api/auth/register')
      .send({ username: empUser, password: VALID_PASSWORD, securityQuestions: SECURITY_QUESTIONS });

    const empLogin = await request(app)
      .post('/api/auth/login')
      .send({ username: empUser, password: VALID_PASSWORD });

    const empToken = empLogin.body.data.token;

    const res = await request(app)
      .get('/api/procurement/ap-report')
      .set('Authorization', `Bearer ${empToken}`);

    expect(res.status).toBe(403);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Additional module-level state for extended procurement tests
// ─────────────────────────────────────────────────────────────────────────────

const PROC_VALID_PASSWORD = 'Secure#9Pass';
const PROC_SECURITY_QUESTIONS = [
  { question: "What is your mother's maiden name?", answer: 'Smith' },
  { question: 'What was the name of your first pet?', answer: 'Rover' },
  { question: 'What city were you born in?', answer: 'Boston' },
];

let secondPoId = '';
let createdReturnId = '';
let createdPlanId = '';

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/suppliers/:id
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/suppliers/:id - Get supplier by ID', () => {
  it('returns the supplier details', async () => {
    const res = await request(app)
      .get(`/api/suppliers/${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.id).toBe(createdSupplierId);
    expect(res.body.data.name).toBeDefined();
  });

  it('returns 404 for non-existent supplier', async () => {
    const res = await request(app)
      .get('/api/suppliers/no-such-supplier-xyz')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/suppliers/:id
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/suppliers/:id - Update supplier', () => {
  it('updates supplier contact info', async () => {
    const res = await request(app)
      .put(`/api/suppliers/${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        contact_name: 'Jane Smith',
        contact_email: 'jane@acme.test',
        payment_terms: 'Net60',
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.contact_name).toBe('Jane Smith');
    expect(res.body.data.payment_terms).toBe('Net60');
  });

  it('returns 404 for non-existent supplier', async () => {
    const res = await request(app)
      .put('/api/suppliers/no-such-supplier-id')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ contact_name: 'Nobody' });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Supplier credit-limit step-up enforcement
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/suppliers/:id - credit-limit step-up enforcement', () => {
  it('rejects credit_limit change without step-up token (403)', async () => {
    const res = await request(app)
      .put(`/api/suppliers/${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ credit_limit: 99999 });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
    expect(res.body.error).toBe('STEP_UP_REQUIRED');
  });

  it('rejects credit_limit change with invalid step-up token (403)', async () => {
    const res = await request(app)
      .put(`/api/suppliers/${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ credit_limit: 99999, stepUpToken: 'invalid-token' });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
  });

  it('allows non-credit-limit updates without step-up token (200)', async () => {
    const res = await request(app)
      .put(`/api/suppliers/${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ contact_name: 'Step-up Test User', payment_terms: 'Net45' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.contact_name).toBe('Step-up Test User');
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/purchase-orders
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/purchase-orders - List purchase orders', () => {
  it('returns paginated list of purchase orders', async () => {
    const res = await request(app)
      .get('/api/purchase-orders')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    expect(res.body.pagination).toMatchObject({ page: 1, limit: 20 });
  });

  it('filters by status=approved', async () => {
    const res = await request(app)
      .get('/api/purchase-orders?status=approved')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    for (const po of res.body.data as Array<{ status: string }>) {
      expect(po.status).toBe('approved');
    }
  });

  it('filters by supplier_id', async () => {
    const res = await request(app)
      .get(`/api/purchase-orders?supplier_id=${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    for (const po of res.body.data as Array<{ supplier_id: string }>) {
      expect(po.supplier_id).toBe(createdSupplierId);
    }
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/purchase-orders/:id
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/purchase-orders/:id - Get purchase order by ID', () => {
  it('returns the PO with line items', async () => {
    const res = await request(app)
      .get(`/api/purchase-orders/${createdPoId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.id).toBe(createdPoId);
    expect(Array.isArray(res.body.data.lineItems)).toBe(true);
  });

  it('returns 404 for non-existent PO', async () => {
    const res = await request(app)
      .get('/api/purchase-orders/no-such-po-xyz')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/purchase-orders/:id (requires draft/pending status)
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/purchase-orders/:id - Update purchase order', () => {
  beforeAll(async () => {
    // Create a fresh draft PO for update tests
    const res = await request(app)
      .post('/api/purchase-orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        supplier_id: createdSupplierId,
        notes: 'Second test order',
        lineItems: [{ description: 'Gadget C', quantity: 5, unit_price: 10.0, unit: 'pcs' }],
      });
    secondPoId = res.body.data.id;
  });

  it('updates notes and replaces line items on a draft PO', async () => {
    const res = await request(app)
      .put(`/api/purchase-orders/${secondPoId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        notes: 'Updated notes',
        lineItems: [{ description: 'Gadget C Updated', quantity: 3, unit_price: 15.0, unit: 'pcs' }],
      });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.notes).toBe('Updated notes');
    expect(res.body.data.lineItems).toHaveLength(1);
    expect(res.body.data.total_amount).toBeCloseTo(45, 2);
  });

  it('rejects update on an already-approved PO (409)', async () => {
    const res = await request(app)
      .put(`/api/purchase-orders/${createdPoId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ notes: 'Cannot update approved PO' });

    expect(res.status).toBe(409);
  });

  it('returns 404 for non-existent PO', async () => {
    const res = await request(app)
      .put('/api/purchase-orders/no-such-id')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ notes: 'Ghost PO' });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/purchase-orders/:id/receive
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/purchase-orders/:id/receive - Receive purchase order', () => {
  it('receives the approved PO and transitions it to received', async () => {
    const res = await request(app)
      .post(`/api/purchase-orders/${createdPoId}/receive`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ inspection_notes: 'All items present and undamaged.' });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('received');
  });

  it('rejects receive on a non-approved PO (409)', async () => {
    // secondPoId is still a draft
    const res = await request(app)
      .post(`/api/purchase-orders/${secondPoId}/receive`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(409);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/purchase-returns
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/purchase-returns - Create return', () => {
  it('creates a return for an existing PO', async () => {
    const res = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        po_id: createdPoId,
        reason: 'Damaged goods on arrival',
        notes: 'Three units cracked',
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.po_id).toBe(createdPoId);
    expect(res.body.data.status).toBe('pending');
    expect(res.body.data.return_number).toMatch(/^RET-/);

    createdReturnId = res.body.data.id;
  });

  it('fails without po_id or reason (400)', async () => {
    const res = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ notes: 'Missing required fields' });

    expect(res.status).toBe(400);
  });

  it('returns 404 when the referenced PO does not exist', async () => {
    const res = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ po_id: 'no-such-po-xyz', reason: 'Testing non-existent PO' });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/purchase-returns
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/purchase-returns - List returns', () => {
  it('returns paginated list of returns', async () => {
    const res = await request(app)
      .get('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    const ids = (res.body.data as Array<{ id: string }>).map(r => r.id);
    expect(ids).toContain(createdReturnId);
  });

  it('filters by status=pending', async () => {
    const res = await request(app)
      .get('/api/purchase-returns?status=pending')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    for (const r of res.body.data as Array<{ status: string }>) {
      expect(r.status).toBe('pending');
    }
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// PUT /api/purchase-returns/:id/approve (requires step-up token)
// ─────────────────────────────────────────────────────────────────────────────

describe('PUT /api/purchase-returns/:id/approve - Approve/reject return', () => {
  let stepUpToken = '';

  beforeAll(async () => {
    const suRes = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password: 'Admin@12345!' });
    stepUpToken = suRes.body.data.stepUpToken as string;
  });

  it('approves a pending return with a valid step-up token', async () => {
    const res = await request(app)
      .put(`/api/purchase-returns/${createdReturnId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'approve', note: 'Approved for credit', stepUpToken });

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(res.body.data.status).toBe('approved');
  });

  it('rejects a pending return with action=reject and fresh step-up token', async () => {
    // Create another return to reject
    const retRes = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ po_id: createdPoId, reason: 'Duplicate shipment' });
    const rejectReturnId = retRes.body.data.id as string;

    const freshSu = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password: 'Admin@12345!' });
    const freshToken = freshSu.body.data.stepUpToken as string;

    const res = await request(app)
      .put(`/api/purchase-returns/${rejectReturnId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'reject', note: 'Claim invalid', stepUpToken: freshToken });

    expect(res.status).toBe(200);
    expect(res.body.data.status).toBe('rejected');
  });

  it('fails without a step-up token (403)', async () => {
    const retRes = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ po_id: createdPoId, reason: 'No step-up return' });
    const noStepReturnId = retRes.body.data.id as string;

    const res = await request(app)
      .put(`/api/purchase-returns/${noStepReturnId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'approve' });

    expect(res.status).toBe(403);
    expect(res.body.success).toBe(false);
  });

  it('fails with invalid action value (400)', async () => {
    const freshSu = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password: 'Admin@12345!' });
    const su = freshSu.body.data.stepUpToken as string;

    const retRes = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ po_id: createdPoId, reason: 'Invalid action return' });
    const invReturnId = retRes.body.data.id as string;

    const res = await request(app)
      .put(`/api/purchase-returns/${invReturnId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'maybe', stepUpToken: su });

    expect(res.status).toBe(400);
  });

  it('returns 404 for non-existent return', async () => {
    const freshSu = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password: 'Admin@12345!' });
    const su = freshSu.body.data.stepUpToken as string;

    const res = await request(app)
      .put('/api/purchase-returns/nonexistent-return-id/approve')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'approve', stepUpToken: su });

    expect(res.status).toBe(404);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// POST /api/purchasing-plans
// ─────────────────────────────────────────────────────────────────────────────

describe('POST /api/purchasing-plans - Create purchasing plan', () => {
  it('creates a plan in draft status', async () => {
    const res = await request(app)
      .post('/api/purchasing-plans')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        title: `Q3 Plan ${TS}`,
        description: 'Q3 procurement plan',
        planned_date: '2026-09-01',
      });

    expect(res.status).toBe(201);
    expect(res.body.success).toBe(true);
    expect(res.body.data.title).toBe(`Q3 Plan ${TS}`);
    expect(res.body.data.status).toBe('draft');

    createdPlanId = res.body.data.id;
  });

  it('fails without title (400)', async () => {
    const res = await request(app)
      .post('/api/purchasing-plans')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ description: 'No title provided' });

    expect(res.status).toBe(400);
  });

  it('requires auth (401)', async () => {
    const res = await request(app)
      .post('/api/purchasing-plans')
      .send({ title: 'Unauthorized Plan' });

    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/purchasing-plans
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/purchasing-plans - List purchasing plans', () => {
  it('returns paginated list of purchasing plans', async () => {
    const res = await request(app)
      .get('/api/purchasing-plans')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
    const ids = (res.body.data as Array<{ id: string }>).map(p => p.id);
    expect(ids).toContain(createdPlanId);
  });

  it('filters by status=draft', async () => {
    const res = await request(app)
      .get('/api/purchasing-plans?status=draft')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    for (const p of res.body.data as Array<{ status: string }>) {
      expect(p.status).toBe('draft');
    }
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// GET /api/procurement/settlements
// ─────────────────────────────────────────────────────────────────────────────

describe('GET /api/procurement/settlements - Settlements', () => {
  it('returns settlements list for authenticated user', async () => {
    const res = await request(app)
      .get('/api/procurement/settlements')
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
    expect(Array.isArray(res.body.data)).toBe(true);
  });

  it('accepts supplier_id query filter', async () => {
    const res = await request(app)
      .get(`/api/procurement/settlements?supplier_id=${createdSupplierId}`)
      .set('Authorization', `Bearer ${adminToken}`);

    expect(res.status).toBe(200);
    expect(res.body.success).toBe(true);
  });

  it('requires authentication (401)', async () => {
    const res = await request(app).get('/api/procurement/settlements');
    expect(res.status).toBe(401);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Role restriction on procurement GET routes
// ─────────────────────────────────────────────────────────────────────────────

describe('Procurement GET routes - role restriction', () => {
  let employeeToken = '';

  beforeAll(async () => {
    const empUser = `emp_proc_${TS}`;
    await request(app)
      .post('/api/auth/register')
      .send({ username: empUser, password: PROC_VALID_PASSWORD, securityQuestions: PROC_SECURITY_QUESTIONS });
    const loginRes = await request(app)
      .post('/api/auth/login')
      .send({ username: empUser, password: PROC_VALID_PASSWORD });
    employeeToken = loginRes.body.data.token;
  });

  it('GET /api/suppliers returns 403 for employee role', async () => {
    const res = await request(app)
      .get('/api/suppliers')
      .set('Authorization', `Bearer ${employeeToken}`);
    expect(res.status).toBe(403);
  });

  it('GET /api/suppliers/:id returns 403 for employee role', async () => {
    const res = await request(app)
      .get(`/api/suppliers/${createdSupplierId}`)
      .set('Authorization', `Bearer ${employeeToken}`);
    expect(res.status).toBe(403);
  });

  it('GET /api/purchase-orders returns 403 for employee role', async () => {
    const res = await request(app)
      .get('/api/purchase-orders')
      .set('Authorization', `Bearer ${employeeToken}`);
    expect(res.status).toBe(403);
  });

  it('GET /api/purchase-returns returns 403 for employee role', async () => {
    const res = await request(app)
      .get('/api/purchase-returns')
      .set('Authorization', `Bearer ${employeeToken}`);
    expect(res.status).toBe(403);
  });

  it('GET /api/purchasing-plans returns 403 for employee role', async () => {
    const res = await request(app)
      .get('/api/purchasing-plans')
      .set('Authorization', `Bearer ${employeeToken}`);
    expect(res.status).toBe(403);
  });

  it('GET /api/procurement/settlements returns 403 for employee role', async () => {
    const res = await request(app)
      .get('/api/procurement/settlements')
      .set('Authorization', `Bearer ${employeeToken}`);
    expect(res.status).toBe(403);
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// Credit memo generation on return approval
// ─────────────────────────────────────────────────────────────────────────────

describe('Return approval - credit memo and supplier balance', () => {
  let returnForCreditId = '';
  let stepUpForCredit = '';
  let creditTestSupplierId = '';
  let creditTestPoId = '';

  beforeAll(async () => {
    // Create a fresh supplier for this test
    const supRes = await request(app)
      .post('/api/suppliers')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ name: `Credit Test Supplier ${TS}`, payment_terms: 'Net30' });
    creditTestSupplierId = supRes.body.data.id;

    // Create a PO
    const poRes = await request(app)
      .post('/api/purchase-orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        supplier_id: creditTestSupplierId,
        lineItems: [{ description: 'Item', quantity: 1, unit_price: 200.0 }],
      });
    creditTestPoId = poRes.body.data.id;

    // Submit and approve it
    await request(app)
      .post(`/api/purchase-orders/${creditTestPoId}/submit`)
      .set('Authorization', `Bearer ${adminToken}`);
    await request(app)
      .post(`/api/purchase-orders/${creditTestPoId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`);
    // Receive it
    await request(app)
      .post(`/api/purchase-orders/${creditTestPoId}/receive`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ inspection_notes: 'Received' });

    // Create a return
    const retRes = await request(app)
      .post('/api/purchase-returns')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ po_id: creditTestPoId, reason: 'Credit test return' });
    returnForCreditId = retRes.body.data.id;

    // Get step-up token
    const suRes = await request(app)
      .post('/api/auth/step-up')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ password: 'Admin@12345!' });
    stepUpForCredit = suRes.body.data.stepUpToken as string;
  });

  it('creates credit memo and reduces supplier balance on return approval', async () => {
    const db = getDb();
    const supplierBefore = db.prepare('SELECT outstanding_balance FROM suppliers WHERE id = ?').get(creditTestSupplierId) as { outstanding_balance: number };

    const res = await request(app)
      .put(`/api/purchase-returns/${returnForCreditId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ action: 'approve', note: 'Credit test', stepUpToken: stepUpForCredit });

    expect(res.status).toBe(200);
    expect(res.body.data.status).toBe('approved');
    expect(res.body.data.creditMemo).toBeDefined();
    expect(res.body.data.creditMemo.memo_number).toMatch(/^CM-/);
    expect(res.body.data.creditMemo.amount).toBeCloseTo(200, 2);

    // Verify supplier balance was reduced
    const supplierAfter = db.prepare('SELECT outstanding_balance FROM suppliers WHERE id = ?').get(creditTestSupplierId) as { outstanding_balance: number };
    expect(supplierAfter.outstanding_balance).toBeLessThanOrEqual(supplierBefore.outstanding_balance);
  });
});
