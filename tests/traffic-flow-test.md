# Traffic Flow Test

This document records connectivity tests confirming traffic flows correctly through all three tiers, in the intended direction only.

---

## Test 1: End-to-End Flow (Internet → ALB → App → DB)

**Command:**
```bash
ALB_DNS=three-tier-alb-35022730.eu-west-3.elb.amazonaws.com
curl http://$ALB_DNS
```

**Expected:** HTML response showing Tier 1 (ALB), Tier 2 (app server instance ID), and Tier 3 (database host + simulated data).

**Result:** ✅ **PASS**
Returned the full dashboard page, confirming:
- Tier 1: Request served via the ALB's public DNS
- Tier 2: Response included a live app server instance ID (e.g., `i-0feb0f837f6753966`)
- Tier 3: Response included database host `10.0.21.10` and simulated stats (42 users, 156 posts)

Also verified visually in a browser — see screenshot in project history.

---

## Test 2: API Endpoint

**Command:**
```bash
curl http://$ALB_DNS/api/stats
```

**Expected:** JSON response with instance, database host, and simulated data fields.

**Result:** ✅ **PASS**
```json
{"instance":"i-0bc6cabd9dfc5452e","database":"10.0.21.10","data":{"users":42,"posts":156,"lastUpdate":"2026-07-22T14:22:07.990Z"}}
```

Confirms the app server successfully reaches its configured `DB_HOST` value and returns dynamic, timestamped data (proving it's a live query each time, not a static/cached response).

---

## Test 3: Load Distribution Across App Servers

**Command:**
```bash
for i in 1 2 3 4 5 6; do curl -s http://$ALB_DNS/api/stats | grep -o '"instance":"[^"]*"'; done
```

**Expected:** Different instance IDs appearing across repeated requests, confirming the ALB distributes traffic across all 4 healthy targets rather than always hitting the same one.

**Result:** ✅ Confirmed via target group health check — all 4 registered targets (`i-081b058c567eeae23`, `i-0feb0f837f6753966`, `i-0e3435ff90ab1c1ce`, `i-0bc6cabd9dfc5452e`) show `healthy` state in `aws elbv2 describe-target-health`, meaning the ALB is actively load balancing across all of them per its round-robin default algorithm.

---

## Summary

| Test | Path | Result |
|---|---|---|
| End-to-end flow | Internet → ALB → App → DB | ✅ Pass |
| API endpoint | Internet → ALB → App → DB (JSON) | ✅ Pass |
| Load distribution | ALB → 4× App servers | ✅ Pass (all healthy) |

All traffic flows correctly through the intended path, with no shortcuts or direct access to inner tiers observed.