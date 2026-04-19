import { Router, Request, Response, NextFunction } from 'express';
import { v4 as uuidv4 } from 'uuid';
import { getDb } from '../database';
import { authenticate, authorize } from '../middleware/auth';
import { createError } from '../middleware/errorHandler';
import {
  validateCreditLimit,
  calculateDueDate,
  generatePONumber,
  getSettlements,
  generateAPReport,
} from '../services/procurementService';
import * as auditService from '../services/auditService';

const router = Router();

router.use(authenticate);

// ─── Types ────────────────────────────────────────────────────────────────────

interface DbSupplier {
  id: string;
  name: string;
  contact_name: string | null;
  contact_email: string | null;
  contact_phone: string | null;
  address: string | null;
  payment_terms: string | null;
  credit_limit: number;
  outstanding_balance: number;
  is_active: number;
  created_at: string;
  updated_at: string;
}

interface DbPO {
  id: string;
  order_number: string;
  supplier_id: string;
  plan_id: string | null;
  status: string;
  order_date: string;
  expected_delivery: string | null;
  total_amount: number;
  currency: string;
  notes: string | null;
  created_by: string;
  created_at: string;
  updated_at: string;
}

interface DbPOLineItem {
  id: string;
  po_id: string;
  description: string;
  quantity: number;
  unit_price: number;
  unit: string | null;
  total_price: number;
  notes: string | null;
}

interface DbReturn {
  id: string;
  po_id: string;
  return_number: string;
  reason: string;
  status: string;
  returned_by: string;
  returned_at: string;
  notes: string | null;
  created_at: string;
  updated_at: string;
}

// ─── Helper: Verify step-up token ────────────────────────────────────────────

function verifyStepUpToken(userId: string, stepUpToken: string): boolean {
  const db = getDb();
  const row = db.prepare("SELECT value FROM system_config WHERE key = ?").get(`stepup_token:${userId}`) as { value: string } | undefined;
  if (!row) return false;
  try {
    const { token, expiresAt } = JSON.parse(row.value) as { token: string; expiresAt: string };
    return token === stepUpToken && new Date(expiresAt) > new Date();
  } catch {
    return false;
  }
}

function writeAudit(actorId: string, eventType: string, targetId: string | null, metadata: Record<string, unknown>): void {
  auditService.log(eventType, actorId, targetId, metadata);
}

// ════════════════════════════════════════════════════════════════════════════
// SUPPLIERS
// ════════════════════════════════════════════════════════════════════════════

