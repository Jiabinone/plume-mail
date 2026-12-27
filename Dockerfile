FROM rust:1.88-slim-bookworm AS builder
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends pkg-config ca-certificates && rm -rf /var/lib/apt/lists/*
COPY Cargo.toml Cargo.lock* ./
COPY crates ./crates
RUN cargo build --release --bin plume

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl && rm -rf /var/lib/apt/lists/*
RUN useradd -m -u 10001 plume && mkdir -p /data && chown plume:plume /data
COPY --from=builder /app/target/release/plume /usr/local/bin/plume
USER plume
ENV PLUME_HOME=/data
ENV PLUME_MODE=http
ENV PLUME_LISTEN=0.0.0.0:7878
EXPOSE 7878
VOLUME ["/data"]
HEALTHCHECK --interval=30s --timeout=5s --retries=3 CMD curl -fsS http://127.0.0.1:7878/healthz || exit 1
ENTRYPOINT ["/usr/local/bin/plume", "daemon"]
