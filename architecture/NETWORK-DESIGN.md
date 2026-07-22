# Network Design Documentation

## Overview

This document describes the VPC, subnet, and routing design for the 3-tier architecture — the network-layer foundation that the security groups (see [`SECURITY.md`](SECURITY.md)) build on top of.

---

## VPC

| Property | Value |
|---|---|
| Name | `bootcamp-vpc` |
| CIDR Block | `10.0.0.0/16` (65,536 addresses) |
| Region | `eu-west-3` (Paris) |
| Availability Zones used | `eu-west-3a`, `eu-west-3b` |

---

## Subnet Layout

Each tier has two subnets — one per Availability Zone — for redundancy. Subnet sizing (`/24`, 256 addresses each) provides ample headroom for this lab's scale while leaving room to grow.

| Tier | Subnet Name | CIDR Block | AZ | Type |
|---|---|---|---|---|
| 1 — Presentation | `public-subnet-1a` | `10.0.1.0/24` | eu-west-3a | Public |
| 1 — Presentation | `public-subnet-1b` | `10.0.2.0/24` | eu-west-3b | Public |
| 2 — Application | `private-subnet-1a` | `10.0.11.0/24` | eu-west-3a | Private |
| 2 — Application | `private-subnet-1b` | `10.0.12.0/24` | eu-west-3b | Private |
| 3 — Data | `data-subnet-1a` | `10.0.21.0/24` | eu-west-3a | Private |
| 3 — Data | `data-subnet-1b` | `10.0.22.0/24` | eu-west-3b | Private |

**Numbering convention:** the second octet groups subnets by tier (`.1`/`.2` = public, `.11`/`.12` = app, `.21`/`.22` = data), making it easy to identify a subnet's tier at a glance from its CIDR block alone.

---

## Route Tables

Three route tables control where traffic can flow — this is what actually creates the "public" vs "private" distinction, independent of security groups.

### `public-rt` (associated with both public subnets)

| Destination | Target |
|---|---|
| `10.0.0.0/16` | local |
| `0.0.0.0/0` | Internet Gateway |

Resources in these subnets (the ALB) have a direct route to the internet in both directions.

### `private-rt` (associated with all 4 private subnets — app and data tiers)

| Destination | Target |
|---|---|
| `10.0.0.0/16` | local |
| `0.0.0.0/0` | NAT Gateway |

Resources here can initiate **outbound** connections to the internet (e.g., for `yum`/`npm` package installs at boot) via the NAT Gateway, but nothing on the internet can initiate an **inbound** connection to them — there is no route in.

### Default/unused route table

A third, unassociated route table exists in the VPC with only the local route — not used by this architecture, left over from initial VPC setup.

---

## NAT Gateway

| Property | Value |
|---|---|
| Placement | Public subnet (`public-subnet-1a`) |
| Purpose | Allows private-subnet instances (app tier, data tier) outbound internet access without exposing them to inbound connections |

This is why app servers and the database instance can run `yum update`, install Node.js, etc. during boot despite having no public IP.

---

## Why This Matters: Two Independent Isolation Mechanisms

The private subnets are protected by **two separate, independent mechanisms**:

1. **Security groups** — explicit allow-rules based on source security group (see `SECURITY.md`)
2. **Routing** — no route exists from the Internet Gateway into these subnets at all

Even in the (hypothetical) case of a security group misconfiguration that accidentally allowed `0.0.0.0/0`, the private subnets would *still* be unreachable from the internet, because there is no routing path for that traffic to physically arrive on. This redundancy is a deliberate defense-in-depth choice, not an accident of the two systems happening to agree.

---

## Verified Behavior

This design was validated directly during testing (see [`tests/security-test.md`](../tests/security-test.md)):
- Attempts to reach `10.0.21.10:3306` (database) and `10.0.11.x:80` (app servers) directly from outside the VPC timed out, as expected — these are private IPs with no route from the public internet.
- Traffic through the intended path (Internet → ALB public DNS → app server → simulated database) succeeded and returned correct data end-to-end.