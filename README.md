# CE Lab: 3-Tier Application Architecture on AWS

A fully deployed, secure, 3-tier application architecture built on AWS, demonstrating separation of concerns between presentation, application, and data layers using VPC networking, security groups, and an Application Load Balancer.

**Live demo:** `http://three-tier-alb-35022730.eu-west-3.elb.amazonaws.com`

---

## Architecture Overview

This project implements a classic 3-tier architecture inside a single VPC (`10.0.0.0/16`) in `eu-west-3` (Paris), spread across two Availability Zones for high availability.

| Tier | Purpose | Subnets | Components |
|---|---|---|---|
| **Tier 1 — Presentation** | Public entry point | 2× public subnets | Application Load Balancer (ALB) |
| **Tier 2 — Application** | Business logic | 2× private subnets | 4× EC2 (Node.js app servers) |
| **Tier 3 — Data** | Data storage (simulated) | 2× private subnets | 1× EC2 (database placeholder) |

Full network and security details are documented in [`architecture/ARCHITECTURE.md`](architecture/ARCHITECTURE.md), [`architecture/NETWORK-DESIGN.md`](architecture/NETWORK-DESIGN.md), and [`architecture/SECURITY.md`](architecture/SECURITY.md).

A visual diagram is available at [`architecture/architecture-diagram.png`](architecture/architecture-diagram.png).

---

## Why 3-Tier Architecture?

Separating an application into three distinct tiers — presentation, application, and data — is a foundational cloud design pattern because it provides:

- **Independent scaling.** Each tier can scale on its own. This lab runs 4 app servers behind a load balancer, but only 1 database, since the app tier is the layer under the most load.
- **Defense in depth.** No single compromised layer gives an attacker a direct path to the data. A breach of the load balancer alone can't reach the database — traffic must legitimately pass through the app tier first.
- **Separation of concerns.** Presentation (routing/load balancing), application (business logic), and data (storage) can be developed, deployed, and maintained independently.
- **Fault isolation.** Instances in one AZ can fail without taking down the whole tier, since each tier is duplicated across two AZs.

---

## Security Considerations

Security is enforced at two levels: **network routing** and **security groups**.

### Network-level isolation
- Only **Tier 1 (public subnets)** has a route to an Internet Gateway.
- **Tier 2 and Tier 3 (private subnets)** have no inbound route from the internet — they can only reach the internet *outbound* via a NAT Gateway (e.g., for package installs), and cannot be reached *from* the internet at all.

### Security group chain of trust
| Security Group | Inbound Allowed From | Purpose |
|---|---|---|
| `alb-sg` | `0.0.0.0/0` on 80/443 | Public-facing, anyone can reach the load balancer |
| `app-tier-sg` | `alb-sg` only, on 80/443 | App servers only accept traffic that's passed through the ALB |
| `data-tier-sg` | `app-tier-sg` only, on 3306/5432 | Database only accepts traffic from the app tier |

This means even if someone obtained the private IP of an app server or the database, they could not connect to it directly from outside the VPC — the security groups only trust specific other security groups, not IP ranges.

Full rationale in [`architecture/SECURITY.md`](architecture/SECURITY.md).

---

## Traffic Flow

```
Internet
   │
   ▼  (HTTP 80/443, from 0.0.0.0/0)
┌─────────────────────────┐
│  Tier 1: ALB             │  alb-sg
│  (public subnets)        │
└─────────────────────────┘
   │
   ▼  (HTTP 80/443, from alb-sg only)
┌─────────────────────────┐
│  Tier 2: App Servers     │  app-tier-sg
│  (private subnets)       │  4× t3.micro, Node.js
└─────────────────────────┘
   │
   ▼  (3306/5432, from app-tier-sg only)
┌─────────────────────────┐
│  Tier 3: Database        │  data-tier-sg
│  (private subnets)       │  placeholder, simulates MySQL/PostgreSQL
└─────────────────────────┘
```

A request hits the ALB's public DNS, gets routed to one of four healthy app servers, which responds with a dashboard page showing live data pulled from the (simulated) database — proving connectivity across all three tiers.

Full test results in [`tests/end-to-end-test.md`](tests/end-to-end-test.md).

---

## What's Deployed

- **VPC:** `10.0.0.0/16` (`bootcamp-vpc`)
- **6 subnets** across 2 AZs (2 public, 2 app, 2 data)
- **3 security groups** enforcing tier isolation
- **1 Application Load Balancer** + target group with health checks on `/health`
- **4 application servers** (t3.micro, Amazon Linux 2, Node.js) running a dashboard app
- **1 database placeholder** (t3.micro) simulating MySQL (3306) and PostgreSQL (5432) listeners

See [`config/`](config/) for exact resource IDs, CIDR blocks, and configuration values.

---

## Future Improvements

- **Replace the database placeholder with real RDS.** This lab uses an EC2 instance simulating a database for cost/simplicity; a production setup would use Amazon RDS (Multi-AZ) for actual persistence, automated backups, and failover.
- **Add Auto Scaling** for the app tier instead of a fixed count of 4 instances, so capacity adjusts to real traffic.
- **HTTPS termination** on the ALB with an ACM certificate, rather than plain HTTP.
- **Infrastructure as Code.** This lab was built manually via AWS CLI commands for learning purposes; a production version should be defined in Terraform or CloudFormation for repeatability and version control.
- **Centralized logging/monitoring** via CloudWatch Logs and alarms on target health, similar to the monitoring lab (M2.06) done earlier in this bootcamp.
- **Bastion host or SSM Session Manager** for secure administrative access to private-subnet instances, rather than relying purely on the ALB for reachability testing.

---

## Troubleshooting Notes

Several real issues were hit and resolved during this build — documented in detail for reference:

1. **`t2.micro` not Free Tier eligible** in this AWS account → used `t3.micro` instead.
2. **`yum install nodejs` unavailable** on the Amazon Linux 2 AMI used here → required an alternate install method.
3. **NodeSource's Node 18.x requires glibc 2.28**, but this AL2 AMI only ships glibc 2.26 → downgraded to Node 16.x, which is compatible.
4. **Missing `pg` npm dependency** — `server.js` imports the `pg` package, which must be explicitly installed via `npm install pg` in the instance's startup script, or the app crashes on boot.

This is a good demonstration of real-world cloud debugging: working through instance boot logs (`aws ec2 get-console-output`), target group health checks, and security group audits to isolate the actual root cause layer by layer.

---

## Repository Structure

```
ce-lab-three-tier-architecture/
├── README.md
├── architecture/
│   ├── ARCHITECTURE.md
│   ├── SECURITY.md
│   ├── NETWORK-DESIGN.md
│   └── architecture-diagram.png
├── config/
│   ├── vpc-subnets.txt
│   ├── security-groups.txt
│   ├── instances.txt
│   └── load-balancer.txt
├── app/
│   ├── server.js
│   ├── app-userdata.sh
│   └── db-userdata.sh
└── tests/
    ├── traffic-flow-test.md
    ├── security-test.md
    └── end-to-end-test.md
```

---

*Cloud Engineering Bootcamp — Ironhack, Week 3 Lab*