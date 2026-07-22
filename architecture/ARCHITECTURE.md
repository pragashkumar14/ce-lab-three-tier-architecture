# Architecture Documentation

## Overview

This document describes the detailed architecture of the 3-tier application deployed for this lab, including component specifications, deployment topology, and design rationale.

---

## Deployment Topology

**Region:** `eu-west-3` (Paris)
**VPC:** `bootcamp-vpc` — `10.0.0.0/16`
**Availability Zones used:** `eu-west-3a`, `eu-west-3b`

Every tier is duplicated across both AZs, so the loss of a single AZ does not take down any tier entirely.

---

## Tier 1: Presentation Layer

**Purpose:** Single public entry point for all incoming traffic.

| Component | Detail |
|---|---|
| Type | Application Load Balancer (ALB) |
| Scheme | Internet-facing |
| Listener | HTTP, port 80 |
| Subnets | `public-subnet-1a` (10.0.1.0/24), `public-subnet-1b` (10.0.2.0/24) |
| Security Group | `alb-sg` |
| Target Group | `three-tier-app-tg` (HTTP:80, health check path `/health`) |

The ALB is the *only* component in this architecture with a public IP / public DNS name. It distributes incoming requests across all healthy targets in Tier 2, and continuously runs health checks against each target's `/health` endpoint (checking every 30 seconds).

---

## Tier 2: Application Layer

**Purpose:** Runs the application's business logic; the only tier that can talk to the database.

| Component | Detail |
|---|---|
| Instances | 4× EC2, `t3.micro`, Amazon Linux 2 |
| Distribution | 2 per AZ (2× in `private-subnet-1a`, 2× in `private-subnet-1b`) |
| Subnets | `private-subnet-1a` (10.0.11.0/24), `private-subnet-1b` (10.0.12.0/24) |
| Security Group | `app-tier-sg` |
| Application | Node.js HTTP server (`server.js`), listening on port 80 |
| Endpoints | `/` (dashboard), `/health` (health check), `/api/stats` (JSON data) |

Each instance runs identical code, installed and started automatically via an EC2 user-data script at boot (see [`app-userdata.sh`](../app/app-userdata.sh)). No instance in this tier has a public IP — they can only be reached via the ALB, and can only reach the internet outbound through the NAT Gateway (for package installation during boot).

---

## Tier 3: Data Layer

**Purpose:** Simulates a database backend for the application tier.

| Component | Detail |
|---|---|
| Instance | 1× EC2, `t3.micro`, Amazon Linux 2 |
| Subnet | `data-subnet-1a` (10.0.21.0/24) |
| Private IP | `10.0.21.10` (fixed, matches app tier's expected `DB_HOST`) |
| Security Group | `data-tier-sg` |
| Simulated services | TCP listeners on 3306 (MySQL) and 5432 (PostgreSQL), returning a static JSON health payload |

In a production environment, this tier would be replaced with **Amazon RDS** (see Future Improvements in the main README) rather than a self-managed EC2 instance. It's implemented as an EC2 placeholder here purely to demonstrate the networking and security group patterns without incurring RDS costs during the lab.

---

## Design Decisions

**Why 4 app servers but only 1 database instance?**
The application tier is the layer expected to handle the most concurrent load (serving all HTTP requests), so it's built for redundancy and horizontal capacity across both AZs. The database placeholder is a single instance since it's not a real, load-bearing component in this lab — in production it would be replaced by a Multi-AZ RDS deployment instead of manually running multiple database EC2 instances.

**Why a fixed private IP for the database (`10.0.21.10`)?**
The application code (`server.js`) reads `DB_HOST` from an environment variable at startup, set by the instance's user-data script. Pinning the database's IP means every app server can be configured with the same static value, rather than needing service discovery — appropriate for a lab environment, though a production setup would use RDS's DNS endpoint or a service discovery mechanism instead.

**Why separate route tables for public vs private subnets?**
This is what actually enforces the public/private distinction at the network layer, independently of security groups. Even if a security group were misconfigured to allow broader access, the private subnets still have no route back to the internet, so they remain unreachable from outside the VPC.

---

## Component Summary Table

| Resource | ID / Name | Notes |
|---|---|---|
| VPC | `bootcamp-vpc` | 10.0.0.0/16 |
| ALB | `three-tier-alb` | Public DNS: `three-tier-alb-35022730.eu-west-3.elb.amazonaws.com` |
| Target Group | `three-tier-app-tg` | HTTP:80, health check `/health` |
| App Servers | `app-server-1a-1`, `app-server-1a-2`, `app-server-1b-1`, `app-server-1b-2` | t3.micro |
| Database | `database-1a` | t3.micro, static IP 10.0.21.10 |

Exact resource IDs are recorded in [`config/instances.txt`](../config/instances.txt) and [`config/load-balancer.txt`](../config/load-balancer.txt).