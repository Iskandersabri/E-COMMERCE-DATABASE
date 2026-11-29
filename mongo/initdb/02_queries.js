
db = db.getSiblingDB("cashcart");

print("\n=== Query 1: Fetch a single product page (the core read pattern) ===");
print("Pattern: product_id lookup returns full document in ONE read.");
let q1 = db.products.findOne({ product_id: 1 });
printjson(q1 ? { product_id: q1.product_id, title: q1.title, variants: q1.variants.length, media: q1.media.length } : "No product 1");


print("\n=== Query 2: Filter by category + tags (indexed array lookup) ===");
print("Pattern: catalog browsing by category_path + tag array.");
let q2 = db.products.find(
    { category_path: "electronics", tags: "tv" },
    { product_id: 1, title: 1, price: 1, _id: 0 }
).limit(5).toArray();
printjson(q2);


print("\n=== Query 3: Aggregation — average review count and rating per seller ===");
print("Pattern: aggregation pipeline over embedded reviews (no JOIN needed).");
let q3 = db.products.aggregate([
    { $unwind: { path: "$reviews", preserveNullAndEmptyArrays: true } },
    { $group: {
        _id: "$seller_id",
        product_count: { $sum: 1 },
        total_reviews: { $sum: 1 },
        avg_rating: { $avg: "$reviews.rating" }
    }},
    { $sort: { avg_rating: -1 } },
    { $limit: 5 }
]).toArray();
printjson(q3);


print("\n=== Query 4: Aggregation — RTO rate rollup by category ===");
print("Pattern: category-level risk analytics from embedded stats.");
let q4 = db.products.aggregate([
    { $group: {
        _id: { $arrayElemAt: ["$category_path", 0] },
        product_count: { $sum: 1 },
        avg_rto_rate: { $avg: "$stats.rto_rate_last_30d" }
    }},
    { $sort: { avg_rto_rate: -1 } }
]).toArray();
printjson(q4);


print("\n=== Query 5: Full-text search on title + description ===");
print("Pattern: text index (equivalent to PostgreSQL tsvector, but native).");
let q5 = db.products.find(
    { $text: { $search: "Smart TV" } },
    { score: { $meta: "textScore" }, product_id: 1, title: 1, _id: 0 }
).sort({ score: { $meta: "textScore" } }).limit(5).toArray();
printjson(q5);


print("\n=== All five queries executed ===");