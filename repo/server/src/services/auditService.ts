import crypto from 'crypto';
import { v4 as uuidv4 } from 'uuid';
import { getDb } from '../database';

export interface AuditEntry {
  id: string;
  event_type: string;
  actor_id: string | null;
  target_id: string | null;
  metadata: string | null;
  chain_hash: string;
  previous_hash: string | null;
  created_at: string;
}

export interface AuditEntryParsed {
  id: string;
  eventType: string;
  actorId: string | null;
  targetId: string | null;
  metadata: Record<string, unknown> | null;
  chainHash: string;
  previousHash: string | null;
  createdAt: string;
}

export interface AuditFilters {
  eventType?: string;
  actorId?: string;
  targetId?: string;
  fromDate?: string;
  toDate?: string;
  limit?: number;
  offset?: number;
}

export interface PaginatedAuditResult {
  entries: AuditEntryParsed[];
  total: number;
  limit: number;
  offset: number;
}

export interface ChainVerificationResult {
  valid: boolean;
  totalEntries: number;
  brokenAt: string | null;
  brokenAtIndex: number | null;
  message: string;
}

function computeEntryHash(
  id: string,
  eventType: string,
  actorId: string | null,
  targetId: string | null,
  metadata: string | null,
  createdAt: string,
  previousHash: string | null
): string {
  const content = [id, eventType, actorId ?? '', targetId ?? '', metadata ?? '', createdAt, previousHash ?? ''].join(
    '|'
  );
  return crypto.createHash('sha256').update(content).digest('hex');
}

function parseEntry(row: AuditEntry): AuditEntryParsed {
  let parsedMetadata: Record<string, unknown> | null = null;
  if (row.metadata) {
    try {
      parsedMetadata = JSON.parse(row.metadata) as Record<string, unknown>;
    } catch {
      parsedMetadata = { raw: row.metadata };
    }
  }

  return {
    id: row.id,
    eventType: row.event_type,
    actorId: row.actor_id,
    targetId: row.target_id,
    metadata: parsedMetadata,
    chainHash: row.chain_hash,
    previousHash: row.previous_hash,
    createdAt: row.created_at,
  };
}

export function log(
  eventType: string,
  actorId: string | null,
  targetId: string | null,
  metadata?: Record<string, unknown>
): AuditEntryParsed {
  const db = getDb();

  const id = uuidv4();
  const createdAt = new Date().toISOString();
  const metadataStr = metadata ? JSON.stringify(metadata) : null;

  const lastEntry = db
    .prepare('SELECT chain_hash FROM audit_entries ORDER BY created_at DESC, id DESC LIMIT 1')
    .get() as { chain_hash: string } | undefined;

  const previousHash = lastEntry ? lastEntry.chain_hash : null;

  const chainHash = computeEntryHash(id, eventType, actorId, targetId, metadataStr, createdAt, previousHash);

  db.prepare(`
    INSERT INTO audit_entries (id, event_type, actor_id, target_id, metadata, chain_hash, previous_hash, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).run(id, eventType, actorId, targetId, metadataStr, chainHash, previousHash, createdAt);

  return {
    id,
    eventType,
    actorId,
    targetId,
    metadata: metadata ?? null,
    chainHash,
    previousHash,
    createdAt,
  };
}

export function getEntries(filters: AuditFilters = {}): PaginatedAuditResult {
  const db = getDb();

  const conditions: string[] = [];
  const params: (string | number)[] = [];

  if (filters.eventType) {
    conditions.push('event_type = ?');
    params.push(filters.eventType);
  }

  if (filters.actorId) {
    conditions.push('actor_id = ?');
    params.push(filters.actorId);
  }

  if (filters.targetId) {
    conditions.push('target_id = ?');
    params.push(filters.targetId);
  }

  if (filters.fromDate) {
    conditions.push('created_at >= ?');
    params.push(filters.fromDate);
  }

  if (filters.toDate) {
    conditions.push('created_at <= ?');
    params.push(filters.toDate);
  }

  const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(' AND ')}` : '';

  const countRow = db
    .prepare(`SELECT COUNT(*) as count FROM audit_entries ${whereClause}`)
    .get(...params) as { count: number };

  const limit = Math.min(filters.limit ?? 50, 500);
  const offset = filters.offset ?? 0;

  const rows = db
    .prepare(
      `SELECT * FROM audit_entries ${whereClause} ORDER BY created_at DESC, id DESC LIMIT ? OFFSET ?`
    )
    .all(...params, limit, offset) as AuditEntry[];

  return {
    entries: rows.map(parseEntry),
    total: countRow.count,
    limit,
    offset,
  };
}

export function verifyChain(): ChainVerificationResult {
  const db = getDb();

  const entries = db
    .prepare('SELECT * FROM audit_entries ORDER BY created_at ASC, id ASC')
    .all() as AuditEntry[];

  if (entries.length === 0) {
    return {
      valid: true,
      totalEntries: 0,
      brokenAt: null,
      brokenAtIndex: null,
      message: 'Audit chain is empty',
    };
  }

  for (let i = 0; i < entries.length; i++) {
    const entry = entries[i];
    const expectedPreviousHash = i === 0 ? null : entries[i - 1].chain_hash;

    if (entry.previous_hash !== expectedPreviousHash) {
      return {
        valid: false,
        totalEntries: entries.length,
        brokenAt: entry.id,
        brokenAtIndex: i,
        message: `Chain broken at entry ${i + 1} (id: ${entry.id}): previous_hash mismatch`,
      };
    }

    const recomputedHash = computeEntryHash(
      entry.id,
      entry.event_type,
      entry.actor_id,
      entry.target_id,
      entry.metadata,
      entry.created_at,
      entry.previous_hash
    );

    if (recomputedHash !== entry.chain_hash) {
      return {
        valid: false,
        totalEntries: entries.length,
        brokenAt: entry.id,
        brokenAtIndex: i,
        message: `Chain integrity violation at entry ${i + 1} (id: ${entry.id}): chain_hash does not match recomputed hash`,
      };
    }
  }

  return {
    valid: true,
    totalEntries: entries.length,
    brokenAt: null,
    brokenAtIndex: null,
    message: `Audit chain integrity verified across ${entries.length} entries`,
  };
}

export function pruneOldEntries(retentionDays?: number): number {
  const db = getDb();

  let days = retentionDays;
  if (days === undefined) {
    const configRow = db
      .prepare("SELECT value FROM system_config WHERE key = 'audit_retention_days'")
      .get() as { value: string } | undefined;
    days = configRow ? parseInt(configRow.value, 10) : 365;
  }

  const cutoffDate = new Date();
  cutoffDate.setDate(cutoffDate.getDate() - days);
  const cutoffIso = cutoffDate.toISOString();

  const result = db
    .prepare("DELETE FROM audit_entries WHERE created_at < ?")
    .run(cutoffIso);

  return result.changes;
}

export function getEntryById(id: string): AuditEntryParsed | null {
  const db = getDb();
  const row = db.prepare('SELECT * FROM audit_entries WHERE id = ?').get(id) as AuditEntry | undefined;
  return row ? parseEntry(row) : null;
}

export function getEventTypes(): string[] {
  const db = getDb();
  const rows = db
    .prepare('SELECT DISTINCT event_type FROM audit_entries ORDER BY event_type')
    .all() as Array<{ event_type: string }>;
  return rows.map((r) => r.event_type);
}
