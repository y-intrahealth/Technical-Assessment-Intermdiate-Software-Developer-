# Dev Containers

SynthCohort ships two per-service dev containers so you don't have to install Lazarus or Node on
your machine. Open a service folder in VS Code (or Cursor / any [Dev Containers spec]–compatible
editor) and you get a fully provisioned environment in one click.

[Dev Containers spec]: https://containers.dev/

## Prerequisites

| | What |
|---|---|
| Docker | [Docker Desktop](https://www.docker.com/products/docker-desktop/) (macOS / Windows) or `docker` + `docker buildx` (Linux) |
| Editor | [VS Code](https://code.visualstudio.com/) **+** the [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) — or any editor that implements the spec ([Cursor](https://cursor.sh/), [JetBrains Gateway](https://www.jetbrains.com/remote-development/gateway/), etc.) |
| Disk | ~3 GB for the backend image (Lazarus + GTK deps), ~500 MB for the frontend image |

## What's in each container

### Backend — [`backend/.devcontainer/`](../backend/.devcontainer/)

Built from a local [`Dockerfile`](../backend/.devcontainer/Dockerfile) on top of `debian:bookworm-slim`.

| Layer | Includes |
|---|---|
| Toolchain | `lazarus` (2.2.6), `fp-compiler` (3.2.2), `fp-units-db`, `fp-units-net`, `fp-units-misc`, `libsqlite3-dev` |
| Dev tools | `git`, `curl`, `wget`, `vim`, `less`, `jq`, `sqlite3` (CLI), `procps`, `sudo`, `bash-completion` |
| User | Non-root `vscode` (UID 1000) with passwordless `sudo` |
| Editor extensions | `alefragnani.pascal` (syntax + format), Docker, GitLens, GitHub PR |
| Settings | Pascal file associations (`.lpr`, `.pas`, `.pp`, `.inc`, `.lpi`, `.lfm`); 2-space indent; 100-col ruler |
| Ports | `8080` forwarded to host |
| Persistent volume | `synthcohort-devdata` mounted at `/data` (SQLite DB lives here) |
| Env | `DB_PATH=/data/synthcohort.db`, `PORT=8080` |

### Frontend — [`frontend/.devcontainer/`](../frontend/.devcontainer/)

Uses Microsoft's prebuilt [`mcr.microsoft.com/devcontainers/typescript-node:20-bookworm`](https://github.com/devcontainers/images/tree/main/src/typescript-node) image.

| Layer | Includes |
|---|---|
| Toolchain | Node 20.x, npm, TypeScript |
| `postCreateCommand` | `npm install` |
| User | Non-root `node` |
| Editor extensions | ESLint, Prettier, React snippets, Tailwind IntelliSense (harmless if unused), Docker, GitLens, GitHub PR |
| Settings | Format-on-save with Prettier; uses workspace TypeScript SDK from `node_modules` |
| Ports | `5173` (Vite dev), `4173` (Vite preview) |
| Env | `VITE_API_TARGET=http://host.docker.internal:8080` (so the Vite proxy reaches a backend running on the host or in the backend dev container) |

## How to open

### Single service

```text
File ▸ Open Folder…   →  backend/        (or frontend/)
F1 (Command Palette)  →  Dev Containers: Reopen in Container
```

First launch builds the image. **Backend**: ~5–10 minutes the first time, much faster thereafter
(BuildKit caches apt layers). **Frontend**: ~30 seconds.

Once attached, a "Dev Container: SynthCohort Backend …" badge appears in the bottom-left of VS Code.
All terminals you open from this window run inside the container.

### Both services side by side (multi-root workspace)

Open the bundled workspace file:

```text
File ▸ Open Workspace from File…  →  synthcohort.code-workspace
```

You'll see four roots in the Explorer (root, backend, frontend, docs). To enter a dev container,
right-click the service folder and pick **Reopen Folder in Container**. VS Code spawns a new
window attached to that container; your original window stays free to run host-side commands
(e.g. `docker compose up frontend` while you debug the backend in its container).

## Recommended workflows

### Pure backend (most common for this project)

Backend in dev container, frontend either off or running via `docker compose up frontend` on the
host:

```bash
# In the backend dev container:
lazbuild --build-mode=Release src/synthcohort.lpi
./src/synthcohort           # listens on :8080 → forwarded to host:8080

# Verify from your host terminal or a browser:
curl http://localhost:8080/api/health
```

### Pure frontend

Frontend in dev container, backend running as a production container on the host:

```bash
# On the host (one-time, in another terminal):
docker compose up -d backend

# In the frontend dev container:
npm run dev                 # http://localhost:5173, proxies /api/* to host:8080
```

### Both at once

Open `synthcohort.code-workspace`, reopen each subfolder in its container in separate VS Code
windows. The frontend container's `VITE_API_TARGET` already points at
`http://host.docker.internal:8080`, which on Docker Desktop reaches the backend dev container's
forwarded port.

## Volume management

The backend dev container mounts a named Docker volume at `/data`:

```bash
docker volume ls | grep synthcohort-devdata     # the dev container's SQLite store
docker volume ls | grep synthcohort-data        # the production compose's SQLite store
```

These are independent. Wiping one doesn't affect the other.

### Resetting the dev DB

```bash
docker volume rm synthcohort-devdata    # removes the volume entirely
# next dev container start re-initialises a fresh empty volume from the image
```

> If you change `/data` ownership in the Dockerfile, you **must** also remove the existing volume.
> Docker only initialises a volume's permissions from the image **on first mount**. Subsequent
> mounts keep whatever permissions the volume already has. After a Dockerfile change that affects
> `/data`, run `docker volume rm synthcohort-devdata`, then "Rebuild Container".

## Troubleshooting

### `chmod: changing permissions of '/data': Operation not permitted`

The named volume was created with root ownership (e.g. from an older container image), then
remounted in a container where the active user is non-root. The Dockerfile now pre-creates `/data`
as `vscode` so a *fresh* volume inherits that ownership, but **existing** volumes keep their old
permissions. Fix:

```bash
docker volume rm synthcohort-devdata
```

Then "Dev Containers: Rebuild Container" in VS Code.

### Image build fails with apt 'Connection timed out' / 'Hash Sum mismatch'

Network blip from the Debian mirror. Just rebuild — BuildKit cache mounts pick up partial
downloads.

### `lazbuild: command not found` inside the dev container

You're in the frontend dev container, not the backend one. Check the VS Code bottom-left badge.
"Reopen Folder in Container" the `backend/` folder.

### Port 8080 / 5173 already in use on the host

VS Code auto-allocates a different host port when the requested one is busy — check the
**Ports** panel at the bottom of the editor for the actual mapping. You can also stop the
conflicting service (`docker compose down`) and rebuild the container to reclaim the standard port.

### Pascal syntax highlighting looks wrong

The `alefragnani.pascal` extension highlights well but doesn't fully parse `{$mode objfpc}`-specific
constructs. For semantic features (go-to-definition, refactor), open the project in the actual
Lazarus IDE on your host — see [DEVELOPMENT.md](DEVELOPMENT.md#b-native-on-macos).

### "Cannot connect to the Docker daemon" when launching the container

Docker Desktop isn't running, or your user isn't in the `docker` group on Linux. Start Docker
Desktop, or `sudo usermod -aG docker $USER && newgrp docker`.

### The dev container is huge / slow to build

The backend image pulls all of Lazarus including the LCL/GTK2 dev stack (needed by Debian's
`lazarus` meta-package even though we don't use the GUI bits). That's ~600 MB of apt content.
This is one-time cost — subsequent rebuilds use the BuildKit apt cache and finish in ~30 seconds.

### Going off-spec: customising

These devcontainer.json files are reasonable defaults, not commandments. Local-only tweaks
(extra extensions, env vars, mounts) belong in a sibling `.devcontainer/devcontainer.local.json` and
your `.git/info/exclude`, not in the committed file.

## Reference

- [`backend/.devcontainer/devcontainer.json`](../backend/.devcontainer/devcontainer.json)
- [`backend/.devcontainer/Dockerfile`](../backend/.devcontainer/Dockerfile)
- [`frontend/.devcontainer/devcontainer.json`](../frontend/.devcontainer/devcontainer.json)
- [`synthcohort.code-workspace`](../synthcohort.code-workspace) — multi-root workspace
- Spec: <https://containers.dev/>
- VS Code Dev Containers docs: <https://code.visualstudio.com/docs/devcontainers/containers>
