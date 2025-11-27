# AWS Console Tutorial: Docker Swarm Infrastructure Setup

This tutorial walks you through creating a Docker Swarm cluster on AWS using the AWS Management Console. By the end, you'll have a 3-node cluster (1 manager + 2 workers) ready to run containerized applications.

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Architecture Overview](#architecture-overview)
3. [Step 1: Create a VPC](#step-1-create-a-vpc)
4. [Step 2: Create an Internet Gateway](#step-2-create-an-internet-gateway)
5. [Step 3: Create a Public Subnet](#step-3-create-a-public-subnet)
6. [Step 4: Configure Route Table](#step-4-configure-route-table)
7. [Step 5: Create Security Groups](#step-5-create-security-groups)
8. [Step 6: Create an SSH Key Pair](#step-6-create-an-ssh-key-pair)
9. [Step 7: Allocate an Elastic IP](#step-7-allocate-an-elastic-ip)
10. [Step 8: Launch EC2 Instances](#step-8-launch-ec2-instances)
11. [Step 9: Associate Elastic IP](#step-9-associate-elastic-ip)
12. [Step 10: SSH Commands for Instance Configuration](#step-10-ssh-commands-for-instance-configuration)
13. [Step 11: Initialize Docker Swarm](#step-11-initialize-docker-swarm)
14. [Step 12: Deploy Application Stacks](#step-12-deploy-application-stacks)
15. [Cost Estimation](#cost-estimation)
16. [Cleanup](#cleanup)

---

## Prerequisites

- An AWS account with appropriate permissions (EC2, VPC, IAM)
- A domain name (for SSL certificates with Let's Encrypt)
- Basic understanding of networking concepts
- SSH client installed on your local machine

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                        AWS VPC (10.0.0.0/16)                    │
│  ┌───────────────────────────────────────────────────────────┐  │
│  │              Public Subnet (10.0.1.0/24)                  │  │
│  │                                                           │  │
│  │  ┌─────────────────┐  ┌──────────────┐  ┌──────────────┐  │  │
│  │  │  Manager Node   │  │   Worker 1   │  │   Worker 2   │  │  │
│  │  │   t3.medium     │  │   t3.small   │  │   t3.small   │  │  │
│  │  │   30GB gp3      │  │   20GB gp3   │  │   20GB gp3   │  │  │
│  │  │                 │  │              │  │              │  │  │
│  │  │ • Traefik       │  │ • Pgvector   │  │ • Redis      │  │  │
│  │  │ • Portainer     │  │              │  │              │  │  │
│  │  │ • N8N           │  │              │  │              │  │  │
│  │  │ • Chatwoot      │  │              │  │              │  │  │
│  │  │                 │  │              │  │              │  │  │
│  │  │ Elastic IP ─────│──│──────────────│──│──────────────│  │  │
│  │  └─────────────────┘  └──────────────┘  └──────────────┘  │  │
│  └───────────────────────────────────────────────────────────┘  │
│                              │                                  │
│                     Internet Gateway                            │
└─────────────────────────────────│───────────────────────────────┘
                                  │
                              Internet
```

---

## Step 1: Create a VPC

1. Navigate to **VPC** → **Your VPCs** → **Create VPC**
2. Configure the VPC:
   - **Name tag**: `docker-swarm-vpc`
   - **IPv4 CIDR block**: `10.0.0.0/16`
   - **IPv6 CIDR block**: No IPv6 CIDR block
   - **Tenancy**: Default
3. Click **Create VPC**
4. After creation, select the VPC and click **Actions** → **Edit VPC settings**
5. Enable:
   - ✅ **Enable DNS hostnames**
   - ✅ **Enable DNS resolution**
6. Click **Save**

---

## Step 2: Create an Internet Gateway

1. Navigate to **VPC** → **Internet Gateways** → **Create internet gateway**
2. Configure:
   - **Name tag**: `docker-swarm-igw`
3. Click **Create internet gateway**
4. Select the newly created IGW → **Actions** → **Attach to VPC**
5. Select `docker-swarm-vpc` → **Attach internet gateway**

---

## Step 3: Create a Public Subnet

1. Navigate to **VPC** → **Subnets** → **Create subnet**
2. Configure:
   - **VPC ID**: Select `docker-swarm-vpc`
   - **Subnet name**: `docker-swarm-public-subnet`
   - **Availability Zone**: `us-east-1a` (or your preferred AZ)
   - **IPv4 CIDR block**: `10.0.1.0/24`
3. Click **Create subnet**
4. Select the subnet → **Actions** → **Edit subnet settings**
5. Enable:
   - ✅ **Enable auto-assign public IPv4 address**
6. Click **Save**

---

## Step 4: Configure Route Table

1. Navigate to **VPC** → **Route Tables**
2. Find the route table associated with `docker-swarm-vpc` (created automatically)
3. Click on it, then go to **Routes** tab → **Edit routes**
4. Add route:
   - **Destination**: `0.0.0.0/0`
   - **Target**: Select the Internet Gateway (`docker-swarm-igw`)
5. Click **Save changes**
6. Go to **Subnet associations** tab → **Edit subnet associations**
7. Select `docker-swarm-public-subnet` → **Save associations**
8. Rename the route table:
   - **Name**: `docker-swarm-public-rt`

---

## Step 5: Create Security Groups

### 5.1 Create Worker Security Group (First)

> **Note**: Create the worker security group first because the manager security group will reference it.

1. Navigate to **EC2** → **Security Groups** → **Create security group**
2. Configure:
   - **Security group name**: `docker-swarm-worker-sg`
   - **Description**: `Security group for Docker Swarm workers`
   - **VPC**: Select `docker-swarm-vpc`

3. **Inbound Rules** - Click **Add rule** for each:

   | Type        | Protocol | Port Range | Source              | Description              |
   |-------------|----------|------------|---------------------|--------------------------|
   | SSH         | TCP      | 22         | Your IP/32          | SSH access               |
   | Custom TCP  | TCP      | 7946       | This security group | Node discovery TCP       |
   | Custom UDP  | UDP      | 7946       | This security group | Node discovery UDP       |
   | Custom UDP  | UDP      | 4789       | This security group | Overlay network          |

4. **Outbound Rules** (default allows all outbound - keep it):

   | Type        | Protocol | Port Range | Destination | Description    |
   |-------------|----------|------------|-------------|----------------|
   | All traffic | All      | All        | 0.0.0.0/0   | All outbound   |

5. Click **Create security group**

### 5.2 Create Manager Security Group

1. Navigate to **EC2** → **Security Groups** → **Create security group**
2. Configure:
   - **Security group name**: `docker-swarm-manager-sg`
   - **Description**: `Security group for Docker Swarm manager`
   - **VPC**: Select `docker-swarm-vpc`

3. **Inbound Rules** - Click **Add rule** for each:

   | Type        | Protocol | Port Range | Source                    | Description              |
   |-------------|----------|------------|---------------------------|--------------------------|
   | SSH         | TCP      | 22         | Your IP/32                | SSH access               |
   | HTTP        | TCP      | 80         | 0.0.0.0/0                 | HTTP                     |
   | HTTPS       | TCP      | 443        | 0.0.0.0/0                 | HTTPS                    |
   | Custom TCP  | TCP      | 2377       | docker-swarm-worker-sg    | Swarm management         |
   | Custom TCP  | TCP      | 2377       | This security group       | Swarm management (self)  |
   | Custom TCP  | TCP      | 7946       | docker-swarm-worker-sg    | Node discovery TCP       |
   | Custom UDP  | UDP      | 7946       | docker-swarm-worker-sg    | Node discovery UDP       |
   | Custom UDP  | UDP      | 4789       | docker-swarm-worker-sg    | Overlay network          |
   | Custom TCP  | TCP      | 7946       | This security group       | Node discovery TCP (self)|
   | Custom UDP  | UDP      | 7946       | This security group       | Node discovery UDP (self)|
   | Custom UDP  | UDP      | 4789       | This security group       | Overlay network (self)   |

4. Click **Create security group**

### 5.3 Update Worker Security Group

Now add rules to allow traffic from the manager:

1. Select `docker-swarm-worker-sg` → **Edit inbound rules**
2. Add these rules:

   | Type        | Protocol | Port Range | Source                    | Description                    |
   |-------------|----------|------------|---------------------------|--------------------------------|
   | Custom TCP  | TCP      | 7946       | docker-swarm-manager-sg   | Node discovery TCP from manager|
   | Custom UDP  | UDP      | 7946       | docker-swarm-manager-sg   | Node discovery UDP from manager|
   | Custom UDP  | UDP      | 4789       | docker-swarm-manager-sg   | Overlay network from manager   |

3. Click **Save rules**

---

## Step 6: Create an SSH Key Pair

1. Navigate to **EC2** → **Key Pairs** → **Create key pair**
2. Configure:
   - **Name**: `docker-swarm-key`
   - **Key pair type**: RSA
   - **Private key file format**: `.pem` (for Linux/macOS) or `.ppk` (for PuTTY on Windows)
3. Click **Create key pair**
4. The private key file will download automatically. **Save it securely!**
5. On Linux/macOS, set proper permissions:
   ```bash
   chmod 400 ~/Downloads/docker-swarm-key.pem
   ```

---

## Step 7: Allocate an Elastic IP

1. Navigate to **EC2** → **Elastic IPs** → **Allocate Elastic IP address**
2. Keep the default settings and click **Allocate**
3. Note the allocated IP address (you'll need it for DNS configuration)
4. Add a name tag: `docker-swarm-manager-eip`

---

## Step 8: Launch EC2 Instances

### 8.1 Launch Manager Node

1. Navigate to **EC2** → **Instances** → **Launch instances**
2. Configure:

   **Name and tags:**
   - **Name**: `docker-swarm-manager`
   - Add tag: **Key**: `Role`, **Value**: `manager`

   **Application and OS Images:**
   - Click **Browse more AMIs**
   - Search for `Amazon Linux 2023`
   - Select: **Amazon Linux 2023 AMI** (x86_64, HVM, gp3)

   **Instance type:**
   - Select: `t3.medium`

   **Key pair:**
   - Select: `docker-swarm-key`

   **Network settings:**
   - Click **Edit**
   - **VPC**: Select `docker-swarm-vpc`
   - **Subnet**: Select `docker-swarm-public-subnet`
   - **Auto-assign public IP**: Enable
   - **Firewall (security groups)**: Select existing security group
   - Select: `docker-swarm-manager-sg`

   **Configure storage:**
   - **Size**: `30` GiB
   - **Volume type**: gp3
   - **Encrypted**: Yes (use default KMS key)

   **Advanced details:**
   - Expand and scroll to **User data**
   - Paste this script:

   ```bash
   #!/bin/bash
   set -e

   # Update system
   dnf update -y

   # Install Docker
   dnf install -y docker
   systemctl enable docker
   systemctl start docker

   # Add ec2-user to docker group
   usermod -aG docker ec2-user

   # Install Docker Compose plugin
   mkdir -p /usr/local/lib/docker/cli-plugins
   curl -SL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
     -o /usr/local/lib/docker/cli-plugins/docker-compose
   chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
   ```

3. Click **Launch instance**

### 8.2 Launch Worker Nodes (x2)

Repeat for each worker (or launch 2 at once):

1. Navigate to **EC2** → **Instances** → **Launch instances**
2. Configure:

   **Name and tags:**
   - **Name**: `docker-swarm-worker-1` (or `docker-swarm-worker-2`)
   - Add tag: **Key**: `Role`, **Value**: `worker`

   **Application and OS Images:**
   - Select: **Amazon Linux 2023 AMI**

   **Instance type:**
   - Select: `t3.small`

   **Key pair:**
   - Select: `docker-swarm-key`

   **Network settings:**
   - **VPC**: `docker-swarm-vpc`
   - **Subnet**: `docker-swarm-public-subnet`
   - **Auto-assign public IP**: Enable
   - **Security group**: Select `docker-swarm-worker-sg`

   **Configure storage:**
   - **Size**: `20` GiB
   - **Volume type**: gp3
   - **Encrypted**: Yes

   **Advanced details → User data:**
   - Use the same user data script as the manager

3. Click **Launch instance**
4. Repeat for the second worker node

---

## Step 9: Associate Elastic IP

1. Navigate to **EC2** → **Elastic IPs**
2. Select `docker-swarm-manager-eip`
3. Click **Actions** → **Associate Elastic IP address**
4. Configure:
   - **Resource type**: Instance
   - **Instance**: Select `docker-swarm-manager`
5. Click **Associate**

---

## Step 10: SSH Commands for Instance Configuration

> **Important**: Wait 2-3 minutes after launching instances for the user data script to complete.

### 10.1 Connect to Manager Node

```bash
# Connect to the manager using the Elastic IP
ssh -i ~/Downloads/docker-swarm-key.pem ec2-user@<MANAGER_ELASTIC_IP>
```

### 10.2 Verify Docker Installation (All Nodes)

After connecting via SSH, run these commands to verify the setup:

```bash
# Check Docker is running
sudo systemctl status docker

# Verify Docker version
docker --version

# Verify Docker Compose
docker compose version

# Test Docker functionality (should show "Hello from Docker!")
docker run --rm hello-world
```

**If Docker isn't installed yet** (user data still running), wait and check:

```bash
# Check cloud-init status
cloud-init status

# View user data script output
sudo cat /var/log/cloud-init-output.log
```

### 10.3 Manual Docker Installation (If Needed)

If the user data script didn't run, install Docker manually on Amazon Linux 2023:

```bash
# Update the system
sudo dnf update -y

# Install Docker
sudo dnf install -y docker

# Enable and start Docker
sudo systemctl enable docker
sudo systemctl start docker

# Add ec2-user to docker group (logout/login required after)
sudo usermod -aG docker ec2-user

# Install Docker Compose plugin
sudo mkdir -p /usr/local/lib/docker/cli-plugins
sudo curl -SL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose

# Apply group changes without logout
newgrp docker

# Verify installation
docker --version
docker compose version
```

### 10.4 Install Additional Utilities (Optional but Recommended)

```bash
# Install useful tools
sudo dnf install -y htop git jq tree vim-enhanced

# Install Apache utilities for generating htpasswd
sudo dnf install -y httpd-tools
```

---

## Step 11: Initialize Docker Swarm

### 11.1 Initialize Swarm on Manager Node

SSH into the manager and run:

```bash
# Get the private IP of the manager
MANAGER_PRIVATE_IP=$(hostname -I | awk '{print $1}')
echo "Manager Private IP: $MANAGER_PRIVATE_IP"

# Initialize Docker Swarm
docker swarm init --advertise-addr $MANAGER_PRIVATE_IP

# The output will show a join token command - SAVE THIS!
```

**Expected output:**

```
Swarm initialized: current node (xxxxx) is now a manager.

To add a worker to this swarm, run the following command:

    docker swarm join --token SWMTKN-1-xxxxxxxxxxxxx <MANAGER_PRIVATE_IP>:2377
```

### 11.2 Create Overlay Networks

On the manager node:

```bash
# Create the Traefik public network
docker network create --driver overlay --attachable traefik-public

# Create the internal services network
docker network create --driver overlay --attachable internal

# Verify networks
docker network ls
```

### 11.3 Get the Worker Join Token

If you need to retrieve the token again:

```bash
# Get the worker join command
docker swarm join-token worker
```

### 11.4 Join Worker Nodes to Swarm

SSH into each worker node and run the join command:

```bash
# Connect to worker 1
ssh -i ~/Downloads/docker-swarm-key.pem ec2-user@<WORKER_1_PUBLIC_IP>

# Run the join command (from the manager's output)
docker swarm join --token SWMTKN-1-xxxxxxxxxxxxx <MANAGER_PRIVATE_IP>:2377
```

Repeat for worker 2.

### 11.5 Verify Swarm Cluster

Back on the manager node:

```bash
# List all nodes in the swarm
docker node ls

# Expected output:
# ID            HOSTNAME         STATUS   AVAILABILITY   MANAGER STATUS   ENGINE VERSION
# abc123 *      ip-10-0-1-x      Ready    Active         Leader           24.x.x
# def456        ip-10-0-1-y      Ready    Active                          24.x.x
# ghi789        ip-10-0-1-z      Ready    Active                          24.x.x
```

### 11.6 Label Worker Nodes (For Service Placement)

```bash
# List nodes to get their IDs
docker node ls

# Label worker 1 for database workloads
docker node update --label-add role=database <WORKER_1_NODE_ID>

# Label worker 2 for cache workloads
docker node update --label-add role=cache <WORKER_2_NODE_ID>

# Verify labels
docker node inspect <NODE_ID> --format '{{ .Spec.Labels }}'
```

---

## Step 12: Deploy Application Stacks

### 12.1 Prepare Configuration Files

On the manager node, create the project directory:

```bash
# Create directory structure
mkdir -p ~/docker-swarm/{stacks,scripts}
cd ~/docker-swarm/scripts

# Create the environment file
cat > .env << 'EOF'
# Domain Configuration
DOMAIN=yourdomain.com
ACME_EMAIL=admin@yourdomain.com

# Traefik Dashboard Auth (generate with: htpasswd -nb admin yourpassword)
TRAEFIK_USERS=admin:$apr1$xxxxxxxx$yyyyyyyyyyyyyyyy

# Supabase / External PostgreSQL
SUPABASE_HOST=db.xxxx.supabase.co
SUPABASE_USER=postgres
SUPABASE_PASSWORD=your-supabase-password
SUPABASE_DB_NAME=postgres

# Chatwoot
CHATWOOT_SECRET_KEY_BASE=your-64-char-secret-key

# N8N
N8N_DB_NAME=n8n
N8N_ENCRYPTION_KEY=your-32-char-encryption-key
N8N_BASIC_AUTH_USER=admin
N8N_BASIC_AUTH_PASSWORD=secure-password

# Pgvector (Local)
PGVECTOR_USER=postgres
PGVECTOR_PASSWORD=secure-pgvector-password
PGVECTOR_DB=vectors

# Timezone
TIMEZONE=UTC
EOF

# Edit with your actual values
vim .env
```

### 12.2 Generate Traefik Dashboard Password

```bash
# Generate htpasswd for Traefik dashboard
# Install httpd-tools if needed: sudo dnf install -y httpd-tools
htpasswd -nb admin your-secure-password

# Output example: admin:$apr1$xxxxxxxx$yyyyyyyyyyyyyyyy
# Copy this to TRAEFIK_USERS in .env (escape $ as $$)
```

### 12.3 Generate Secret Keys

```bash
# Generate N8N encryption key (32 characters)
openssl rand -hex 16

# Generate Chatwoot secret key (64 characters)
openssl rand -hex 32
```

### 12.4 Clone Stack Files

```bash
# Clone the repository to get stack files
cd ~/docker-swarm
git clone https://github.com/Liviofrol/n8n-templates.git temp
cp -r temp/aws-docker-swarm/stacks/* ~/docker-swarm/stacks/
rm -rf temp

# Or create them manually (see repository for full stack files)
```

### 12.5 Deploy Stacks

```bash
# Load environment variables
cd ~/docker-swarm/scripts
set -a && source .env && set +a

# Deploy Traefik (reverse proxy)
docker stack deploy -c ~/docker-swarm/stacks/traefik.yml traefik
sleep 10

# Deploy Redis
docker stack deploy -c ~/docker-swarm/stacks/redis.yml redis
sleep 5

# Deploy Pgvector
docker stack deploy -c ~/docker-swarm/stacks/pgvector.yml pgvector
sleep 5

# Deploy Portainer
docker stack deploy -c ~/docker-swarm/stacks/portainer.yml portainer
sleep 5

# Deploy N8N
docker stack deploy -c ~/docker-swarm/stacks/n8n.yml n8n
sleep 5

# Deploy Chatwoot
docker stack deploy -c ~/docker-swarm/stacks/chatwoot.yml chatwoot
```

### 12.6 Verify Deployment

```bash
# List all services
docker service ls

# Check service logs
docker service logs traefik_traefik
docker service logs n8n_n8n

# Check service tasks (containers)
docker service ps traefik_traefik
docker service ps n8n_n8n
```

### 12.7 Configure DNS Records

Add these DNS records pointing to your **Manager Elastic IP**:

| Type | Name      | Value                |
|------|-----------|----------------------|
| A    | @         | `<ELASTIC_IP>`       |
| A    | traefik   | `<ELASTIC_IP>`       |
| A    | portainer | `<ELASTIC_IP>`       |
| A    | n8n       | `<ELASTIC_IP>`       |
| A    | chatwoot  | `<ELASTIC_IP>`       |

Or use a wildcard:

| Type | Name | Value          |
|------|------|----------------|
| A    | *    | `<ELASTIC_IP>` |

### 12.8 Access Your Services

After DNS propagation (may take a few minutes):

- **Traefik Dashboard**: https://traefik.yourdomain.com
- **Portainer**: https://portainer.yourdomain.com
- **N8N**: https://n8n.yourdomain.com
- **Chatwoot**: https://chatwoot.yourdomain.com

---

## Useful SSH Commands Reference

### System Management

```bash
# Check system resources
htop

# View disk usage
df -h

# Check memory
free -h

# View running processes
ps aux | head -20
```

### Docker Swarm Commands

```bash
# View swarm info
docker info | grep -A 20 "Swarm"

# List all nodes
docker node ls

# List all services
docker service ls

# View service details
docker service inspect <service-name>

# Scale a service
docker service scale <service-name>=3

# View service logs (follow mode)
docker service logs -f <service-name>

# View service tasks/containers
docker service ps <service-name>

# Remove a stack
docker stack rm <stack-name>

# View all stacks
docker stack ls

# View stack services
docker stack services <stack-name>
```

### Troubleshooting Commands

```bash
# Check Docker daemon logs
sudo journalctl -u docker -f

# View container logs
docker logs <container-id>

# Execute command in running container
docker exec -it <container-id> /bin/sh

# Inspect network
docker network inspect traefik-public

# Check port usage
sudo ss -tlnp

# Test connectivity between nodes
ping <other-node-private-ip>

# Check firewall status (Amazon Linux 2023 uses firewalld)
sudo systemctl status firewalld
```

### Maintenance Commands

```bash
# Update all packages
sudo dnf update -y

# Prune unused Docker resources
docker system prune -a --volumes

# View Docker disk usage
docker system df

# Restart Docker service
sudo systemctl restart docker

# Backup Docker volumes
docker run --rm -v <volume-name>:/source -v $(pwd):/backup alpine tar czf /backup/backup.tar.gz -C /source .
```

---

## Cost Estimation

| Resource               | Specification      | Monthly Cost (approx.) |
|------------------------|--------------------|------------------------|
| Manager Node           | t3.medium          | ~$30                   |
| Worker Node 1          | t3.small           | ~$15                   |
| Worker Node 2          | t3.small           | ~$15                   |
| Elastic IP (attached)  | -                  | Free                   |
| Storage (70GB gp3)     | 30GB + 20GB + 20GB | ~$6                    |
| Data Transfer          | Variable           | ~$5                    |
| **Total**              |                    | **~$71/month**         |

---

## Cleanup

To avoid ongoing charges, delete resources in this order:

1. **Remove Docker Stacks** (on manager):
   ```bash
   docker stack rm chatwoot n8n portainer pgvector redis traefik
   ```

2. **Terminate EC2 Instances**:
   - EC2 → Instances → Select all instances → Instance state → Terminate

3. **Release Elastic IP**:
   - EC2 → Elastic IPs → Select → Actions → Release

4. **Delete Security Groups**:
   - EC2 → Security Groups → Delete (manager first, then worker)

5. **Delete Subnet**:
   - VPC → Subnets → Delete

6. **Detach and Delete Internet Gateway**:
   - VPC → Internet Gateways → Detach from VPC → Delete

7. **Delete Route Table** (if custom):
   - VPC → Route Tables → Delete

8. **Delete VPC**:
   - VPC → Your VPCs → Delete

9. **Delete Key Pair** (optional):
   - EC2 → Key Pairs → Delete

---

## Next Steps

- Set up automated backups for your data
- Configure monitoring with CloudWatch
- Set up alerts for instance health
- Consider using AWS Secrets Manager for sensitive configuration
- Implement log aggregation with CloudWatch Logs or a dedicated solution

---

## Troubleshooting Common Issues

### Docker service won't start
```bash
sudo systemctl status docker
sudo journalctl -u docker --no-pager -n 50
```

### Worker can't join swarm
- Verify security group rules allow port 2377 from workers to manager
- Check if worker can reach manager: `telnet <MANAGER_PRIVATE_IP> 2377`

### Services not accessible
- Verify DNS records point to Elastic IP
- Check Traefik logs: `docker service logs traefik_traefik`
- Verify Let's Encrypt rate limits haven't been exceeded

### Container keeps restarting
```bash
docker service ps <service-name> --no-trunc
docker service logs <service-name>
```
