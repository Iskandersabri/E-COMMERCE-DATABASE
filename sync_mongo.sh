

set -euo pipefail

echo "=== Step 1: Export PostgreSQL products -> exports/products.json ==="
docker compose --profile sql --profile doc exec -T postgres \
  psql -U cashcart_app -d cashcart \
  -f /docker-entrypoint-initdb.d/07_export_products.sql

echo "=== Step 2: Verify export file ==="
docker compose --profile sql --profile doc exec -T postgres \
  ls -la /exports/products.json

echo "=== Step 3: Drop MongoDB products collection ==="
docker compose --profile sql --profile doc exec -T mongo \
  mongosh -u cashcart_app -p cashcart_dev_2026 \
  --authenticationDatabase admin cashcart --quiet \
  --eval 'db.products.drop()'

echo "=== Step 4: Re-run the MongoDB importer ==="
docker compose --profile sql --profile doc exec -T mongo \
  mongosh -u cashcart_app -p cashcart_dev_2026 \
  --authenticationDatabase admin cashcart \
  --file /docker-entrypoint-initdb.d/01_seed_products.js

echo "=== Step 5: Verify ==="
docker compose --profile sql --profile doc exec -T mongo \
  mongosh -u cashcart_app -p cashcart_dev_2026 \
  --authenticationDatabase admin cashcart --quiet \
  --eval 'print("Products: " + db.products.countDocuments())'

echo "=== Sync complete ==="