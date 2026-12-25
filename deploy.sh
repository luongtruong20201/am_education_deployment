#!/bin/bash
set -euo pipefail
IFS=$'\n\t'

echo "===> [1/5] Pulling latest code from GitHub..."
git pull

echo "===> [2/5] Starting database, cache and storage (MySQL, Redis & MinIO)..."
docker compose up -d mysql redis minio

echo "===> [3/5] Checking RSA security keys..."
if [ ! -f "private.pem" ] || [ ! -f "public.pem" ]; then
    echo "Generating new RSA keys..."
    openssl genpkey -algorithm RSA -out private.pem -pkeyopt rsa_keygen_bits:2048
    openssl rsa -pubout -in private.pem -out public.pem
else
    echo "RSA keys already exist, skipping generation."
fi

echo "===> [4/5] Pulling latest application images and recreating containers..."
docker compose pull am_education_be am_education_fe nginx
docker compose up -d --force-recreate am_education_be am_education_fe nginx

echo "===> [5/6] Ensuring MinIO media bucket exists and has public download policy..."
for i in $(seq 1 15); do
    if docker exec am_education_minio mc alias set myminio http://localhost:9000 minioadmin minioadminpassword >/dev/null 2>&1; then
        break
    fi
    if [ "$i" -eq 15 ]; then
        echo "ERROR: Failed to configure MinIO mc alias after 15 attempts." >&2
        exit 1
    fi
    sleep 2
done
docker exec am_education_minio mc mb --ignore-existing myminio/ielts-audio
docker exec am_education_minio mc anonymous set download myminio/ielts-audio

echo "===> [6/6] Cleaning up unused Docker images..."
docker image prune -f

echo "=========================================="
echo "🎉 Deployment completed successfully!"
echo "=========================================="
