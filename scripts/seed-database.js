#!/usr/bin/env node

import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import createPostgres from "postgres";

function loadEnv() {
  try {
    const envFile = readFileSync(".env", "utf8");
    for (const line of envFile.split("\n")) {
      const trimmed = line.trim();
      if (trimmed && !trimmed.startsWith("#")) {
        const [key, ...valueParts] = trimmed.split("=");
        if (key && valueParts.length > 0) {
          process.env[key.trim()] = valueParts.join("=").trim();
        }
      }
    }
  } catch {
    // .env file not found, use defaults
  }
}

loadEnv();

function getPostgresConfig() {
  return {
    host: process.env.POSTGRES_HOST || "localhost",
    port: Number.parseInt(process.env.POSTGRES_PORT || "5432"),
    database: process.env.POSTGRES_DB || "ingestro",
    user: process.env.POSTGRES_USER || "postgres",
    password: process.env.POSTGRES_PASSWORD || "postgres",
  };
}

const postgres = createPostgres({
  ...getPostgresConfig(),
  max: 2,
});

function computeContentHash(record) {
  const jsonString = JSON.stringify(record);
  return createHash("sha256").update(jsonString).digest("hex");
}

async function seedDatabase() {
  console.log("🌱 Seeding database with test data...");

  const customers = ["customer-001", "customer-002", "customer-003"];
  const s3Keys = [
    "uploads/customer-001/file1.csv",
    "uploads/customer-001/file2.json",
    "uploads/customer-002/file1.csv",
    "uploads/customer-003/file1.json",
  ];

  const records = [];
  const now = new Date();

  for (let i = 0; i < 50; i++) {
    const customerId = customers[i % customers.length];
    const s3Key = s3Keys[i % s3Keys.length];
    const processedAt = new Date(now.getTime() - i * 60000);

    const recordData = {
      id: `record-${i.toString().padStart(4, "0")}`,
      name: `Test Record ${i}`,
      value: i * 10,
      timestamp: processedAt.toISOString(),
      category: ["A", "B", "C"][i % 3],
    };

    const contentHash = computeContentHash(recordData);

    records.push({
      customer_id: customerId,
      content_hash: contentHash,
      record_data: recordData,
      s3_key: s3Key,
      processed_at: processedAt,
    });
  }

  try {
    await postgres`
      INSERT INTO ingested_records ${postgres(
        records,
        "customer_id",
        "content_hash",
        "record_data",
        "s3_key",
        "processed_at",
      )}
      ON CONFLICT (customer_id, content_hash) DO NOTHING
    `;

    console.log(`✅ Inserted ${records.length} test records`);
    console.log(`   - Customer IDs: ${customers.join(", ")}`);
    console.log(`   - S3 Keys: ${s3Keys.length} unique keys`);
    console.log(`   - Date range: ${records[records.length - 1].processed_at.toISOString()} to ${records[0].processed_at.toISOString()}`);
  } catch (error) {
    console.error("❌ Failed to seed database:", error);
    process.exit(1);
  } finally {
    await postgres.end();
  }
}

seedDatabase();