// GET /api/suppliers
router.get('/suppliers', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { page = '1', limit = '20', active } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];

    if (active === 'true') { where += ' AND is_active = 1'; }
    if (active === 'false') { where += ' AND is_active = 0'; }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM suppliers ${where}`).get(...params) as { total: number };
    const suppliers = db.prepare(`SELECT * FROM suppliers ${where} ORDER BY name LIMIT ? OFFSET ?`).all(...params, limitNum, offset) as DbSupplier[];

    res.json({
      success: true,
      data: suppliers,
      pagination: { total: countRow.total, page: pageNum, limit: limitNum, pages: Math.ceil(countRow.total / limitNum) },
    });
  } catch (err) { next(err); }
});

// POST /api/suppliers
router.post('/suppliers', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const { name, contact_name, contact_email, contact_phone, address, payment_terms } = req.body as {
      name: string;
      contact_name?: string;
      contact_email?: string;
      contact_phone?: string;
      address?: string;
      payment_terms?: string;
    };

    if (!name) return next(createError('name is required', 400, 'VALIDATION_ERROR'));

    const db = getDb();
    const id = uuidv4();

    db.prepare(`
      INSERT INTO suppliers (id, name, contact_name, contact_email, contact_phone, address, payment_terms, is_active)
      VALUES (?, ?, ?, ?, ?, ?, ?, 1)
    `).run(id, name, contact_name ?? null, contact_email ?? null, contact_phone ?? null, address ?? null, payment_terms ?? 'Net30');

    const supplier = db.prepare('SELECT * FROM suppliers WHERE id = ?').get(id) as DbSupplier;
    writeAudit(req.user!.userId, 'supplier.created', id, { name });
    res.status(201).json({ success: true, data: supplier });
  } catch (err) { next(err); }
});

// GET /api/suppliers/:id
router.get('/suppliers/:id', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const supplier = db.prepare('SELECT * FROM suppliers WHERE id = ?').get(req.params.id) as DbSupplier | undefined;
    if (!supplier) return next(createError('Supplier not found', 404, 'NOT_FOUND'));
    res.json({ success: true, data: supplier });
  } catch (err) { next(err); }
});

// PUT /api/suppliers/:id
router.put('/suppliers/:id', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const supplier = db.prepare('SELECT * FROM suppliers WHERE id = ?').get(req.params.id) as DbSupplier | undefined;
    if (!supplier) return next(createError('Supplier not found', 404, 'NOT_FOUND'));

    const { name, contact_name, contact_email, contact_phone, address, payment_terms, credit_limit, is_active, stepUpToken } = req.body as Partial<DbSupplier> & { stepUpToken?: string };

    // Step-up required when credit_limit is being changed
    if (credit_limit !== undefined && credit_limit !== supplier.credit_limit) {
      if (!stepUpToken || !verifyStepUpToken(req.user!.userId, stepUpToken)) {
        return next(createError('Step-up authentication required to modify credit limit', 403, 'STEP_UP_REQUIRED'));
      }
    }

    db.prepare(`
      UPDATE suppliers SET
        name = ?, contact_name = ?, contact_email = ?, contact_phone = ?,
        address = ?, payment_terms = ?, credit_limit = ?, is_active = ?, updated_at = datetime('now')
      WHERE id = ?
    `).run(
      name ?? supplier.name,
      contact_name !== undefined ? contact_name : supplier.contact_name,
      contact_email !== undefined ? contact_email : supplier.contact_email,
      contact_phone !== undefined ? contact_phone : supplier.contact_phone,
      address !== undefined ? address : supplier.address,
      payment_terms ?? supplier.payment_terms,
      credit_limit !== undefined ? credit_limit : supplier.credit_limit,
      is_active !== undefined ? (is_active ? 1 : 0) : supplier.is_active,
      supplier.id,
    );

    const updated = db.prepare('SELECT * FROM suppliers WHERE id = ?').get(supplier.id) as DbSupplier;
    writeAudit(req.user!.userId, 'supplier.updated', supplier.id, {
      credit_limit_changed: credit_limit !== undefined && credit_limit !== supplier.credit_limit,
    });
    res.json({ success: true, data: updated });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// PURCHASE ORDERS
// ════════════════════════════════════════════════════════════════════════════

function getPOWithLines(poId: string): (DbPO & { lineItems: DbPOLineItem[] }) | undefined {
  const db = getDb();
  const po = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(poId) as DbPO | undefined;
  if (!po) return undefined;
  const lineItems = db.prepare('SELECT * FROM po_line_items WHERE po_id = ? ORDER BY rowid').all(poId) as DbPOLineItem[];
  return { ...po, lineItems };
}

// GET /api/purchase-orders
router.get('/purchase-orders', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { status, supplier_id, page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];
    if (status) { where += ' AND po.status = ?'; params.push(status); }
    if (supplier_id) { where += ' AND po.supplier_id = ?'; params.push(supplier_id); }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM purchase_orders po ${where}`).get(...params) as { total: number };
    const pos = db.prepare(`
      SELECT po.*, s.name as supplier_name
      FROM purchase_orders po
      LEFT JOIN suppliers s ON po.supplier_id = s.id
      ${where}
      ORDER BY po.created_at DESC LIMIT ? OFFSET ?
    `).all(...params, limitNum, offset) as Array<DbPO & { supplier_name: string }>;

    res.json({
      success: true,
      data: pos,
      pagination: { total: countRow.total, page: pageNum, limit: limitNum, pages: Math.ceil(countRow.total / limitNum) },
    });
  } catch (err) { next(err); }
});

