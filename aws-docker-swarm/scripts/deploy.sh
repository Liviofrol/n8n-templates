#!/bin/bash
set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STACKS_DIR="$SCRIPT_DIR/../stacks"

# Check for .env file
if [ ! -f "$SCRIPT_DIR/.env" ]; then
    echo -e "${RED}Error: .env file not found!${NC}"
    echo -e "${YELLOW}Copy .env.example to .env and configure it:${NC}"
    echo "  cp $SCRIPT_DIR/.env.example $SCRIPT_DIR/.env"
    exit 1
fi

# Load environment variables
set -a
source "$SCRIPT_DIR/.env"
set +a

echo -e "${GREEN}=== Deploying Docker Swarm Stacks ===${NC}"

# Check swarm status
if ! docker info 2>/dev/null | grep -q "Swarm: active"; then
    echo -e "${RED}Error: Docker Swarm is not active!${NC}"
    echo -e "${YELLOW}Run init-swarm.sh first${NC}"
    exit 1
fi

# Function to deploy a stack
deploy_stack() {
    local name=$1
    local file=$2

    echo -e "${GREEN}Deploying ${name}...${NC}"

    # Export all env vars and deploy
    docker stack deploy -c "$file" "$name" --with-registry-auth

    echo -e "${GREEN}${name} deployed!${NC}"
}

# Deploy in order (dependencies first)
echo -e "${YELLOW}Step 1/6: Deploying Traefik (reverse proxy)...${NC}"
deploy_stack "traefik" "$STACKS_DIR/traefik.yml"
sleep 5

echo -e "${YELLOW}Step 2/6: Deploying Redis (cache/queue)...${NC}"
deploy_stack "redis" "$STACKS_DIR/redis.yml"
sleep 3

echo -e "${YELLOW}Step 3/6: Deploying Pgvector (vector database)...${NC}"
deploy_stack "pgvector" "$STACKS_DIR/pgvector.yml"
sleep 3

echo -e "${YELLOW}Step 4/6: Deploying Portainer (container management)...${NC}"
deploy_stack "portainer" "$STACKS_DIR/portainer.yml"
sleep 3

echo -e "${YELLOW}Step 5/6: Deploying N8N (workflow automation)...${NC}"
deploy_stack "n8n" "$STACKS_DIR/n8n.yml"
sleep 3

echo -e "${YELLOW}Step 6/6: Deploying Chatwoot (customer support)...${NC}"
deploy_stack "chatwoot" "$STACKS_DIR/chatwoot.yml"

echo ""
echo -e "${GREEN}=== All stacks deployed! ===${NC}"
echo ""
echo -e "${GREEN}Services will be available at:${NC}"
echo -e "  - Traefik:   https://traefik.${DOMAIN}"
echo -e "  - Portainer: https://portainer.${DOMAIN}"
echo -e "  - N8N:       https://n8n.${DOMAIN}"
echo -e "  - Chatwoot:  https://chatwoot.${DOMAIN}"
echo ""
echo -e "${YELLOW}Check service status with:${NC}"
echo "  docker service ls"
echo ""
echo -e "${YELLOW}View logs with:${NC}"
echo "  docker service logs <service-name>"
