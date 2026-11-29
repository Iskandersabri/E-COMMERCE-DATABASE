print("=== CashCart MongoDB seed starting ===");

// Switch to the app database (created on first write)
db = db.getSiblingDB("cashcart");

// Check if already seeded (idempotent)
if (db.products.countDocuments() > 0) {
    print("Products already seeded, skipping.");
    print("Count: " + db.products.countDocuments());
    quit(0);
}

// Read the JSON file exported by PostgreSQL
let raw;
try {
    raw = fs.readFileSync("/exports/products.json", "utf8");
} catch (e) {
    print("ERROR: Could not read /exports/products.json: " + e.message);
    print("Did you mount ./exports into both containers?");
    quit(1);
}

if (!raw || raw.trim() === "" || raw.trim() === "null") {
    print("ERROR: /exports/products.json is empty. No products to import.");
    quit(1);
}

let products;
try {
    products = JSON.parse(raw);
} catch (e) {
    print("ERROR: Cannot parse products.json: " + e.message);
    print("First 200 chars: " + raw.substring(0, 200));
    quit(1);
}

if (!Array.isArray(products)) {
    print("ERROR: Expected an array, got: " + typeof products);
    quit(1);
}

// Add MongoDB-side metadata
products.forEach(p => {
    p._migrated_at = new Date();
    p._source = "postgres";
});

db.products.insertMany(products, { ordered: false });
print("Inserted " + db.products.countDocuments() + " product documents.");

// Indexes for the 5 required queries
print("Creating indexes...");
db.products.createIndex({ product_id: 1 }, { unique: true, name: "idx_product_id" });
db.products.createIndex({ seller_id: 1 }, { name: "idx_seller_id" });
db.products.createIndex({ category_path: 1 }, { name: "idx_category_path" });
db.products.createIndex({ tags: 1 }, { name: "idx_tags" });
db.products.createIndex({ "variants.sku": 1 }, { name: "idx_variant_sku" });
db.products.createIndex(
    { title: "text", description: "text" },
    { name: "idx_text_search" }
);

print("=== CashCart MongoDB seed complete ===");
print("Total products: " + db.products.countDocuments());
print("Indexes: " + db.products.getIndexes().map(i => i.name).join(", "));