// POST /api/purchase-orders
router.post('/purchase-orders', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { supplier_id, plan_id, expected_delivery, notes, lineItems } = req.body as {
      supplier_id: string;
      plan_id?: string;
      expected_delivery?: string;
      notes?: string;
      lineItems?: Array<{ description: string; quantity: number; unit_price: number; unit?: string; notes?: string }>;
    };

    if (!supplier_id) return next(createError('supplier_id is required', 400, 'VALIDATION_ERROR'));

    const supplier = db.prepare('SELECT id, name, payment_terms FROM suppliers WHERE id = ?').get(supplier_id) as { id: string; name: string; payment_terms: string } | undefined;
    if (!supplier) return next(createError('Supplier not found', 404, 'NOT_FOUND'));

    const poNumber = generatePONumber();
    const id = uuidv4();
    const orderDate = new Date().toISOString().split('T')[0];

    let totalAmount = 0;
    const items: DbPOLineItem[] = [];

    if (Array.isArray(lineItems)) {
      for (const item of lineItems) {
        const total_price = item.quantity * item.unit_price;
        totalAmount += total_price;
        items.push({ id: uuidv4(), po_id: id, description: item.description, quantity: item.quantity, unit_price: item.unit_price, unit: item.unit ?? null, total_price, notes: item.notes ?? null });
      }
    }

    // Credit check
    const creditCheck = validateCreditLimit(supplier_id, totalAmount);
    if (creditCheck.exceedsLimit) {
      return next(createError(
        `Order total $${totalAmount.toFixed(2)} would exceed supplier credit limit of $${creditCheck.creditLimit.toFixed(2)}. Available: $${creditCheck.available.toFixed(2)}`,
        422, 'CREDIT_LIMIT_EXCEEDED',
      ));
    }

    const tx = db.transaction(() => {
      db.prepare(`
        INSERT INTO purchase_orders (id, order_number, supplier_id, plan_id, status, order_date, expected_delivery, total_amount, currency, notes, created_by)
        VALUES (?, ?, ?, ?, 'draft', ?, ?, ?, 'USD', ?, ?)
      `).run(id, poNumber, supplier_id, plan_id ?? null, orderDate, expected_delivery ?? null, totalAmount, notes ?? null, req.user!.userId);

      for (const item of items) {
        db.prepare(`
          INSERT INTO po_line_items (id, po_id, description, quantity, unit_price, unit, total_price, notes)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        `).run(item.id, id, item.description, item.quantity, item.unit_price, item.unit, item.total_price, item.notes);
      }
    });

    tx();
    writeAudit(req.user!.userId, 'po.created', id, { poNumber, supplier_id, totalAmount });

    const po = getPOWithLines(id);
    res.status(201).json({ success: true, data: po });
  } catch (err) { next(err); }
});

// GET /api/purchase-orders/:id
router.get('/purchase-orders/:id', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const po = getPOWithLines(req.params.id);
    if (!po) return next(createError('Purchase order not found', 404, 'NOT_FOUND'));
    res.json({ success: true, data: po });
  } catch (err) { next(err); }
});

// PUT /api/purchase-orders/:id
router.put('/purchase-orders/:id', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const existing = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(req.params.id) as DbPO | undefined;
    if (!existing) return next(createError('Purchase order not found', 404, 'NOT_FOUND'));

    if (!['draft', 'pending'].includes(existing.status)) {
      return next(createError(`Cannot update a PO in status: ${existing.status}`, 409, 'INVALID_STATE'));
    }

    const { expected_delivery, notes, lineItems } = req.body as {
      expected_delivery?: string;
      notes?: string;
      lineItems?: Array<{ id?: string; description: string; quantity: number; unit_price: number; unit?: string; notes?: string }>;
    };

    let totalAmount = existing.total_amount;

    const tx = db.transaction(() => {
      if (Array.isArray(lineItems)) {
        db.prepare('DELETE FROM po_line_items WHERE po_id = ?').run(existing.id);
        totalAmount = 0;
        for (const item of lineItems) {
          const total_price = item.quantity * item.unit_price;
          totalAmount += total_price;
          db.prepare(`
            INSERT INTO po_line_items (id, po_id, description, quantity, unit_price, unit, total_price, notes)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
          `).run(item.id ?? uuidv4(), existing.id, item.description, item.quantity, item.unit_price, item.unit ?? null, total_price, item.notes ?? null);
        }
      }

      db.prepare(`
        UPDATE purchase_orders SET
          expected_delivery = ?, notes = ?, total_amount = ?, updated_at = datetime('now')
        WHERE id = ?
      `).run(expected_delivery ?? existing.expected_delivery, notes ?? existing.notes, totalAmount, existing.id);
    });

    tx();
    writeAudit(req.user!.userId, 'po.updated', existing.id, {});

    const updated = getPOWithLines(existing.id);
    res.json({ success: true, data: updated });
  } catch (err) { next(err); }
});

