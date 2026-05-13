# syntax=docker/dockerfile:1.6

# Build stage: full Lazarus toolchain to compile the .lpi project
FROM debian:bookworm-slim AS builder

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    rm -f /etc/apt/apt.conf.d/docker-clean && \
    apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        lazarus \
        fp-units-db \
        fp-units-net \
        fp-units-misc \
        libsqlite3-dev \
        ca-certificates

# lazbuild expects a primary config dir; pre-create it so the first invocation works
RUN mkdir -p /root/.lazarus

WORKDIR /build
COPY src/ ./src/

RUN lazbuild --build-mode=Release src/synthcohort.lpi && \
    test -x src/synthcohort && \
    strip src/synthcohort

# Runtime stage: lean image with just what the binary needs
FROM debian:bookworm-slim

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt,sharing=locked \
    rm -f /etc/apt/apt.conf.d/docker-clean && \
    apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        libsqlite3-0 \
        ca-certificates

COPY --from=builder /build/src/synthcohort /usr/local/bin/synthcohort

VOLUME ["/data"]
EXPOSE 8080

ENV DB_PATH=/data/synthcohort.db
ENV PORT=8080

CMD ["/usr/local/bin/synthcohort"]
