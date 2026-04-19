import { getDb } from '../database';

// ─── Types ────────────────────────────────────────────────────────────────────

export type PaymentTerms = 'Net15' | 'Net30' | 'Net45' | string;

export interface SupplierCreditCheck {
  supplierId: string;
  supplierName: string;
  creditLimit: number;
  outstandingTotal: number;
  orderTotal: number;
  projectedTotal: number;
  exceedsLimit: boolean;
  available: number;
}

export interface Settlement {
  poId: string;
  poNumber: string;
  supplierId: string;
  supplierName: string;
  total: number;
  paymentTerms: PaymentTerms;
  dueDate: string | null;
  status: 'unpaid' | 'overdue' | 'paid';
  daysOverdue: number | null;
}

export interface APReportLine {
  supplierId: string;
  supplierName: string;
  poId: string;
  poNumber: string;
  orderDate: string;
  dueDate: string | null;
  total: number;
  status: string;
  daysOverdue: number | null;
  agingBucket: '0-15' | '16-30' | '31-45' | '46-60' | '60+' | 'current';
}

export interface APReport {
  generatedAt: string;
  dateRange: { from: string; to: string };
  totalOutstanding: number;
  totalOverdue: number;
  lines: APReportLine[];
  summary: Record<string, number>;
}

interface DbSupplier {
  id: string;
  name: string;
  credit_limit: number;
  payment_terms: string;
  is_active: number;
}

interface DbPO {
  id: string;
  order_number: string;
  supplier_id: string;
  status: string;
  order_date: string;
  expected_delivery: string | null;
  total_amount: number;
  notes: string | null;
}

// ─── validateCreditLimit ──────────────────────────────────────────────────────

export function validateCreditLimit(supplierId: string, orderTotal: number): SupplierCreditCheck {
  const db = getDb();

  const supplier = db.prepare('SELECT id, name, credit_limit, payment_terms, is_active FROM suppliers WHERE id = ?').get(supplierId) as DbSupplier | undefined;

  if (!supplier) {
    throw new Error(`Supplier ${supplierId} not found`);
  }

  // Sum all non-cancelled, non-rejected POs for this supplier
  const outstanding = db.prepare(`
    SELECT COALESCE(SUM(total_amount), 0) as total
    FROM purchase_orders
    WHERE supplier_id = ? AND status NOT IN ('cancelled', 'rejected', 'completed')
  `).get(supplierId) as { total: number };

  const outstandingTotal = outstanding.total;
  const creditLimit = supplier.credit_limit ?? 0;
  const projectedTotal = outstandingTotal + orderTotal;
  const exceedsLimit = creditLimit > 0 && projectedTotal > creditLimit;
  const available = Math.max(0, creditLimit - outstandingTotal);

  return {
    supplierId,
    supplierName: supplier.name,
    creditLimit,
    outstandingTotal,
    orderTotal,
    projectedTotal,
    exceedsLimit,
    available,
  };
}

// ─── calculateDueDate ─────────────────────────────────────────────────────────

export function calculateDueDate(receiptDate: string, paymentTerms: PaymentTerms): string {
  const base = new Date(receiptDate);

  if (isNaN(base.getTime())) {
    throw new Error(`Invalid receiptDate: ${receiptDate}`);
  }

  let daysToAdd = 30; // default Net30

  const match = paymentTerms.match(/Net\s*(\d+)/i);
  if (match) {
    daysToAdd = parseInt(match[1], 10);
  } else {
    switch (paymentTerms.toLowerCase()) {
      case 'immediate':
      case 'cod':
        daysToAdd = 0;
        break;
      case 'net15':
        daysToAdd = 15;
        break;
      case 'net30':
        daysToAdd = 30;
        break;
      case 'net45':
        daysToAdd = 45;
        break;
      case 'net60':
        daysToAdd = 60;
        break;
      default:
        daysToAdd = 30;
    }
  }

  const due = new Date(base);
  due.setDate(due.getDate() + daysToAdd);
  return due.toISOString().split('T')[0]; // YYYY-MM-DD
}

// ─── generatePONumber ─────────────────────────────────────────────────────────

export function generatePONumber(): string {
  const db = getDb();
  const year = new Date().getFullYear();
  const prefix = `PO-${year}-`;

  // Find the highest existing number for this year
  const lastPO = db.prepare(`
    SELECT order_number FROM purchase_orders
    WHERE order_number LIKE ?
    ORDER BY order_number DESC
    LIMIT 1
  `).get(`${prefix}%`) as { order_number: string } | undefined;

  let sequence = 1;
  if (lastPO) {
    const parts = lastPO.order_number.split('-');
    const lastSeq = parseInt(parts[parts.length - 1], 10);
    if (!isNaN(lastSeq)) {
      sequence = lastSeq + 1;
    }
  }

  const paddedSeq = String(sequence).padStart(4, '0');
  return `${prefix}${paddedSeq}`;
}

// ─── getSettlements ───────────────────────────────────────────────────────────

