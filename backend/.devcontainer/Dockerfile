# Dev container for the Lazarus backend.
# Heavier than the production builder image — adds dev tooling (git, vim, sqlite3 client, etc.)
# and a non-root `vscode` user. Same Lazarus/FPC versions as production.

FROM debian:bookworm-slim

# Avoid prompts during apt operations
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
        # Lazarus / FPC toolchain — same set as the production build
        lazarus \
        fp-units-db \
        fp-units-net \
        fp-units-misc \
        libsqlite3-dev \
        libsqlite3-0 \
        # Dev tooling
        git \
        curl \
        wget \
        ca-certificates \
        sudo \
        vim \
        less \
        jq \
        sqlite3 \
        procps \
        # Bash completions etc.
        bash-completion \
    && rm -rf /var/lib/apt/lists/*

# Create the non-root user expected by VS Code dev containers
ARG USERNAME=vscode
ARG USER_UID=1000
ARG USER_GID=1000
RUN groupadd --gid ${USER_GID} ${USERNAME} \
    && useradd --uid ${USER_UID} --gid ${USER_GID} -m -s /bin/bash ${USERNAME} \
    && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
    && chmod 0440 /etc/sudoers.d/${USERNAME}

# Pre-create lazbuild config dir so the first invocation doesn't complain
RUN mkdir -p /home/${USERNAME}/.lazarus && chown -R ${USERNAME}:${USERNAME} /home/${USERNAME}/.lazarus

# Pre-create /data and hand ownership to vscode so the SQLite volume mount inherits it.
# (Named volumes seed their contents and permissions from the image's directory on first mount.)
RUN mkdir -p /data && chown ${USERNAME}:${USERNAME} /data

USER ${USERNAME}
WORKDIR /workspace

# Quick smoke check that the toolchain is wired up
RUN lazbuild --version || true