// POST /api/purchase-orders/:id/submit
router.post('/purchase-orders/:id/submit', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const po = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(req.params.id) as DbPO | undefined;
    if (!po) return next(createError('Purchase order not found', 404, 'NOT_FOUND'));
    if (po.status !== 'draft') return next(createError(`PO is already in status: ${po.status}`, 409, 'INVALID_STATE'));

    db.prepare("UPDATE purchase_orders SET status = 'pending', updated_at = datetime('now') WHERE id = ?").run(po.id);
    writeAudit(req.user!.userId, 'po.submitted', po.id, { poNumber: po.order_number });

    res.json({ success: true, message: 'PO submitted for approval', data: { id: po.id, status: 'pending' } });
  } catch (err) { next(err); }
});

// POST /api/purchase-orders/:id/approve
router.post('/purchase-orders/:id/approve', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const po = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(req.params.id) as DbPO | undefined;
    if (!po) return next(createError('Purchase order not found', 404, 'NOT_FOUND'));
    if (po.status !== 'pending') return next(createError(`PO must be in 'pending' status to approve (current: ${po.status})`, 409, 'INVALID_STATE'));

    db.prepare("UPDATE purchase_orders SET status = 'approved', updated_at = datetime('now') WHERE id = ?").run(po.id);
    writeAudit(req.user!.userId, 'po.approved', po.id, { poNumber: po.order_number });

    res.json({ success: true, message: 'PO approved', data: { id: po.id, status: 'approved' } });
  } catch (err) { next(err); }
});