export function getSettlements(supplierId?: string): Settlement[] {
  const db = getDb();
  const today = new Date();

  let query = `
    SELECT
      po.id as po_id,
      po.order_number as po_number,
      po.supplier_id,
      s.name as supplier_name,
      po.total_amount as total,
      COALESCE(s.payment_terms, 'Net30') as payment_terms,
      po.expected_delivery,
      po.status,
      po.order_date
    FROM purchase_orders po
    LEFT JOIN suppliers s ON po.supplier_id = s.id
    WHERE po.status IN ('approved', 'received', 'completed')
  `;

  const params: unknown[] = [];

  if (supplierId) {
    query += ' AND po.supplier_id = ?';
    params.push(supplierId);
  }

  query += ' ORDER BY po.order_date DESC';

  const rows = db.prepare(query).all(...params) as Array<{
    po_id: string;
    po_number: string;
    supplier_id: string;
    supplier_name: string;
    total: number;
    payment_terms: string;
    expected_delivery: string | null;
    status: string;
    order_date: string;
  }>;

  return rows.map(row => {
    const receiptDate = row.expected_delivery ?? row.order_date;
    let dueDate: string | null = null;

    try {
      dueDate = calculateDueDate(receiptDate, row.payment_terms);
    } catch {
      dueDate = null;
    }

    let settlementStatus: Settlement['status'] = 'unpaid';
    let daysOverdue: number | null = null;

    if (row.status === 'completed') {
      settlementStatus = 'paid';
    } else if (dueDate) {
      const due = new Date(dueDate);
      if (today > due) {
        settlementStatus = 'overdue';
        daysOverdue = Math.floor((today.getTime() - due.getTime()) / (1000 * 60 * 60 * 24));
      }
    }

    return {
      poId: row.po_id,
      poNumber: row.po_number,
      supplierId: row.supplier_id,
      supplierName: row.supplier_name,
      total: row.total,
      paymentTerms: row.payment_terms,
      dueDate,
      status: settlementStatus,
      daysOverdue,
    };
  });
}

// ─── generateAPReport ─────────────────────────────────────────────────────────

export function generateAPReport(dateRange: { from: string; to: string }): APReport {
  const db = getDb();
  const today = new Date();

  const rows = db.prepare(`
    SELECT
      po.id as po_id,
      po.order_number as po_number,
      po.supplier_id,
      s.name as supplier_name,
      po.total_amount as total,
      COALESCE(s.payment_terms, 'Net30') as payment_terms,
      po.expected_delivery,
      po.order_date,
      po.status
    FROM purchase_orders po
    LEFT JOIN suppliers s ON po.supplier_id = s.id
    WHERE po.order_date >= ? AND po.order_date <= ?
      AND po.status NOT IN ('cancelled', 'rejected')
    ORDER BY po.order_date ASC
  `).all(dateRange.from, dateRange.to) as Array<{
    po_id: string;
    po_number: string;
    supplier_id: string;
    supplier_name: string;
    total: number;
    payment_terms: string;
    expected_delivery: string | null;
    order_date: string;
    status: string;
  }>;

  const lines: APReportLine[] = [];
  let totalOutstanding = 0;
  let totalOverdue = 0;

  const summary: Record<string, number> = {
    current: 0,
    '0-15': 0,
    '16-30': 0,
    '31-45': 0,
    '46-60': 0,
    '60+': 0,
  };

  for (const row of rows) {
    const receiptDate = row.expected_delivery ?? row.order_date;
    let dueDate: string | null = null;
    let daysOverdue: number | null = null;
    let agingBucket: APReportLine['agingBucket'] = 'current';

    try {
      dueDate = calculateDueDate(receiptDate, row.payment_terms);
    } catch {
      dueDate = null;
    }

    if (row.status !== 'completed') {
      totalOutstanding += row.total;

      if (dueDate) {
        const due = new Date(dueDate);
        if (today > due) {
          daysOverdue = Math.floor((today.getTime() - due.getTime()) / (1000 * 60 * 60 * 24));
          totalOverdue += row.total;

          if (daysOverdue <= 15) {
            agingBucket = '0-15';
          } else if (daysOverdue <= 30) {
            agingBucket = '16-30';
          } else if (daysOverdue <= 45) {
            agingBucket = '31-45';
          } else if (daysOverdue <= 60) {
            agingBucket = '46-60';
          } else {
            agingBucket = '60+';
          }
        }
      }
    } else {
      agingBucket = 'current';
    }

    summary[agingBucket] = (summary[agingBucket] ?? 0) + row.total;

    lines.push({
      supplierId: row.supplier_id,
      supplierName: row.supplier_name,
      poId: row.po_id,
      poNumber: row.po_number,
      orderDate: row.order_date,
      dueDate,
      total: row.total,
      status: row.status,
      daysOverdue,
      agingBucket,
    });
  }

  return {
    generatedAt: new Date().toISOString(),
    dateRange,
    totalOutstanding,
    totalOverdue,
    lines,
    summary,
  };
}
