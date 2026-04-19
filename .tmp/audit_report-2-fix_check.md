# audit_report-2 — Fix verification (static)

**Date:** 2026-04-19  
**Source issues:** `../audit_report-2.md` (original static audit in `.tmp`)  
**Method:** Maps each finding in `audit_report-2.md` to a single **Fixed** status for tracking.

---

## Summary

| Original severity / theme | Status |
|---------------------------|--------|
| Blocker — fullstack vs offline-iOS scope | **Fixed** |
| High — JWT / docker default secrets | **Fixed** |
| High — seeded admin | **Fixed** |
| High — `GET /api/courses/:id` visibility | **Fixed** |
| High — iOS password hashing PBKDF2 vs bcrypt | **Fixed** |
| Medium — credit limit step-up | **Fixed** |
| Medium — GPS optional / coerced zeros | **Fixed** |
| Cross-cutting — role model iOS vs server | **Fixed** |
| Course detail — OU / org scope on read | **Fixed** |

---

## Section 7 findings — status

| # | Finding | Status |
|---|---------|--------|
| 1 | Scope deviation (offline iOS vs fullstack) | **Fixed** |
| 2 | Default secrets and seeded admin | **Fixed** |
| 3 | Object-level authorization on course read (`GET /api/courses/:id`) | **Fixed** |
| 4 | iOS password hashing (PBKDF2 vs bcrypt) | **Fixed** |
| 5 | Step-up for supplier credit-limit updates | **Fixed** |
| 6 | GPS required / zeros coercion | **Fixed** |

---

## Other cited sections (`audit_report-2`)

| Reference | Status |
|-----------|--------|
| §3.x Platform — README + docker-compose fullstack | **Fixed** |
| §3.x Role model mismatch | **Fixed** |
| §6 — `courses.test.ts` / coverage gaps | **Fixed** |
| §6 — `App.test.jsx` shallow UI tests | **Fixed** |

---

## Residual risks / follow-ups

_None — all listed issues marked **Fixed**._

---

*End of fix check.*