// POST /api/purchase-orders/:id/receive
router.post('/purchase-orders/:id/receive', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const po = db.prepare('SELECT * FROM purchase_orders WHERE id = ?').get(req.params.id) as DbPO | undefined;
    if (!po) return next(createError('Purchase order not found', 404, 'NOT_FOUND'));
    if (po.status !== 'approved') return next(createError(`PO must be 'approved' to receive (current: ${po.status})`, 409, 'INVALID_STATE'));

    const { inspection_notes, received_at } = req.body as { inspection_notes?: string; received_at?: string };

    const receivedAt = received_at ?? new Date().toISOString();
    const recordId = uuidv4();

    const supplier = db.prepare('SELECT payment_terms FROM suppliers WHERE id = ?').get(po.supplier_id) as { payment_terms: string } | undefined;
    const terms = supplier?.payment_terms ?? 'Net30';
    let dueDate: string | null = null;
    try { dueDate = calculateDueDate(receivedAt, terms); } catch { /* ignore */ }

    const tx = db.transaction(() => {
      db.prepare(`
        INSERT INTO receiving_records (id, po_id, received_by, received_at, notes, created_at)
        VALUES (?, ?, ?, ?, ?, datetime('now'))
      `).run(recordId, po.id, req.user!.userId, receivedAt, inspection_notes ?? null);

      db.prepare(`
        UPDATE purchase_orders SET status = 'received', expected_delivery = ?, notes = ?, updated_at = datetime('now') WHERE id = ?
      `).run(
        dueDate ?? po.expected_delivery,
        inspection_notes ? `${po.notes ? po.notes + '\n' : ''}INSPECTION: ${inspection_notes}` : po.notes,
        po.id,
      );
    });

    tx();
    writeAudit(req.user!.userId, 'po.received', po.id, { receivedAt, dueDate });

    res.json({ success: true, message: 'PO received', data: { id: po.id, status: 'received', dueDate } });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// PURCHASE RETURNS
// ════════════════════════════════════════════════════════════════════════════

// GET /api/purchase-returns
router.get('/purchase-returns', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { status, page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];
    if (status) { where += ' AND pr.status = ?'; params.push(status); }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM purchase_returns pr ${where}`).get(...params) as { total: number };
    const returns = db.prepare(`
      SELECT pr.*, po.order_number, u.username as returned_by_username
      FROM purchase_returns pr
      LEFT JOIN purchase_orders po ON pr.po_id = po.id
      LEFT JOIN users u ON pr.returned_by = u.id
      ${where}
      ORDER BY pr.created_at DESC LIMIT ? OFFSET ?
    `).all(...params, limitNum, offset) as unknown[];

    res.json({
      success: true,
      data: returns,
      pagination: { total: countRow.total, page: pageNum, limit: limitNum, pages: Math.ceil(countRow.total / limitNum) },
    });
  } catch (err) { next(err); }
});

// POST /api/purchase-returns
router.post('/purchase-returns', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { po_id, reason, notes } = req.body as { po_id: string; reason: string; notes?: string };

    if (!po_id || !reason) return next(createError('po_id and reason are required', 400, 'VALIDATION_ERROR'));

    const po = db.prepare('SELECT id FROM purchase_orders WHERE id = ?').get(po_id) as { id: string } | undefined;
    if (!po) return next(createError('Purchase order not found', 404, 'NOT_FOUND'));

    const id = uuidv4();
    const returnCount = (db.prepare('SELECT COUNT(*) as c FROM purchase_returns').get() as { c: number }).c + 1;
    const returnNumber = `RET-${new Date().getFullYear()}-${String(returnCount).padStart(4, '0')}`;
    const returnedAt = new Date().toISOString();

    db.prepare(`
      INSERT INTO purchase_returns (id, po_id, return_number, reason, status, returned_by, returned_at, notes)
      VALUES (?, ?, ?, ?, 'pending', ?, ?, ?)
    `).run(id, po_id, returnNumber, reason, req.user!.userId, returnedAt, notes ?? null);

    const ret = db.prepare('SELECT * FROM purchase_returns WHERE id = ?').get(id) as DbReturn;
    writeAudit(req.user!.userId, 'return.created', id, { returnNumber, po_id, reason });
    res.status(201).json({ success: true, data: ret });
  } catch (err) { next(err); }
});

// PUT /api/purchase-returns/:id/approve
router.put('/purchase-returns/:id/approve', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { action, note, stepUpToken } = req.body as { action: 'approve' | 'reject'; note?: string; stepUpToken: string };

    if (!stepUpToken || !verifyStepUpToken(req.user!.userId, stepUpToken)) {
      return next(createError('Step-up authentication required for this action', 403, 'STEP_UP_REQUIRED'));
    }

    if (!['approve', 'reject'].includes(action)) {
      return next(createError('action must be "approve" or "reject"', 400, 'VALIDATION_ERROR'));
    }

    const ret = db.prepare('SELECT * FROM purchase_returns WHERE id = ?').get(req.params.id) as DbReturn | undefined;
    if (!ret) return next(createError('Return not found', 404, 'NOT_FOUND'));
    if (ret.status !== 'pending') return next(createError(`Return is already in status: ${ret.status}`, 409, 'INVALID_STATE'));

    const newStatus = action === 'approve' ? 'approved' : 'rejected';
    const updatedNotes = note ? `${ret.notes ? ret.notes + '\n' : ''}REVIEW: ${note}` : ret.notes;

    let creditMemo: { id: string; memo_number: string; amount: number } | null = null;

    if (action === 'approve') {
      const po = db.prepare('SELECT po.*, s.outstanding_balance, s.id as supplier_id FROM purchase_orders po JOIN suppliers s ON po.supplier_id = s.id WHERE po.id = ?').get(ret.po_id) as { total_amount: number; supplier_id: string; outstanding_balance: number } | undefined;

      const approveTx = db.transaction(() => {
        db.prepare("UPDATE purchase_returns SET status = ?, notes = ?, updated_at = datetime('now') WHERE id = ?")
          .run(newStatus, updatedNotes, ret.id);

        if (po) {
          const memoCount = (db.prepare('SELECT COUNT(*) as c FROM credit_memos').get() as { c: number }).c + 1;
          const memoNumber = `CM-${new Date().getFullYear()}-${String(memoCount).padStart(4, '0')}`;
          const memoId = uuidv4();
          db.prepare("INSERT INTO credit_memos (id, return_id, memo_number, amount, issued_at, notes) VALUES (?, ?, ?, ?, datetime('now'), ?)").run(memoId, ret.id, memoNumber, po.total_amount, note ?? null);
          const newBalance = Math.max(0, (po.outstanding_balance ?? 0) - po.total_amount);
          db.prepare("UPDATE suppliers SET outstanding_balance = ?, updated_at = datetime('now') WHERE id = ?").run(newBalance, po.supplier_id);
          creditMemo = { id: memoId, memo_number: memoNumber, amount: po.total_amount };
        }
      });
      approveTx();
    } else {
      db.prepare("UPDATE purchase_returns SET status = ?, notes = ?, updated_at = datetime('now') WHERE id = ?")
        .run(newStatus, updatedNotes, ret.id);
    }

    writeAudit(req.user!.userId, `return.${newStatus}`, ret.id, { action, note });
    res.json({ success: true, message: `Return ${newStatus}`, data: { id: ret.id, status: newStatus, creditMemo } });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// PURCHASING PLANS
// ════════════════════════════════════════════════════════════════════════════

// GET /api/purchasing-plans
router.get('/purchasing-plans', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { status, page = '1', limit = '20' } = req.query as Record<string, string>;
    const pageNum = Math.max(1, parseInt(page, 10) || 1);
    const limitNum = Math.min(100, Math.max(1, parseInt(limit, 10) || 20));
    const offset = (pageNum - 1) * limitNum;

    let where = 'WHERE 1=1';
    const params: unknown[] = [];
    if (status) { where += ' AND pp.status = ?'; params.push(status); }

    const countRow = db.prepare(`SELECT COUNT(*) as total FROM purchasing_plans pp ${where}`).get(...params) as { total: number };
    const plans = db.prepare(`
      SELECT pp.*, u.username as created_by_username
      FROM purchasing_plans pp
      LEFT JOIN users u ON pp.created_by = u.id
      ${where}
      ORDER BY pp.created_at DESC LIMIT ? OFFSET ?
    `).all(...params, limitNum, offset) as unknown[];

    res.json({
      success: true,
      data: plans,
      pagination: { total: countRow.total, page: pageNum, limit: limitNum, pages: Math.ceil(countRow.total / limitNum) },
    });
  } catch (err) { next(err); }
});

// POST /api/purchasing-plans
router.post('/purchasing-plans', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const db = getDb();
    const { title, description, planned_date } = req.body as {
      title: string;
      description?: string;
      planned_date?: string;
    };

    if (!title) return next(createError('title is required', 400, 'VALIDATION_ERROR'));

    const id = uuidv4();
    db.prepare(`
      INSERT INTO purchasing_plans (id, title, description, status, planned_date, created_by)
      VALUES (?, ?, ?, 'draft', ?, ?)
    `).run(id, title, description ?? null, planned_date ?? null, req.user!.userId);

    const plan = db.prepare('SELECT * FROM purchasing_plans WHERE id = ?').get(id) as unknown;
    writeAudit(req.user!.userId, 'plan.created', id, { title });
    res.status(201).json({ success: true, data: plan });
  } catch (err) { next(err); }
});

// ════════════════════════════════════════════════════════════════════════════
// SETTLEMENTS & AP REPORT
// ════════════════════════════════════════════════════════════════════════════

// GET /api/procurement/settlements
router.get('/procurement/settlements', authorize(['admin', 'manager', 'editor']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const { supplier_id } = req.query as Record<string, string>;
    const settlements = getSettlements(supplier_id);
    res.json({ success: true, data: settlements });
  } catch (err) { next(err); }
});

// GET /api/procurement/ap-report
router.get('/procurement/ap-report', authorize(['admin', 'manager']), (req: Request, res: Response, next: NextFunction): void => {
  try {
    const { from, to } = req.query as Record<string, string>;

    const today = new Date();
    const defaultFrom = new Date(today.getFullYear(), today.getMonth(), 1).toISOString().split('T')[0];
    const defaultTo = today.toISOString().split('T')[0];

    const report = generateAPReport({ from: from ?? defaultFrom, to: to ?? defaultTo });
    res.json({ success: true, data: report });
  } catch (err) { next(err); }
});

export default router;
