# cloud-portfolio-project

A small FastAPI service used as a hands-on project for CI/CD, containers and
(next) infrastructure as code on AWS.

The CI/CD pipeline runs on a **self-hosted GitLab CE** instance with its own
**GitLab Runner**, both on local arm64 Linux VMs. This GitHub repository is a
push mirror of that GitLab project.

## Architecture

```mermaid
flowchart LR
    dev[Developer<br/>VS Code] -->|git push| gl[GitLab CE<br/>self-hosted]
    gl -->|jobs| runner[GitLab Runner<br/>Docker executor]
    runner -->|lint + test| checks{Checks pass?}
    checks -->|yes| build[Build image<br/>Docker-in-Docker]
    build -->|push| reg[GitLab Container<br/>Registry]
    gl -->|push mirror| gh[GitHub<br/>this repo]
```

## Pipeline

Defined in [`.gitlab-ci.yml`](.gitlab-ci.yml):

| Stage | Job | What it does |
|---|---|---|
| `check` | `lint` | Static analysis with [Ruff](https://docs.astral.sh/ruff/) |
| `check` | `test` | Unit tests with pytest |
| `build` | `build-image` | Builds the Docker image with Docker-in-Docker and pushes it to the GitLab Container Registry, tagged with the commit SHA |

The `build` stage only runs if every `check` job passes, so a broken commit
never produces an image.

## Design decisions

- **Docker-in-Docker over socket mounting:** jobs get their own isolated Docker
  engine instead of sharing the runner host's engine.
- **Images tagged by commit SHA:** every image is traceable to the exact code
  it was built from. A `latest` tag exists only as a build cache source.
- **Registry-based layer caching:** each build pulls the previous image and
  reuses unchanged layers (`--cache-from` with BuildKit inline cache), so a
  fresh CI engine does not start from zero.
- **Cache-friendly Dockerfile:** `requirements.txt` is copied and installed
  before the application code, so code-only changes skip the dependency install.
- **Non-root container:** the app runs as an unprivileged `appuser`.

## Measured results

Optimising the build, measured on the `build-image` CI job:

| Change | Build job duration |
|---|---|
| Original multi-stage Dockerfile with C compiler (first run) | 1 min 34 s |
| Removed unneeded compiler (`psycopg2-binary` is pre-built) | 53 s |
| Code-only change with registry layer cache | **15 s** |

The first figure includes a one-time download of the Docker-in-Docker images.

## Repository layout

```
.
├── .gitlab-ci.yml          # CI/CD pipeline
└── src/app/
    ├── main.py             # FastAPI app: /health and /db-check endpoints
    ├── test_main.py        # pytest tests
    ├── requirements.txt    # runtime dependencies
    ├── requirements-dev.txt# test dependencies
    ├── Dockerfile
    └── .dockerignore
```

## Run locally

```bash
docker build -t cloud-portfolio-app src/app
docker run --rm -p 8000:8000 cloud-portfolio-app
curl localhost:8000/health
```

Tests and lint:

```bash
pip install -r src/app/requirements.txt -r src/app/requirements-dev.txt ruff
ruff check src/
cd src/app && pytest -v
```

## Roadmap

- [x] Lint and test pipeline on self-hosted GitLab
- [x] Docker image build and push to a container registry
- [x] Build speed optimisation with layer caching
- [x] Push mirror to GitHub
- [ ] Terraform: VPC, ECS Fargate, Application Load Balancer, RDS PostgreSQL
- [ ] Deploy stage: push to Amazon ECR and roll out to ECS
- [ ] Cost guard script to tear down idle resources
- [ ] Pin all dependency versions and add a lock file
