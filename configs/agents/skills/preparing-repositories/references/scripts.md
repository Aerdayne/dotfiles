# Skeletons for setup and start

Adapt these to the project's package manager and services; drop what doesn't apply. Both run from any
directory, stop at the first error and are safe to run again.

## scripts/setup

```sh
#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

mise install
pnpm install --frozen-lockfile
docker compose pull --quiet
docker compose build
```

Swap the dependency line for the project's own (`uv sync --frozen`, `bundle install`, `go mod download`). No
secrets, no network calls beyond downloads, nothing that differs per session.

## scripts/start

```sh
#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

docker compose up -d --wait
db_port=$(docker compose port db 5432 | sed 's/.*://')

cat > .env.local <<EOF
DATABASE_URL=postgres://app:app@localhost:$db_port/app
EOF

pnpm db:migrate
```

`.env.local` is git-ignored and rewritten on every start, so a second worktree gets its own ports. When the
team has a secret manager, fetch development values here and append them to `.env.local`; leave them out when
it isn't reachable, so everything that doesn't need them still runs.

## compose.yaml for parallel copies

```yaml
services:
  db:
    image: postgres:17
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: app
      POSTGRES_DB: app
    ports: ["5432"]
    healthcheck:
      test: ["CMD", "pg_isready", "-U", "app"]
      interval: 2s
      retries: 30
    volumes: [db:/var/lib/postgresql/data]

volumes:
  db:
```

`ports: ["5432"]` publishes the container port on a host port Docker chooses, so two worktrees never clash.
The health check is what `docker compose up --wait` waits for. Without a `name:` at the top, the project name
comes from the folder, so each worktree has its own containers and volumes.
