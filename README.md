# Fedal Kubernetes Infrastructure

This repository contains the Kubernetes infrastructure and application manifests for the fedal.xyz platform. It uses **Kustomize** for environment overlays and organizes workloads into dedicated namespaces.

## Applications

- **AI Central Hub** (`aicentralhub`) — Django/Gunicorn backend with Celery workers and scheduled tasks, backed by PostgreSQL and Redis.
- **R2D2** (`r2d2`) — FastAPI service exposed through a Kubernetes `ClusterIP` service.
- **Monitoring** (`monitoring`) — Prometheus and Grafana stack with Prometheus ServiceMonitors and Grafana dashboards.

## Architecture

```mermaid
flowchart LR
    Clients([External clients])

    subgraph Cluster["Kubernetes cluster"]
        subgraph R2D2["r2d2 namespace"]
            R2SVC["r2d2-api Service\nClusterIP"]
            R2API["R2D2 API\n3 replicas in production"]
            R2SM["ServiceMonitor"]
            R2SVC --> R2API
        end

        subgraph AI["aicentralhub namespace"]
            AISVC["Backend Service\nClusterIP"]
            Backend["Django/Gunicorn\n3 workers x 2 threads"]
            Worker["Celery worker"]
            Beat["Celery beat\ndisabled by default"]
            Redis[("Redis\nBroker and result backend")]
            Postgres[("CloudNativePG PostgreSQL\n10 Gi local storage")]
            Uploads[("Uploads PVC\n2 Gi")]
            Backup[("Cloudflare R2\nDaily backup")]
            AISvc["Backend ServiceMonitor"]

            AISVC --> Backend
            Backend --> Redis
            Backend --> Postgres
            Backend --> Uploads
            Worker --> Redis
            Worker --> Postgres
            Worker --> Uploads
            Beat -.-> Redis
            Beat -.-> Postgres
            Postgres --> Backup
        end

        subgraph Monitoring["monitoring namespace"]
            Prometheus[("Prometheus\n7-day retention")]
            Grafana["Grafana"]
            Dashboards["Platform dashboards"]
            R2SM --> Prometheus
            AISvc --> Prometheus
            Prometheus --> Grafana
            Dashboards --> Grafana
        end

        Policies["Namespaces, ResourceQuotas\nand LimitRanges"]
    end

    Clients --> R2SVC
    Clients --> AISVC
    Clients --> Grafana

    Policy["Kustomize base and production overlays"] --> Cluster
```

## Components

### AI Central Hub

The `aicentralhub` workload provides the platform's Django application and asynchronous task processing:

- One Gunicorn deployment serves the WSGI application on port `8000`.
- Celery uses Redis for task brokering and result storage.
- PostgreSQL is managed by the **CloudNativePG** operator with one instance and `local-path` storage.
- Uploads are shared by the backend and Celery worker through a `ReadWriteOnce` PVC.
- PostgreSQL is backed up daily to Cloudflare R2; backup retention is seven days.
- A PodMonitor and backend ServiceMonitor expose application and database metrics.

### R2D2

The `r2d2` workload is a FastAPI application deployed as a Kubernetes Deployment and internal ClusterIP Service. The production overlay runs three replicas, performs rolling updates, and fixes the service cluster IP.

### Monitoring

Prometheus monitors workloads through discovered PodMonitors and ServiceMonitors. Grafana is configured with persistent local storage and custom dashboard ConfigMaps for R2D2, AI Central Hub, and CloudNativePG.

### Resource governance

The infrastructure base creates the `r2d2` and `aicentralhub` namespaces and applies namespace-level CPU, memory, and pod quotas and default container limits.

## Repository layout

```text
.
├── Makefile
├── infrastructure/
│   ├── base/
│   ├── overlays/production/
│   ├── monitoring/
│   └── operators/cloudnativepg/
└── apps/
    ├── r2d2/
    │   ├── base/
    │   └── overlays/production/
    └── aicentralhub/
        ├── base/
        └── overlays/production/
```

## Prerequisites

- `kubectl` with Kustomize support
- Access to the target Kubernetes cluster
- CloudNativePG operator installed for PostgreSQL workloads
- Prometheus Operator CRDs and Helm repositories for monitoring deployment
- Kubernetes secrets referenced by the manifests:
  - `aicentralhub-backend-env`
  - `aicentralhub-postgres-app`
  - `cloudflare-r2-credentials`
  - `r2d2-env`

## Common commands

Run `make` or `make help` to display the command summary.

```sh
# Infrastructure
make validate-infra
make diff-infra
make deploy-infra

# R2D2
make validate-r2d2
make diff-r2d2
make deploy-r2d2
make status-r2d2

# Cluster
make status
make top

# Monitoring
make deploy-monitoring
```

## Deployment model

The repository follows a **base plus production overlay** pattern:

1. Base manifests define the reusable Kubernetes resources.
2. Production overlays select the base and apply namespace, image, replica, service, or scheduling overrides.
3. `kubectl kustomize` renders manifests without an external templating system.
4. `kubectl apply -k` deploys the rendered resources to the cluster.
