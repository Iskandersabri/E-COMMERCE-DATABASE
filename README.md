# CashCart — Smart COD Commerce Engine

## Purpose

Advanced Databases capstone (PostgreSQL 18 + MongoDB 8).

## Quickstart

```sh
docker compose --profile sql --profile doc up -d
docker compose ps
```

## Connect

```sh
docker compose exec postgres psql -U cashcart_app -d cashcart
docker compose exec mongo mongosh -u cashcart_app -p cashcart_dev_2026 --authenticationDatabase admin cashcart
```

## Reset

```sh
docker compose down -v
```

## Folder map

- `postgres/initdb/` — PostgreSQL initialization scripts
- `mongo/initdb/` — MongoDB initialization scripts
- `docs/` — project documentation notes
- `decision_log.md` — project decision log
