# Домашнее задание к занятию «Установка Kubernetes»

## Задание 1. Установка кластера Kubernetes (1 master + 4 worker)

### 1. Описание стенда и архитектуры
Кластер развёрнут локально на Apple Silicon (ARM64) с использованием гипервизора **Multipass** (ОС **Ubuntu 20.04.6 LTS**). Установка выполнена с помощью утилиты **kubeadm** (`v1.31.14`).

* **Container Runtime (CRI):** `containerd://1.7.24` (с активированным `SystemdCgroup = true`)
* **Хранилище состояния (`etcd`):** развёрнуто как static pod на `master`-ноде
* **Сетевой плагин (CNI):** `Flannel` (`pod-network-cidr=10.244.0.0/16`)

| Роль | Имя хоста | IP-адрес | Ресурсы (CPU / RAM / Disk) |
| :--- | :--- | :--- | :--- |
| Master (Control Plane + etcd) | `master` | `192.168.252.2` | 2 vCPU / 2 GB / 10 GB |
| Worker 1 | `worker-1` | `192.168.252.3` | 1 vCPU / 1 GB / 8 GB |
| Worker 2 | `worker-2` | `192.168.252.4` | 1 vCPU / 1 GB / 8 GB |
| Worker 3 | `worker-3` | `192.168.252.5` | 1 vCPU / 1 GB / 8 GB |
| Worker 4 | `worker-4` | `192.168.252.6` | 1 vCPU / 1 GB / 8 GB |

---

### 2. Ход выполнения работы

1. **Подготовка ВМ и установка компонентов:**
   * Отключён `swap`, загружены модули ядра `overlay` и `br_netfilter`, включён `net.ipv4.ip_forward = 1`.
   * Установлен и настроен `containerd`.
   * Установлены пакеты `kubelet`, `kubeadm`, `kubectl`, `conntrack` и `socat`.
   * Скрипты подготовки: [`scripts/prepare_node.sh`](scripts/prepare_node.sh), [`scripts/install_k8s.sh`](scripts/install_k8s.sh).

2. **Инициализация Master-ноды и установка сети:**
   ```bash
   sudo kubeadm init --apiserver-advertise-address=192.168.252.2 --pod-network-cidr=10.244.0.0/16

   mkdir -p \$HOME/.kube
   sudo cp -i /etc/kubernetes/admin.conf \$HOME/.kube/config
   sudo chown \$(id -u):(id -g) HOME/.kube/config

   kubectl apply -f https://github.com
   ```

3. **Подключение Worker-нод:**
   Все 4 рабочие ноды присоединены к кластеру командой `kubeadm join`.

---

### 3. Проверка работоспособности кластера

#### Состояние нод (`kubectl get nodes -o wide`)
Все 5 нод (`master`, `worker-1`..`worker-4`) перешли в статус `Ready`, используется CRI `containerd`:

![Состояние нод кластера](img/nodes.png)

#### Системные поды и `etcd` на мастере (`kubectl get pods -A -o wide`)
Компонент `etcd-master` запущен на ноде `master`, сетевой плагин Flannel и системные сервисы работают штатно:

![Системные поды кластера](img/system-pods.png)

#### Проверка деплоя приложения и сетевой доступности
Для проверки работы планировщика и сети развёрнут тестовый манифест [`manifests/nginx-app.yaml`](manifests/nginx-app.yaml) (Deployment из 4 реплик Nginx + Service `NodePort` на порту `30080`):

![Проверка тестового приложения](img/test-app.png)

---

## Задание 2*. Установка HA-кластера Kubernetes (3 master + 1 worker + Keepalived)

### 1. Архитектура отказоустойчивого кластера
Для обеспечения отказоустойчивости Control Plane и кворума `etcd` развёрнуто нечётное количество мастер-нод (**3 master-ноды**) и **1 worker-нода**:

* **Виртуальный IP (VIP):** `192.168.252.100` (управляется службой **Keepalived** по протоколу VRRP)
* **Балансировка API-серверов:** **HAProxy** (принимает запросы на `192.168.252.100:8443` и распределяет между `192.168.252.7:6443`, `192.168.252.8:6443`, `192.168.252.9:6443`)
* **Скрипт настройки Keepalived и HAProxy:** [`scripts/setup_ha_lb.sh`](scripts/setup_ha_lb.sh)

| Роль | Имя хоста | IP-адрес | Приоритет Keepalived |
| :--- | :--- | :--- | :--- |
| Master 1 (Control Plane + etcd) | `ha-master-1` | `192.168.252.7` | `MASTER` (101) |
| Master 2 (Control Plane + etcd) | `ha-master-2` | `192.168.252.8` | `BACKUP` (100) |
| Master 3 (Control Plane + etcd) | `ha-master-3` | `192.168.252.9` | `BACKUP` (99) |
| Worker 1 | `ha-worker-1` | `192.168.252.10` | — |

### 2. Проверка работы HA-кластера и переключения VIP

#### Состав HA-кластера и активный VIP на `ha-master-1`
Все 3 мастер-ноды и рабочая нода в статусе `Ready`, виртуальный адрес `192.168.252.100` назначен на `ha-master-1`:

![HA-кластер и VIP](img/ha-nodes.png)

#### Проверка отказоустойчивости (Failover)
При остановке `ha-master-1` виртуальный IP `192.168.252.100` автоматически переходит на `ha-master-2`, а кластер продолжает работу без потери управления:

![Переключение VIP на ha-master-2](img/ha-failover.png)

---

## Задание 2*. Установка HA-кластера Kubernetes (3 master + 1 worker + Keepalived)

### 1. Архитектура отказоустойчивого кластера
Для обеспечения отказоустойчивости Control Plane и кворума `etcd` развёрнуто нечётное количество мастер-нод (**3 master-ноды**) и **1 worker-нода**:

* **Виртуальный IP (VIP):** `192.168.252.100` (управляется службой **Keepalived** по протоколу VRRP)
* **Балансировка API-серверов:** **HAProxy** (принимает запросы на `192.168.252.100:8443` и распределяет между `192.168.252.7:6443`, `192.168.252.8:6443`, `192.168.252.9:6443`)
* **Скрипт настройки Keepalived и HAProxy:** [`scripts/setup_ha_lb.sh`](scripts/setup_ha_lb.sh)

| Роль | Имя хоста | IP-адрес | Приоритет Keepalived |
| :--- | :--- | :--- | :--- |
| Master 1 (Control Plane + etcd) | `ha-master-1` | `192.168.252.7` | `MASTER` (101) |
| Master 2 (Control Plane + etcd) | `ha-master-2` | `192.168.252.8` | `BACKUP` (100) |
| Master 3 (Control Plane + etcd) | `ha-master-3` | `192.168.252.9` | `BACKUP` (99) |
| Worker 1 | `ha-worker-1` | `192.168.252.10` | — |

### 2. Проверка работы HA-кластера и переключения VIP

#### Состав HA-кластера и активный VIP на `ha-master-1`
Все 3 мастер-ноды и рабочая нода в статусе `Ready`, виртуальный адрес `192.168.252.100` назначен на `ha-master-1`:

![HA-кластер и VIP](img/ha-nodes.png)

#### Проверка отказоустойчивости (Failover)
При остановке `ha-master-1` виртуальный IP `192.168.252.100` автоматически переходит на `ha-master-2`, а кластер продолжает работу без потери управления:

![Переключение VIP на ha-master-2](img/ha-failover.png)
