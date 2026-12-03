# cloud-portfolio-project

A small FastAPI service delivered through a complete CI/CD pipeline and
deployed on AWS, with all infrastructure defined in Terraform.

The pipeline runs on a **self-hosted GitLab CE** instance with its own
**GitLab Runner** on local arm64 Linux VMs. This GitHub repository is a push
mirror of that GitLab project.

## Architecture

```mermaid
flowchart LR
    subgraph local["Self-hosted CI/CD"]
        dev[Developer] -->|git push| gl[GitLab CE]
        gl --> runner[GitLab Runner<br/>Docker-in-Docker]
        gl -->|push mirror| gh[GitHub]
    end

    subgraph aws["AWS (Terraform)"]
        ecr[Amazon ECR]
        alb[Application<br/>Load Balancer]
        ecs[ECS Fargate<br/>ARM64]
        rds[(RDS<br/>PostgreSQL)]
        sm[Secrets Manager]
    end

    runner -->|push image| ecr
    runner -->|deploy new revision| ecs
    users[Users] -->|HTTP| alb --> ecs
    ecs -->|pull image| ecr
    ecs --> rds
    sm -.->|DB password| ecs
```

**Network:** a VPC across two Availability Zones. The load balancer sits in
public subnets; the ECS tasks and the database sit in private subnets with no
inbound access from the internet. Tasks reach ECR through a NAT gateway.
Security groups only allow internet → load balancer → app → database.

## Pipeline

Defined in [`.gitlab-ci.yml`](.gitlab-ci.yml). Every push to `main`:

| Stage | Job | What it does |
|---|---|---|
| `check` | `lint` | Static analysis with Ruff |
| `check` | `test` | Unit tests with pytest |
| `build` | `build-image` | Builds the image with Docker-in-Docker, pushes it to the GitLab registry and to Amazon ECR, tagged with the commit SHA |
| `deploy` | `deploy-ecs` | Registers a new ECS task definition revision with that image, updates the service and waits until it is healthy |

A failed check stops the pipeline before anything is built or deployed. A
deployment that never becomes healthy fails the pipeline.

## Design decisions

- **Terraform owns the infrastructure, the pipeline owns releases.** The ECS
  service ignores task definition changes in Terraform
  (`ignore_changes = [task_definition]`), so deployments from CI are never
  rolled back by a later `terraform apply`.
- **No secrets in code or task definitions.** RDS generates the database
  password and stores it in Secrets Manager; ECS injects it at startup. The
  task execution role may read that one secret only.
- **Images tagged by commit SHA** for traceability. A `latest` tag exists only
  as a build cache source.
- **Registry-based layer caching** and a cache-friendly Dockerfile: code-only
  changes skip the dependency install.
- **ARM64 end to end:** images are built on arm64 runners and run on
  Graviton-based Fargate tasks and RDS instances.
- **Non-root container**, private subnets for app and database, and AWS
  credentials in CI limited to protected branches.

## Measured results

Build job duration while optimising the Docker build:

| Change | `build-image` duration |
|---|---|
| Original multi-stage Dockerfile with C compiler (first run) | 1 min 34 s |
| Removed unneeded compiler (`psycopg2-binary` is pre-built) | 53 s |
| Code-only change with registry layer cache | **15 s** |

The first figure includes a one-time download of the Docker-in-Docker images.
A full pipeline from push to a healthy deployment on ECS takes about 4 minutes.

## Repository layout

```
.
├── .gitlab-ci.yml          # CI/CD pipeline
├── src/app/                # FastAPI app, tests, Dockerfile
└── terraform/
    ├── versions.tf         # Terraform and provider versions
    ├── providers.tf        # AWS provider and default tags
    ├── variables.tf
    ├── vpc.tf              # VPC, subnets, internet and NAT gateways, routing
    ├── security.tf         # Security groups for load balancer and app
    ├── alb.tf              # Load balancer, target group, listener
    ├── ecr.tf              # Container registry
    ├── ecs.tf              # Cluster, IAM, task definition, service
    └── database.tf         # RDS PostgreSQL
```

## Deploying

1. Configure AWS credentials locally, then create the infrastructure:
   ```bash
   cd terraform
   terraform init
   terraform apply
   ```
2. Push an initial image to the ECR repository (`terraform output ecr_repository_url`)
   with the tag `manual-test`, or set `image_tag` to an existing tag.
3. In GitLab, add the protected CI/CD variables `AWS_ACCESS_KEY_ID`,
   `AWS_SECRET_ACCESS_KEY` (masked) and `AWS_DEFAULT_REGION`.
4. Push to `main`. The pipeline builds and deploys every commit.
5. Tear everything down with `terraform destroy`.

## Run locally

```bash
docker build -t cloud-portfolio-app src/app
docker run --rm -p 8000:8000 cloud-portfolio-app
curl localhost:8000/health
```

## Roadmap

- [x] Lint and test pipeline on self-hosted GitLab
- [x] Docker image build with registry layer caching
- [x] Push mirror to GitHub
- [x] Terraform: VPC, NAT gateway, ALB, ECS Fargate, RDS PostgreSQL, ECR
- [x] Automatic deployment to ECS from the pipeline
- [ ] Remote Terraform state (S3) and Terraform in the pipeline
- [ ] HTTPS with a domain name and certificate
- [ ] Separate staging and production environments
- [ ] Monitoring, alerting and autoscaling
- [ ] Pin all dependencies with a lock file; image scanning in the pipeline
- [ ] Cost guard script to tear down idle resources
