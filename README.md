# pgrust Operator

A Kubernetes operator that runs [pgrust](https://github.com/malisper/pgrust) —
a PostgreSQL 18 compatible database written in Rust — as a managed,
highly available cluster. It manages the full lifecycle: bootstrap, streaming
replicas, failover and switchover, rolling updates, configuration changes,
cloning, and monitoring, all driven by a `Cluster` custom resource.

> **Status: beta.** pgrust itself is beta software. See
> [Support status](#support-status) for what has and has not been verified.

This project is forked from [CloudNativePG](https://github.com/cloudnative-pg/cloudnative-pg)
and keeps its licence (see [LICENSE](LICENSE)).

## Quick start

1. Build the pgrust image (stock pgrust plus the PostgreSQL 18 tools the
   operator expects) — see [contribute/pgrust](contribute/pgrust/README.md):

   ```bash
   docker build -t pgrust-cnpg:18.6 contribute/pgrust
   ```

2. Install the operator, setting `POSTGRES_IMAGE_NAME` to that image so every
   `Cluster` uses it by default:

   ```bash
   make generate-manifest CONTROLLER_IMG_WITH_DIGEST=<operator-image> \
     POSTGRES_IMAGE_NAME=pgrust-cnpg:18.6
   kubectl apply --server-side -f dist/operator-manifest.yaml
   ```

3. Create a cluster:

   ```yaml
   apiVersion: postgresql.cnpg.io/v1
   kind: Cluster
   metadata:
     name: pgrust-example
   spec:
     instances: 3
     imageName: pgrust-cnpg:18.6
     storage:
       size: 1Gi
   ```

The API group and resource kinds (`postgresql.cnpg.io`, `Cluster`, `Backup`,
`ImageCatalog`, `Pooler`, ...) are unchanged from the upstream project, so
existing manifests keep working.

## Support status

Verified on a local Kubernetes cluster with pgrust v0.4-beta:

| Feature | Status |
| --- | --- |
| Bootstrap with pgrust's `initdb`, readiness, client connections | Works |
| Streaming replicas (`pg_basebackup` join, replication slots) | Works |
| Switchover and failover | Works |
| Rolling restart on parameter changes | Works (needs the probe query fix in this repo) |
| Cloning with `bootstrap.pg_basebackup` | Works |
| Metrics exporter | Works |
| WAL archiving and point-in-time recovery | Works at engine level; the object-store plugin path is not tested |
| Backups via the object-store plugin / volume snapshots | Not tested |
| Major version upgrades (`pg_upgrade`), `pg_rewind` after real divergence | Not tested / not available |

Details, caveats and the exact test log are in
[contribute/pgrust/README.md](contribute/pgrust/README.md).

## Documentation

- [pgrust support notes](contribute/pgrust/README.md)
- [Contributing](CONTRIBUTING.md)
- [Security](SECURITY.md)
- [Code of Conduct](CODE_OF_CONDUCT.md)
- [License](LICENSE)
