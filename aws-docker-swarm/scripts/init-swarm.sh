#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== Docker Swarm Initialization ===${NC}"

# Check if we're on the manager node
if [ -z "$MANAGER_IP" ]; then
    echo -e "${YELLOW}MANAGER_IP not set. Using private IP...${NC}"
    MANAGER_IP=$(hostname -I | awk '{print $1}')
fi

echo -e "${GREEN}Manager IP: ${MANAGER_IP}${NC}"

# Initialize Swarm if not already initialized
if docker info 2>/dev/null | grep -q "Swarm: active"; then
    echo -e "${YELLOW}Swarm already initialized${NC}"
else
    echo -e "${GREEN}Initializing Docker Swarm...${NC}"
    docker swarm init --advertise-addr "$MANAGER_IP"
fi

# Create overlay networks
echo -e "${GREEN}Creating overlay networks...${NC}"

docker network create --driver overlay --attachable traefik-public 2>/dev/null || \
    echo -e "${YELLOW}Network traefik-public already exists${NC}"

docker network create --driver overlay --attachable internal 2>/dev/null || \
    echo -e "${YELLOW}Network internal already exists${NC}"

# Get and display join token
echo -e "${GREEN}=== Worker Join Token ===${NC}"
echo -e "${YELLOW}Run this command on each worker node:${NC}"
echo ""
docker swarm join-token worker -q | xargs -I {} echo "docker swarm join --token {} ${MANAGER_IP}:2377"
echo ""

# Display node info
echo -e "${GREEN}=== Current Swarm Nodes ===${NC}"
docker node ls

echo -e "${GREEN}=== Swarm initialization complete! ===${NC}"
