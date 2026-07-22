#!/bin/bash
# This simulates a database server
# In production, you'd use RDS, not EC2

yum update -y
yum install -y nc netcat

# Create simple TCP listener on port 3306 (MySQL)
while true; do
  echo -e "HTTP/1.1 200 OK\n\n{\"status\":\"db_healthy\",\"connections\":5}" | nc -l -p 3306
done &

# Create simple TCP listener on port 5432 (PostgreSQL)
while true; do
  echo -e "HTTP/1.1 200 OK\n\n{\"status\":\"db_healthy\",\"connections\":5}" | nc -l -p 5432
done &

echo "Database placeholder running on ports 3306 and 5432"
Database Instance: i-0dd7b7e6a96852f20