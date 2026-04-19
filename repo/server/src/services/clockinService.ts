import { v4 as uuidv4 } from 'uuid';
import { getDb } from '../database';
import * as auditService from './auditService';

// ─── Types ───────────────────────────────────────────────────────────────────

export interface ClockInInput {
  userId: string;
  lat: number | null;
  lon: number | null;
  deviceIp: string;
  deviceFingerprint: string;
  submittedAt: string; // ISO-8601
}

export interface RiskFlag {
  type: 'geofence' | 'ip_allowlist' | 'device_fingerprint' | 'time_drift';
  detail: string;
}

export interface ClockInValidationResult {
  riskScore: number;        // 0 = Low, 1 = Medium, 2+ = High
  riskFlags: RiskFlag[];
  nearestSiteId: string | null;
  nearestSiteDistance: number | null; // feet
}

export interface ClockInRecord {
  id: string;
  userId: string;
  lat: number | null;
  lon: number | null;
  deviceIp: string | null;
  deviceFingerprint: string | null;
  submittedAt: string;
  serverAt: string;
  riskScore: number;
  riskFlags: RiskFlag[];
  status: 'auto_approved' | 'pending_review' | 'approved' | 'rejected';
}

interface DbSite {
  id: string;
  name: string;
  latitude: number;
  longitude: number;
  radius_meters: number;
  is_active: number;
}

interface DbIpAllowlist {
  ip_address: string;
  is_active: number;
}

interface DbDeviceFingerprint {
  fingerprint: string;
  user_id: string;
}

// ─── Haversine distance in feet ───────────────────────────────────────────────

function haversineDistanceFt(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const R = 20902231.0; // Earth radius in feet
  const toRad = (deg: number): number => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) ** 2;
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

// Convert DB site radius_meters to feet
function metersToFeet(meters: number): number {
  return meters * 3.28084;
}

// ─── CIDR IP matching ─────────────────────────────────────────────────────────

function ipToInt(ip: string): number {
  return ip.split('.').reduce((acc, octet) => (acc << 8) + parseInt(octet, 10), 0) >>> 0;
}

function ipMatchesCidr(ip: string, cidr: string): boolean {
  // Handle bare IP addresses (no slash)
  if (!cidr.includes('/')) {
    return ip === cidr;
  }
  const [networkStr, bitsStr] = cidr.split('/');
  const bits = parseInt(bitsStr, 10);

  // Only handle IPv4
  if (ip.includes(':') || networkStr.includes(':')) return false;

  try {
    const mask = bits === 0 ? 0 : (~0 << (32 - bits)) >>> 0;
    const ipInt = ipToInt(ip);
    const networkInt = ipToInt(networkStr);
    return (ipInt & mask) === (networkInt & mask);
  } catch {
    return false;
  }
}

function isIpAllowlisted(deviceIp: string): boolean {
  const db = getDb();
  const entries = db.prepare('SELECT ip_address, is_active FROM ip_allowlist WHERE is_active = 1').all() as DbIpAllowlist[];

  if (entries.length === 0) {
    // If no allowlist entries exist, IP restriction is not configured — pass
    return true;
  }

  return entries.some(entry => ipMatchesCidr(deviceIp, entry.ip_address));
}

// ─── validateClockIn ─────────────────────────────────────────────────────────

