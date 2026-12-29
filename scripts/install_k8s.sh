#!/bin/bash
set -e

HOST="pkgs.k8s.io"
REPO_PATH="core:/stable:/v1.31/deb"
FULL_URL="https://${HOST}/${REPO_PATH}"

# На всякий случай убираем старые файлы ключа/репозитория
sudo rm -f /etc/apt/keyrings/kubernetes-apt-keyring.gpg /etc/apt/sources.list.d/kubernetes.list

# Добавляем репозиторий с trusted=yes (из-за истечения ключа 0x234654DA9A296436 29.12.2026)
echo "deb [trusted=yes] ${FULL_URL}/ /" | sudo tee /etc/apt/sources.list.d/kubernetes.list

sudo apt-get update
sudo apt-get install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl
