# Security Documentation

## Overview

This document details the security group design for the 3-tier architecture, the rationale behind each rule, and how the design enforces defense-in-depth across the presentation, application, and data layers.

---

## Security Groups

Three security groups form a **chain of trust**, where each tier only accepts traffic from the specific security group in front of it — never from raw IP ranges (except at the very edge, where the ALB must accept traffic from the public internet).

### 1. `alb-sg` — Load Balancer Security Group

| Direction | Port | Protocol | Source/Destination | Purpose |
|---|---|---|---|---|
| Inbound | 80 | TCP | `0.0.0.0/0` | Allow public HTTP traffic |
| Inbound | 443 | TCP | `0.0.0.0/0` | Allow public HTTPS traffic (reserved for future TLS) |

This is the **only** security group in the architecture open to the entire internet, because the ALB is the intended single public entry point.

### 2. `app-tier-sg` — Application Server Security Group

| Direction | Port | Protocol | Source/Destination | Purpose |
|---|---|---|---|---|
| Inbound | 80 | TCP | `alb-sg` | Only accept traffic that has passed through the ALB |
| Inbound | 443 | TCP | `alb-sg` | Reserved for future TLS passthrough |
| Outbound | 3306 | TCP | `data-tier-sg` | Allow app servers to query a MySQL-compatible database |
| Outbound | 5432 | TCP | `data-tier-sg` | Allow app servers to query a PostgreSQL-compatible database |

Critically, this security group does **not** accept inbound traffic from `0.0.0.0/0` at all — an app server cannot be reached directly from the internet even if someone knew its private IP, since (a) the security group would reject it, and (b) the private subnet has no route from the internet regardless.

### 3. `data-tier-sg` — Database Security Group

| Direction | Port | Protocol | Source/Destination | Purpose |
|---|---|---|---|---|
| Inbound | 3306 | TCP | `app-tier-sg` | Only the app tier may query MySQL |
| Inbound | 5432 | TCP | `app-tier-sg` | Only the app tier may query PostgreSQL |

No outbound internet access is needed or granted from this tier — the database placeholder only needs to respond to the app tier.

---

## Why Security-Group-to-Security-Group References (Not CIDR Ranges)?

Every rule in this architecture (aside from the ALB's public-facing rule) references another **security group**, not an IP address or CIDR block. This has a meaningful advantage over IP-based rules:

- If an app server is terminated and replaced (as happened several times during this lab's troubleshooting), the new instance automatically inherits the correct access — because the rule is "anything in `app-tier-sg`," not "this specific IP address."
- It removes any need to track or update IP addresses as instances are replaced, scaled, or moved between AZs.

---

## Defense in Depth: Two Independent Layers

Isolation in this architecture is enforced at **two separate layers**, so that a misconfiguration in one layer doesn't fully compromise the architecture:

1. **Security groups** (described above) — control which traffic is *allowed*, based on source security group and port.
2. **Network routing** (see [`NETWORK-DESIGN.md`](NETWORK-DESIGN.md)) — controls whether traffic can *physically reach* a subnet at all. Private subnets have no route to/from an Internet Gateway, so even a wide-open security group rule (e.g., accidentally allowing `0.0.0.0/0`) would still not expose Tier 2 or Tier 3 to the internet, because there's no network path for that traffic to arrive on in the first place.

This two-layer design was validated directly during testing — see [`tests/security-test.md`](../tests/security-test.md).

---

## Threat Model Summary

| Threat | Mitigation |
|---|---|
| Direct internet access to app servers | No public IP; private subnet with no inbound internet route; security group only allows traffic from `alb-sg` |
| Direct internet access to database | No public IP; private subnet with no inbound internet route; security group only allows traffic from `app-tier-sg` |
| Compromised ALB used to pivot to database | ALB has no direct network path to the database tier — traffic must legitimately flow through an app server first |
| IP spoofing to bypass security groups | Security group rules reference security group IDs, not IP ranges, so spoofing a source IP does not grant membership in a trusted security group |
| Stale/incorrect access after instance replacement | Security-group-based rules apply automatically to any new instance associated with that security group |

---

## Known Limitations (Lab Scope)

- Traffic between tiers is plain HTTP, not HTTPS/TLS — acceptable for this internal lab environment, but a production deployment should encrypt in transit end-to-end.
- The database tier is a placeholder with no actual authentication (a real RDS deployment would add IAM database authentication or credential-based access as an additional control on top of network isolation).
- No AWS WAF or Shield is attached to the ALB in this lab; a production internet-facing ALB would typically add WAF rules for common web attack patterns.