export function validateClockIn(data: ClockInInput): ClockInValidationResult {
  const { userId, lat, lon, deviceIp, deviceFingerprint, submittedAt } = data;
  const db = getDb();
  const riskFlags: RiskFlag[] = [];

  // ── 1. Geofence check ────────────────────────────────────────────────────
  let nearestSiteId: string | null = null;
  let nearestSiteDistance: number | null = null;

  const activeSites = db.prepare('SELECT * FROM sites WHERE is_active = 1').all() as DbSite[];

  if (activeSites.length > 0 && lat !== null && lon !== null) {
    let minDistFt = Infinity;
    let closestSite: DbSite | null = null;

    for (const site of activeSites) {
      if (site.latitude === null || site.longitude === null) continue;
      const distFt = haversineDistanceFt(lat, lon, site.latitude, site.longitude);
      if (distFt < minDistFt) {
        minDistFt = distFt;
        closestSite = site;
      }
    }

    if (closestSite) {
      nearestSiteId = closestSite.id;
      nearestSiteDistance = Math.round(minDistFt);
      const radiusFt = metersToFeet(closestSite.radius_meters);

      if (minDistFt > radiusFt) {
        riskFlags.push({
          type: 'geofence',
          detail: `${Math.round(minDistFt)} ft from nearest site "${closestSite.name}" (allowed radius: ${Math.round(radiusFt)} ft)`,
        });
      }
    }
  } else if (activeSites.length > 0 && (lat === null || lon === null)) {
    riskFlags.push({ type: 'geofence', detail: 'No GPS coordinates provided' });
  }

  // ── 2. IP allowlist check ────────────────────────────────────────────────
  if (deviceIp) {
    const ipAllowed = isIpAllowlisted(deviceIp);
    if (!ipAllowed) {
      riskFlags.push({ type: 'ip_allowlist', detail: `IP ${deviceIp} is not on the allowlist` });
    }
  }

  // ── 3. Device fingerprint check ──────────────────────────────────────────
  if (deviceFingerprint) {
    const storedFingerprints = db.prepare(`
      SELECT fingerprint, user_id FROM device_fingerprints WHERE user_id = ?
    `).all(userId) as DbDeviceFingerprint[];

    if (storedFingerprints.length === 0) {
      // First clock-in: register the fingerprint and flag for review
      db.prepare("INSERT OR IGNORE INTO device_fingerprints (id, user_id, fingerprint, created_at) VALUES (?, ?, ?, datetime('now'))").run(uuidv4(), userId, deviceFingerprint);
      riskFlags.push({ type: 'device_fingerprint', detail: 'First-time device registration — pending review' });
    } else {
      const knownFp = storedFingerprints.find(fp => fp.fingerprint === deviceFingerprint);
      if (!knownFp) {
        riskFlags.push({ type: 'device_fingerprint', detail: 'Device fingerprint not recognized for this user' });
      }
    }
  }

  // ── 4. Time drift check ──────────────────────────────────────────────────
  try {
    const submitted = new Date(submittedAt).getTime();
    const serverNow = Date.now();
    const driftMs = Math.abs(serverNow - submitted);
    const TWO_MINUTES_MS = 2 * 60 * 1000;

    if (driftMs > TWO_MINUTES_MS) {
      const driftSec = Math.round(driftMs / 1000);
      riskFlags.push({
        type: 'time_drift',
        detail: `Clock drift of ${driftSec}s detected (threshold: 120s)`,
      });
    }
  } catch {
    riskFlags.push({ type: 'time_drift', detail: 'Invalid submittedAt timestamp' });
  }

  const riskScore = riskFlags.length;

  return { riskScore, riskFlags, nearestSiteId, nearestSiteDistance };
}

// ─── recordClockIn ────────────────────────────────────────────────────────────

export function recordClockIn(data: ClockInInput): ClockInRecord {
  const db = getDb();
  const validation = validateClockIn(data);
  const { riskScore, riskFlags } = validation;

  // Auto-approve low-risk; flag for review at medium+ risk
  const status: ClockInRecord['status'] = riskScore === 0 ? 'auto_approved' : 'pending_review';

  const id = uuidv4();
  const serverAt = new Date().toISOString();

  db.prepare(`
    INSERT INTO clock_ins (
      id, user_id, site_id, clock_in_at, latitude, longitude,
      ip_address, notes, created_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, datetime('now'))
  `).run(
    id,
    data.userId,
    validation.nearestSiteId,
    data.submittedAt,
    data.lat,
    data.lon,
    data.deviceIp,
    JSON.stringify({ riskScore, riskFlags, deviceFingerprint: data.deviceFingerprint, status }),
  );

  // Store extended risk data in audit_entries via the audit service (maintains chain integrity)
  auditService.log('clockin.submitted', data.userId, id, { riskScore, riskFlags, status });

  return {
    id,
    userId: data.userId,
    lat: data.lat,
    lon: data.lon,
    deviceIp: data.deviceIp,
    deviceFingerprint: data.deviceFingerprint,
    submittedAt: data.submittedAt,
    serverAt,
    riskScore,
    riskFlags,
    status,
  };
}
