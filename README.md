# Oracle AI Database 26ai Free OraDBA Lab Environment

This repository delivers a **container-based lab environment** for *Oracle AI Database Free 26ai*, designed for testing,
training, and engineering use cases within the **OraDBA Lab Environment**.
It comes with preconfigured services, scripts, and supporting files that make it easy to set up and run Oracle AI
Database instances - with or without OraDBA demo labs - using **Docker** or **Podman**. The setup is optimized for
**reproducibility**, allowing labs to be reset or cloned quickly for consistent results.

## Role in the lab architecture

This repository is the **predecessor** of the Free lab setup (decision E3), not the core lab infrastructure.
New labs are built in [oradba-labs](https://github.com/oehrlis/oradba-labs).

- Today: still the working Free lab environment (`labdb` and the other services) and still used until the move
  is done.
- Moving out: the Free image and its config go to `oradba-docker/database/free` (planned); lab profiles and
  common scripts go to oradba-labs. Afterwards this repo is frozen with a README pointer.
- Is not: the place for new labs, new images or host automation. Do not add new features here.
- Neighbours: oradba-labs (successor for labs), oradba-docker (successor for the image), oci-labs (OCI hosts),
  oradba-ansible (VM configuration), odb_autoupgrade (home engine), oradba (runtime).

See the [lab architecture overview](https://github.com/oehrlis/oradba-labs/blob/main/docs/architecture.md).

## Requirements

Before starting, ensure you have the following:

- Docker or Podman installed and configured  
- Oracle AI Database container images (e.g. Oracle AI Database 26ai Free),
  see the [Oracle Free container registry](https://container-registry.oracle.com/ords/ocr/ba/database/free)
- Preconfigured PDBs with OraDBA demo labs require the following PDB archives.
  They must be placed in `config/common/data/pdbarch` on the host, which is mounted into the container at `/opt/oracle/data/pdbarch/`.
  These archives are **mandatory** if the services `odbseed` and `odbrepo` are used:
  - `pdb26ai_odbseed.pdb`
  - `pdb26ai_odbrepo.pdb`
- Optionally: a **basenv** archive if you want to install basenv inside the container  

## Repository Structure

```text
oracle-free-labs/
├── scripts/                          # local helper scripts (PDF generation, container tooling)
├── build/                            # Dockerfile and build context for extended Oracle Free image
├── config/                           # scenario configs
│   ├── common/                       # shared assets (scripts, datapump dir, templates)
│   ├── labdb/                        # empty lab/test DB
│   ├── odbrepo/                      # OraDBA demo via SQL scripts
│   ├── odbseed/                      # OraDBA demo from PDB archive
│   └── odbdemo/                      # complex OraDBA demo from PDB archive
├── data/                             # persisted DB files (gitignored)
├── doc/                              # documentation and notes (detailed use cases to follow)
├── docker-compose.yml                # main compose file (with profiles)
├── docker-compose.override.yml.example  # template for demo/engineering overlays
├── .env.example                      # environment variable defaults
└── README.md                         # this file
```

Shared configuration and scripts are located under `config/common/`.

### Services Overview

This environment includes several containerized database services, each with a dedicated purpose and default PDB:

| Service     | Default PDB | Purpose                                                                                      |
|-------------|-------------|----------------------------------------------------------------------------------------------|
| **cdbfree** | FREEDB1     | Plain Oracle AI Database 26ai Free base instance for general tests.                             |
| **labdb**   | LABPDB1     | Customized Oracle AI Database for miscellaneous experiments.                                    |
| **odbdemo** | ODBDEMO     | OraDBA LAB created using OraDBA scripts e.g. TVD_HR, SCOTT and Audit OraDBA config.          |
| **odbseed** | ODBSEED     | Minimal OraDBA LAB initialized from `pdb26ai_odbseed.pdb`.                                   |
| **odbrepo** | ODBREPO     | Full multitenant OraDBA LAB initialized from `pdb26ai_odbrepo.pdb`.                          |
| **odbenc**  | ODBENC      | OraDBA LAB with TDE created using OraDBA scripts e.g. TVD_HR, SCOTT and Audit OraDBA config. |
| **seclab**  | SECPDB1     | **INTENTIONALLY INSECURE** security baseline (S01-S11) for assessment and remediation testing, ports on 127.0.0.1 only. |

![Architecture Overview](doc/images/oracle-free-labs.png)

## Start Here

| You want | Read |
| --- | --- |
| Prepare the host (Docker Desktop, Colima, Podman), check it, work offline | [doc/container-runtime-runbook.md](doc/container-runtime-runbook.md) |
| A database with known security findings for assessment/remediation tests | [doc/seclab-runbook.md](doc/seclab-runbook.md) |
| Apply a use case to a plain Oracle Free container you already run | `scripts/apply_usecase.sh seclab <container>` - [doc/seclab-runbook.md](doc/seclab-runbook.md#path-b---apply-seclab-to-any-container) |
| Run DBSAT 4.x or 26.x against a container (Java 17+ / 21+, JRE copied in) | [doc/dbsat-runbook.md](doc/dbsat-runbook.md) |
| Run CIS-CAT Lite or Pro against a container | [doc/ciscat-runbook.md](doc/ciscat-runbook.md) |
| One of the classic lab services | the quickstart below |

Before the first start: `make check SERVICE=<service>`.

## Quickstart

1. **Clone the repo**

   ```bash
   git clone https://github.com/oehrlis/oracle-free-labs.git
   cd oracle-free-labs
   ```

2. **Prepare environment**

   ```bash
   cp .env.example .env
   # Edit .env to set ORACLE_PWD, ports, image tag etc.
   ```

3. **Build the extended image (optional)**

   The extended image adds oradba tools, rlwrap, and correct `network/admin`
   symlinks on top of the Oracle Free base. Set `DB_BASE_IMAGE` in `.env` to
   target a specific Oracle version:

   ```bash
   make build                                                    # with .env from .env.example: oracle-free-labs:latest (without .env: :23.9.0.0)
   make build DB_BASE_IMAGE=...free:23.7.0.0                     # oracle-free-labs:23.7.0.0
   ```

   To use a service without building, set `DB_IMAGE` in `.env` to the raw Oracle Free image.

4. **Start a scenario via Makefile (recommended)**

   ```bash
   make up-labdb       # start labdb service
   make logs-labdb     # follow logs
   make sql-labdb      # open sqlplus session
   make bash-labdb     # open bash shell
   make down-labdb     # stop service
   make reset-labdb    # full reset (destructive - prompts for confirmation)
   ```

   Or use the generic form:

   ```bash
   make up SERVICE=labdb
   make down SERVICE=odbrepo
   ```

   Run `make help` for a full list of targets.

5. **Start a scenario directly (Docker or Podman)**

   ```bash
   docker compose --profile cdbfree up -d   # plain Oracle Free
   docker compose --profile labdb up -d     # empty DB for labs
   docker compose --profile odbrepo up -d   # OraDBA demo via SQL scripts
   docker compose --profile odbseed up -d   # OraDBA demo from PDB archive
   docker compose --profile odbdemo up -d   # complex OraDBA demo
   docker compose --profile odbenc up -d    # OraDBA demo with TDE
   docker compose --profile seclab up -d    # INTENTIONALLY INSECURE baseline (make up-seclab adds the pre-flight check)
   ```

   > Podman users can simply alias `docker` to `podman`.

6. **Stop a scenario**

   ```bash
   docker compose --profile odbrepo down -v
   ```

## Data & Persistence

- All database files, configs, and PDB content are stored under `data/`.
- The `data/` folder is **gitignored** by default.
- Each scenario has its own subfolder: `data/labdb`, `data/odbrepo`, `data/odbseed`, `data/odbdemo`.
- PDB archives must be placed in `config/data/pdbarch/` and are mapped into `/opt/oracle/data/pdbarch/` inside the container.
- The Oracle wallet directory is automatically redirected to `data/<service>/dbconfig/FREE/wallet/`
  so it survives container resets (handled by `config/common/scripts/setup_network_wallet.sh`).

## Demo and Engineering Overlays

This repository is the predecessor of the Free lab setup (see "Role in the lab architecture");
new labs are built in oradba-labs. Demo scripts, talks content, and
engineering-specific configuration live in **separate repositories** and are layered on top
via Docker Compose's native override mechanism - without modifying the core files here.

### How it works

Docker Compose automatically merges `docker-compose.override.yml` when present.
The file is gitignored in this repo, so it can be freely provided by an external repo (e.g. a talks repo):

```bash
# Activate a demo overlay from a talks repo (symlink or copy)
ln -sf ../talks/demos/nf26ai-security/docker-compose.override.yml .
make up SERVICE=labdb
```

A documented template with common patterns (extra mounts, custom tnsnames, wallet,
version-specific image) is provided in `docker-compose.override.yml.example`.

### TNS_ADMIN

For all named services (`labdb`, `odbrepo`, `odbseed`, `odbdemo`, `odbenc`),
`TNS_ADMIN` is set to `/opt/oracle/network/admin`, which points to the
bind-mounted `dbconfig/FREE/` directory. This means `tnsnames.ora`, `sqlnet.ora`,
and the wallet are in the persistent `data/<service>/dbconfig/FREE/` area on the host.

## Configuration

Configuration is managed through a combination of environment variables and mounted configuration folders:

- **Environment Variables**: Defined in `.env` or directly in the Docker/Podman Compose setup. Common variables include:

  - `DB_ORACLE_SID` - Container database SID (use `DB_ORACLE_SID` not `ORACLE_SID` to avoid conflict with oraenv)
  - `ORACLE_PDB` - Default pluggable database
  - `ORACLE_PWD` - Password for `SYS`, `SYSTEM`, and `PDBADMIN`
  - `ENABLE_ARCHIVELOG` - Enable or disable ARCHIVELOG mode
  - `DB_BASE_IMAGE` - Oracle Free source image for `make build`
    (`.env.example`: `container-registry.oracle.com/database/free:latest`);
    `BUILD_IMAGE` and `DB_IMAGE` are automatically derived from this value

- **Configuration Folders**:

  - Each service mounts its own `config/<name>` folder into `/opt/oracle/scripts/...` inside the container.
  - Shared scripts (e.g. `remove_users.sql`, `lock_all_users.sql`, `create_pdb_from_archive.sql`) are located under [`config/common/scripts`](config/common/scripts).

- **Database Passwords**:

  - Core accounts (`SYS`, `SYSTEM`, `PDBADMIN`) can be reset manually via `docker exec`.
  - Application schemas (e.g. `EAUSER`) may default to *no authentication* and should be reset manually if required.

These configuration mechanisms make it easy to customize and extend the lab environment for different use cases.

## Documentation

Comprehensive documentation for installation, configuration, and use cases is provided in the [`doc/`](doc/) folder.  
It includes step by step guides and practical examples to help you get the most out of the lab setup.

- [Container Runtime Runbook](doc/container-runtime-runbook.md)  
  Docker Desktop, Colima, Podman; pre-flight check; preparing images for offline use

- [seclab Runbook](doc/seclab-runbook.md) and [Scenario Catalog](doc/seclab.md)  
  INTENTIONALLY INSECURE security baseline for assessment and remediation testing

- [DBSAT Runbook](doc/dbsat-runbook.md)  
  Run the Database Security Assessment Tool against any lab container -
  DBSAT 4.x (Java 17+) and 26.x (Java 21+), release read from the zip,
  `DBSAT_ZIP` picks one

- [CIS-CAT Runbook](doc/ciscat-runbook.md)  
  CIS-CAT Lite (verified) and Pro (assumptions, not verified) in any lab container

- [Setup Lab Environment](doc/setup_lab_environment.md)  
  Prepare host, install prerequisites, configure `.env`, and start services with Docker or Podman

- [Service Setup](doc/service_setup.md)  
  Walkthrough for configuring and starting each service, including database containers and scripts

- [Demo and Engineering Overlays](doc/demo_overlay.md)  
  Extend the lab with demo scripts and config from an external repo using `docker-compose.override.yml`

- [Install BasEnv](doc/install_basenv.md)  
  Install BasEnv inside the container to enable advanced tooling and scripting

- [Interactive Shell Access](doc/interactive_shell.md)  
  Access a shell inside the container for interactive work and troubleshooting

- [SQL Access](doc/sql_developer.md)  
  Connect with SQL Developer or SQL*Plus and run SQL scripts

- [Reset Passwords](doc/reset_passwords.md)  
  Reset SYS, SYSTEM, PDBADMIN, and application user passwords

- [Clone a PDB](doc/clone_pdb.md)  
  Manual and scripted methods to clone a PDB

- [Create a PDB Archive](doc/create_pdb_archive.md)  
  Package a PDB into a portable archive

- [Create a PDB from Archive](doc/create_pdb_from_archive.md)  
  Create a new PDB from an existing archive

- [Miscellaneous DBA Tasks](doc/misc_dba_tasks.md)  
  Handy DBA tasks such as checking status, restarting, or creating users

- [Troubleshooting](doc/troubleshooting.md)  
  Common issues and solutions

- [Decommission a Container](doc/decommission_service.md)  
  Stop and remove a container service and clean up persistent data

## Issues and Support

If you encounter problems, have feature requests, or simply want to ask a
question, please use the [GitHub Issues](https://github.com/oehrlis/oracle-free-labs/issues) page of this repository.  
This is the central place to:

- Report bugs or unexpected behavior
- Ask questions about setup or usage
- Suggest new features or improvements
- Track ongoing discussions

We encourage you to check existing issues first before creating a new one.

## License

This project is licensed under the **Apache License 2.0** - see the [LICENSE](LICENSE) file for details.
