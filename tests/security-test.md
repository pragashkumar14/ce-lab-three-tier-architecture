# Security Isolation Test

This document records tests that verify Tier 2 and Tier 3 cannot be reached directly from the internet, and that access is only possible through the intended path (via the ALB).

---

## Test 1: Direct Access to Database from the Internet (should FAIL)

**Command (run from local machine, outside the VPC):**
```bash
nc -zv 10.0.21.10 3306
```

**Expected:** Connection timeout or refused — private IPs are not routable from the public internet, and even if they were, `data-tier-sg` only accepts traffic from `app-tier-sg`.

**Result:** ✅ **PASS (failed to connect, as intended)**
The connection did not succeed. `10.0.21.10` is a private IP inside `data-subnet-1a`, which has no route from an Internet Gateway — the private route table only routes outbound traffic via a NAT Gateway, with no path for inbound connections at all. This is expected and correct behavior.

---

## Test 2: Direct Access to App Server from the Internet (should FAIL)

**Command:**
```bash
curl http://10.0.11.10
```

**Expected:** Timeout — no route from the internet into the private app-tier subnet.

**Result:** ✅ **PASS (timed out, as intended)**
Same reasoning as Test 1: private subnets have no inbound route from the Internet Gateway, and `app-tier-sg` only accepts inbound traffic from `alb-sg` in any case. Two independent layers (routing + security groups) both block this path.

---

## Test 3: Security Group Rule Audit

Rather than SSH-ing into a private instance (which would require standing up a temporary bastion host), isolation was verified directly by auditing the live security group rules via the AWS CLI:

**Command:**
```bash
aws ec2 describe-security-groups --group-ids sg-00a3763952f61920f --query 'SecurityGroups[0].IpPermissions'
```

**Result:** ✅ **PASS**
Confirmed `app-tier-sg` only allows inbound traffic on ports 80/443 from `alb-sg` (`sg-06f8b490ffd4fda36`) — no `0.0.0.0/0` rule exists on this security group at all.

**Command:**
```bash
aws ec2 describe-security-groups --group-ids sg-0a485d1b70e2043a5 --query 'SecurityGroups[0].IpPermissions'
```

**Result:** ✅ **PASS**
Confirmed `data-tier-sg` only allows inbound traffic on ports 3306/5432 from `app-tier-sg` (`sg-00a3763952f61920f`) — again, no public CIDR rule present.

---

## Test 4: Legitimate Path Still Works

**Command:**
```bash
curl http://three-tier-alb-35022730.eu-west-3.elb.amazonaws.com
```

**Expected:** Success — this is the one path that *should* work, proving isolation blocks illegitimate access without blocking legitimate access.

**Result:** ✅ **PASS** — returned the full dashboard, confirming the isolation rules are correctly scoped (deny by default, allow only the specific intended path) rather than accidentally blocking everything.

---

## Summary

| Test | Expected | Result |
|---|---|---|
| Direct DB access from internet | Fail/timeout | ✅ Pass (failed as expected) |
| Direct app server access from internet | Fail/timeout | ✅ Pass (failed as expected) |
| app-tier-sg rule audit | Only allows alb-sg | ✅ Pass |
| data-tier-sg rule audit | Only allows app-tier-sg | ✅ Pass |
| Legitimate path via ALB | Succeeds | ✅ Pass |

**Note on methodology:** the lab's original Test 4 suggested SSH-ing directly into an app server to test outbound connectivity to the database and internet (via NAT). This lab environment does not include a bastion host, so that specific test was not performed via live SSH; isolation was instead confirmed through direct security group rule inspection (Test 3 above) and by observing that the application itself successfully reaches the database through the intended path (Test 4, and see `traffic-flow-test.md`), which indirectly confirms the app tier *can* reach the data tier as designed.