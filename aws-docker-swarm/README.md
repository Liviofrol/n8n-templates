# AWS Docker Swarm Setup

Minimal, elegant Docker Swarm infrastructure on AWS with 1 manager + 2 workers.

## Architecture

```
┌─────────────────────────────────────────────────────────────────────┐
│                            AWS VPC (10.0.0.0/16)                    │
│  ┌───────────────────────────────────────────────────────────────┐  │
│  │                    Public Subnet (10.0.1.0/24)                │  │
│  │                                                               │  │
│  │   ┌─────────────────┐  ┌──────────────┐  ┌──────────────┐    │  │
│  │   │  MANAGER (EIP)  │  │   WORKER-1   │  │   WORKER-2   │    │  │
│  │   │  t3.medium      │  │  t3.small    │  │  t3.small    │    │  │
│  │   │                 │  │              │  │              │    │  │
│  │   │  • Traefik      │  │  • Pgvector  │  │  • Redis     │    │  │
│  │   │  • Portainer    │  │              │  │              │    │  │
│  │   │  • N8N          │  │              │  │              │    │  │
│  │   │  • Chatwoot     │  │              │  │              │    │  │
│  │   └────────┬────────┘  └──────┬───────┘  └──────┬───────┘    │  │
│  │            └──────────────────┴─────────────────┘            │  │
│  │                    Docker Swarm Overlay Network              │  │
│  └───────────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────────┘
```

## Services

| Service | Location | Purpose |
|---------|----------|---------|
| **Traefik** | Manager | Reverse proxy, SSL termination |
| **Portainer** | Manager | Container management UI |
| **N8N** | Manager | Workflow automation |
| **Chatwoot** | Manager | Customer support platform |
| **Pgvector** | Workers | PostgreSQL with vector extensions |
| **Redis** | Workers | Caching and message queue |

## Quick Start

### 1. Deploy AWS Infrastructure

```bash
cd terraform

# Configure variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

# Deploy
terraform init
terraform plan
terraform apply
```

### 2. Initialize Docker Swarm

SSH into the manager node:

```bash
# Get the SSH command from Terraform output
ssh -i ~/.ssh/your-key.pem ec2-user@<MANAGER_IP>

# Clone this repo or copy the files
git clone <repo> && cd aws-docker-swarm

# Initialize swarm
./scripts/init-swarm.sh
```

### 3. Join Worker Nodes

The init script outputs a join command. Run it on each worker:

```bash
# On each worker node
docker swarm join --token <TOKEN> <MANAGER_IP>:2377
```

### 4. Configure and Deploy Stacks

```bash
# On the manager node
cd scripts

# Configure environment
cp .env.example .env
# Edit .env with your values (domain, passwords, Supabase credentials)

# Deploy all stacks
./deploy.sh
```

## Configuration

### Environment Variables

Copy `scripts/.env.example` to `scripts/.env` and configure:

| Variable | Description |
|----------|-------------|
| `DOMAIN` | Your domain (e.g., `example.com`) |
| `ACME_EMAIL` | Email for Let's Encrypt certificates |
| `SUPABASE_HOST` | External Supabase/PostgreSQL host |
| `SUPABASE_USER` | Database username |
| `SUPABASE_PASSWORD` | Database password |
| `N8N_ENCRYPTION_KEY` | N8N encryption key |
| `CHATWOOT_SECRET_KEY_BASE` | Chatwoot secret key |

### DNS Setup

Create A records pointing to the Manager's Elastic IP:

```
*.example.com -> <MANAGER_EIP>
```

Or individual records:
- `traefik.example.com`
- `portainer.example.com`
- `n8n.example.com`
- `chatwoot.example.com`

## External Database (Supabase)

This setup is designed to work with external databases like Supabase:

1. **N8N** → Uses Supabase PostgreSQL for workflow storage
2. **Chatwoot** → Uses Supabase PostgreSQL for data persistence

Both services connect via the public internet (outbound from VPC).

### Setting up Supabase

1. Create a Supabase project
2. Create databases for each service:
   ```sql
   CREATE DATABASE n8n;
   CREATE DATABASE chatwoot;
   ```
3. Use the connection details in your `.env` file

## Managing the Swarm

### View Services

```bash
docker service ls
```

### View Logs

```bash
docker service logs -f <service-name>
```

### Scale a Service

```bash
docker service scale <service>=3
```

### Update a Stack

```bash
docker stack deploy -c stacks/<stack>.yml <stack-name>
```

### Remove a Stack

```bash
docker stack rm <stack-name>
```

## Estimated Costs

| Resource | Monthly Cost |
|----------|-------------|
| t3.medium (manager) | ~$30 |
| t3.small × 2 (workers) | ~$30 |
| Elastic IP | $0 (attached) |
| Storage (70GB gp3) | ~$6 |
| Data transfer | ~$5 |
| **Total** | **~$71/month** |

## Security Notes

1. **SSH Access**: Restricted to your IP via security groups
2. **Traefik Dashboard**: Protected with basic auth
3. **Internal Services**: Only accessible via overlay network
4. **TLS**: Automatic via Let's Encrypt
5. **Secrets**: Store sensitive data in Docker secrets for production

## Troubleshooting

### Service not starting

```bash
docker service ps <service> --no-trunc
```

### Node not joining swarm

Check security group rules allow ports 2377, 7946, 4789.

### SSL certificate issues

Ensure DNS is properly configured and propagated:
```bash
dig +short traefik.yourdomain.com
```

## License

MIT
