#!/usr/bin/env node

import { faker } from "@faker-js/faker";
import { createWriteStream, mkdirSync, readdirSync, renameSync, statSync, unlinkSync } from "fs";
import { dirname, join } from "path";
import { fileURLToPath } from "url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

// Ensure test-data directory exists
const TEST_DATA_DIR = join(process.cwd(), "test-data");
mkdirSync(TEST_DATA_DIR, { recursive: true });

/**
 * Generate a date in various formats (mixed for testing normalization)
 */
function generateDate(index) {
  const date = faker.date.recent({ days: 30 });
  const formats = [
    // ISO 8601 (keep some)
    () => date.toISOString(),
    // MM/DD/YYYY
    () =>
      `${String(date.getMonth() + 1).padStart(2, "0")}/${String(date.getDate()).padStart(2, "0")}/${date.getFullYear()}`,
    // DD-MM-YYYY
    () =>
      `${String(date.getDate()).padStart(2, "0")}-${String(date.getMonth() + 1).padStart(2, "0")}-${date.getFullYear()}`,
    // YYYY-MM-DD (date only)
    () =>
      `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`,
    // MMM DD, YYYY (e.g., "Dec 25, 2023")
    () => {
      const months = [
        "Jan",
        "Feb",
        "Mar",
        "Apr",
        "May",
        "Jun",
        "Jul",
        "Aug",
        "Sep",
        "Oct",
        "Nov",
        "Dec",
      ];
      return `${months[date.getMonth()]} ${date.getDate()}, ${date.getFullYear()}`;
    },
    // YYYY/MM/DD
    () =>
      `${date.getFullYear()}/${String(date.getMonth() + 1).padStart(2, "0")}/${String(date.getDate()).padStart(2, "0")}`,
  ];

  // Use index to deterministically select format (ensures variety)
  const formatIndex = index % formats.length;
  return formats[formatIndex]();
}

/**
 * Add trailing spaces randomly to string values (for testing normalization)
 */
function addTrailingSpaces(value, index) {
  if (typeof value !== "string" || value === null || value === undefined) {
    return value;
  }
  // Add trailing spaces to ~30% of string fields
  if (index % 3 === 0 || index % 7 === 0) {
    const spaces = " ".repeat(Math.floor(Math.random() * 3) + 1); // 1-3 spaces
    return value + spaces;
  }
  return value;
}

/**
 * Generate a single record with realistic fake data
 */
function generateRecord(index) {
  const userName = faker.person.fullName();
  const userEmail = faker.internet.email();
  const companyName = faker.company.name();
  const cityName = faker.location.city();
  const countryName = faker.location.country();
  const productName = faker.commerce.productName();
  const categoryName = faker.commerce.department();

  return {
    id: `record-${index.toString().padStart(8, "0")}`,
    timestamp: generateDate(index),
    created_at: generateDate(index + 100), // Different date field
    updated_at: generateDate(index + 200), // Different date field
    order_date: generateDate(index + 300), // Different date field
    delivery_date: generateDate(index + 400), // Different date field
    processed_at: generateDate(index + 500), // Different date field
    expiry_date: generateDate(index + 600), // Different date field
    registration_date: generateDate(index + 700), // Different date field
    user: {
      id: faker.string.uuid(),
      name: addTrailingSpaces(userName, index),
      email: addTrailingSpaces(userEmail, index + 1),
      company: addTrailingSpaces(companyName, index + 2),
    },
    transaction: {
      type: faker.helpers.arrayElement([
        "purchase",
        "refund",
        "subscription",
        "renewal",
        "cancellation",
      ]),
      amount: parseFloat(faker.finance.amount({ min: 10, max: 5000, dec: 2 })),
      currency: faker.finance.currencyCode(),
      status: faker.helpers.arrayElement(["pending", "completed", "failed", "cancelled"]),
      payment_method: faker.helpers.arrayElement([
        "credit_card",
        "debit_card",
        "paypal",
        "bank_transfer",
      ]),
      transaction_date: generateDate(index + 800), // Another date field
    },
    product: {
      id: faker.string.uuid(),
      name: addTrailingSpaces(productName, index + 3),
      category: addTrailingSpaces(categoryName, index + 4),
      price: parseFloat(faker.commerce.price({ min: 10, max: 1000, dec: 2 })),
      release_date: generateDate(index + 900), // Product release date
    },
    location: {
      country: addTrailingSpaces(countryName, index + 5),
      city: addTrailingSpaces(cityName, index + 6),
      zipCode: faker.location.zipCode(),
      latitude: parseFloat(faker.location.latitude()),
      longitude: parseFloat(faker.location.longitude()),
    },
    device: {
      type: faker.helpers.arrayElement(["mobile", "desktop", "tablet"]),
      os: faker.helpers.arrayElement(["iOS", "Android", "Windows", "macOS", "Linux"]),
      browser: faker.helpers.arrayElement(["Chrome", "Firefox", "Safari", "Edge"]),
      ip: faker.internet.ip(),
      last_seen: generateDate(index + 1000), // Device last seen date
    },
    metadata: {
      source: faker.helpers.arrayElement(["web", "mobile_app", "api", "admin_portal"]),
      campaign: faker.helpers.arrayElement([
        "summer_sale",
        "black_friday",
        "new_year",
        "spring_promo",
        null,
      ]),
      referrer: faker.internet.url(),
      user_agent: faker.internet.userAgent(),
      first_visit: generateDate(index + 1100), // First visit date
      last_activity: generateDate(index + 1200), // Last activity date
    },
  };
}

/**
 * Flatten a record for CSV output
 */
function flattenRecord(record) {
  return {
    id: record.id,
    timestamp: record.timestamp,
    created_at: record.created_at,
    updated_at: record.updated_at,
    order_date: record.order_date,
    delivery_date: record.delivery_date,
    processed_at: record.processed_at,
    expiry_date: record.expiry_date,
    registration_date: record.registration_date,
    user_id: record.user.id,
    user_name: record.user.name,
    user_email: record.user.email,
    user_company: record.user.company,
    transaction_type: record.transaction.type,
    transaction_amount: record.transaction.amount,
    transaction_currency: record.transaction.currency,
    transaction_status: record.transaction.status,
    transaction_date: record.transaction.transaction_date,
    payment_method: record.transaction.payment_method,
    product_id: record.product.id,
    product_name: record.product.name,
    product_category: record.product.category,
    product_price: record.product.price,
    product_release_date: record.product.release_date,
    country: record.location.country,
    city: record.location.city,
    zip_code: record.location.zipCode,
    device_type: record.device.type,
    device_os: record.device.os,
    device_browser: record.device.browser,
    device_last_seen: record.device.last_seen,
    ip_address: record.device.ip,
    source: record.metadata.source,
    campaign: record.metadata.campaign || "",
    first_visit: record.metadata.first_visit,
    last_activity: record.metadata.last_activity,
  };
}

/**
 * Generate JSON file
 */
async function generateJSON(filename, count) {
  console.log(`\n📝 Generating JSON file: ${filename}`);
  console.log(`   Records: ${count.toLocaleString()}`);

  const startTime = Date.now();
  let actualRecordCount = 0;
  // Use highWaterMark: 0 to disable buffering, making writes immediate
  const stream = createWriteStream(filename, { flags: "w", highWaterMark: 0 });

  // Write opening bracket
  stream.write("[\n");

  // Write records
  for (let i = 0; i < count; i++) {
    const record = generateRecord(i);
    const jsonRecord = JSON.stringify(record, null, 2);

    // Indent each line of the record
    const indentedRecord = jsonRecord
      .split("\n")
      .map((line, idx) => {
        if (idx === 0) return "  " + line;
        return "  " + line;
      })
      .join("\n");

    const recordText = indentedRecord + (i < count - 1 ? ",\n" : "\n");

    // Check if we can write, if not wait for drain
    if (!stream.write(recordText)) {
      await new Promise((resolve) => stream.once("drain", resolve));
    }

    actualRecordCount++;
    if ((i + 1) % 10000 === 0) {
      process.stdout.write(`\r   Progress: ${(((i + 1) / count) * 100).toFixed(1)}%`);
    }
  }

  process.stdout.write(`\r   Progress: 100.0%\n`);

  // Write closing bracket
  stream.write("]");
  stream.end();

  // Wait for stream to finish before calculating size
  return new Promise((resolve, reject) => {
    stream.on("finish", () => {
      const duration = ((Date.now() - startTime) / 1000).toFixed(2);
      const stats = statSync(filename);
      const sizeBytes = stats.size;

      // Verify record count
      if (actualRecordCount !== count) {
        reject(new Error(`Record count mismatch: expected ${count}, got ${actualRecordCount}`));
        return;
      }

      console.log(`   ✅ Generated in ${duration}s`);
      console.log(`   📦 File size: ${(sizeBytes / 1024 / 1024).toFixed(2)} MB`);
      console.log(`   📊 Records: ${actualRecordCount.toLocaleString()}`);
      resolve({ sizeBytes, recordCount: actualRecordCount });
    });
    stream.on("error", reject);
  });
}

/**
 * Generate CSV file
 */
async function generateCSV(filename, count) {
  console.log(`\n📝 Generating CSV file: ${filename}`);
  console.log(`   Records: ${count.toLocaleString()}`);

  const startTime = Date.now();
  let actualRecordCount = 0;
  // Use highWaterMark: 0 to disable buffering, making writes immediate
  const stream = createWriteStream(filename, { flags: "w", highWaterMark: 0 });

  // Write header
  const sampleRecord = flattenRecord(generateRecord(0));
  const headers = Object.keys(sampleRecord);
  stream.write(headers.join(",") + "\n");

  // Write records
  for (let i = 0; i < count; i++) {
    const record = generateRecord(i);
    const flatRecord = flattenRecord(record);
    const row = headers
      .map((h) => {
        const value = flatRecord[h];
        // Escape commas and quotes in CSV
        if (typeof value === "string" && (value.includes(",") || value.includes('"'))) {
          return `"${value.replace(/"/g, '""')}"`;
        }
        return value;
      })
      .join(",");

    // Check if we can write, if not wait for drain
    if (!stream.write(row + "\n")) {
      await new Promise((resolve) => stream.once("drain", resolve));
    }

    actualRecordCount++;
    if ((i + 1) % 10000 === 0) {
      process.stdout.write(`\r   Progress: ${(((i + 1) / count) * 100).toFixed(1)}%`);
    }
  }

  process.stdout.write(`\r   Progress: 100.0%\n`);
  stream.end();

  // Wait for stream to finish before calculating size
  return new Promise((resolve, reject) => {
    stream.on("finish", () => {
      const duration = ((Date.now() - startTime) / 1000).toFixed(2);
      const stats = statSync(filename);
      const sizeBytes = stats.size;

      // Verify record count (CSV has header, so actualRecordCount should equal count)
      if (actualRecordCount !== count) {
        reject(new Error(`Record count mismatch: expected ${count}, got ${actualRecordCount}`));
        return;
      }

      console.log(`   ✅ Generated in ${duration}s`);
      console.log(`   📦 File size: ${(sizeBytes / 1024 / 1024).toFixed(2)} MB`);
      console.log(`   📊 Records: ${actualRecordCount.toLocaleString()}`);
      resolve({ sizeBytes, recordCount: actualRecordCount });
    });
    stream.on("error", reject);
  });
}

/**
 * Estimate record count from target file size
 */
function estimateRecordCount(targetSizeMB, format) {
  const sampleRecord = generateRecord(0);
  const sampleSize =
    format === "json"
      ? Buffer.byteLength(JSON.stringify(sampleRecord, null, 2))
      : Buffer.byteLength(Object.values(flattenRecord(sampleRecord)).join(","));

  const targetBytes = targetSizeMB * 1024 * 1024;
  const estimatedCount = Math.floor(targetBytes / sampleSize);

  console.log(`\n🔍 Estimation:`);
  console.log(`   Sample record size: ${sampleSize} bytes`);
  console.log(`   Target size: ${targetSizeMB} MB`);
  console.log(`   Estimated records: ${estimatedCount.toLocaleString()}`);

  return estimatedCount;
}

/**
 * Parse CLI arguments
 */
function parseArgs() {
  const args = process.argv.slice(2);
  const options = {
    format: "json",
    output: null,
    rows: null,
    size: null,
  };

  for (let i = 0; i < args.length; i++) {
    const arg = args[i];

    switch (arg) {
      case "-f":
      case "--format":
        options.format = args[++i];
        break;
      case "-o":
      case "--output":
        options.output = args[++i];
        break;
      case "-r":
      case "--rows":
        options.rows = parseInt(args[++i], 10);
        if (isNaN(options.rows) || options.rows <= 0) {
          console.error(`❌ Error: Invalid row count: ${args[i]}`);
          process.exit(1);
        }
        break;
      case "-s":
      case "--size":
        options.size = parseFloat(args[++i]);
        break;
      case "-h":
      case "--help":
        printHelp();
        process.exit(0);
      default:
        console.error(`Unknown option: ${arg}`);
        printHelp();
        process.exit(1);
    }
  }

  // Validation
  if (!options.rows && !options.size) {
    console.error("❌ Error: Must specify either --rows or --size");
    printHelp();
    process.exit(1);
  }

  if (options.rows && options.size) {
    console.error("❌ Error: Cannot specify both --rows and --size");
    printHelp();
    process.exit(1);
  }

  if (options.format !== "json" && options.format !== "csv") {
    console.error(`❌ Error: Format must be 'json' or 'csv', got '${options.format}'`);
    process.exit(1);
  }

  return options;
}

/**
 * Print help message
 */
function printHelp() {
  console.log(`
🎲 Test Data Generator with Faker.js

Usage:
  node generate-test-data.js [options]

Options:
  -r, --rows <number>     Number of records to generate
  -s, --size <MB>        Target file size in megabytes
  -f, --format <type>    Output format: json or csv (default: json)
  -o, --output <path>    Output file path (default: auto-generated)
  -h, --help             Show this help message

Examples:
  # Generate 10,000 records as JSON
  node generate-test-data.js --rows 10000

  # Generate ~50MB CSV file
  node generate-test-data.js --size 50 --format csv

  # Generate 1 million records to specific file
  node generate-test-data.js --rows 1000000 --output data/test-data.json

  # Generate 100MB JSON file
  node generate-test-data.js --size 100 --format json

Quick Sizes:
  1MB    ≈ 500 records
  10MB   ≈ 5,000 records
  100MB  ≈ 50,000 records
  1GB    ≈ 500,000 records

Generated Fields:
  - User data (name, email, company)
  - Transaction details (type, amount, status)
  - Product information
  - Location data (country, city, coordinates)
  - Device information (type, OS, browser)
  - Metadata (source, campaign, referrer)
`);
}

/**
 * Format file size for filename
 */
function formatFileSize(sizeBytes) {
  const kb = sizeBytes / 1024;
  const mb = kb / 1024;
  const gb = mb / 1024;

  if (gb >= 1) {
    return `${gb.toFixed(2)}gb`;
  } else if (mb >= 1) {
    return `${mb.toFixed(2)}mb`;
  } else {
    return `${kb.toFixed(2)}kb`;
  }
}

/**
 * Generate final filename with actual row count and size
 */
function generateFinalFilename(recordCount, sizeBytes, extension) {
  const sizeStr = formatFileSize(sizeBytes);
  return `test-data-${recordCount}-rows-${sizeStr}.${extension}`;
}

/**
 * Main function
 */
async function main() {
  const options = parseArgs();

  console.log("🎲 Test Data Generator");
  console.log("━".repeat(50));

  // Determine record count
  let recordCount;
  if (options.rows) {
    recordCount = options.rows;
    console.log(`📊 Requested rows: ${recordCount.toLocaleString()}`);
  } else {
    recordCount = estimateRecordCount(options.size, options.format);
    console.log(`📊 Estimated rows from size: ${recordCount.toLocaleString()}`);
  }

  // If user specified output file, use it directly
  if (options.output) {
    const result =
      options.format === "json"
        ? await generateJSON(options.output, recordCount)
        : await generateCSV(options.output, recordCount);

    console.log(`\n✨ Success! File created at:\n   ${options.output}\n`);
    // Print file path on a separate line for script parsing
    console.log(`FILE_PATH:${options.output}`);
    return options.output;
  }

  // Check if a file with the same row count and format already exists
  // Only reuse if it matches the exact specification (rows or size)
  const rowCountPattern = new RegExp(`^test-data-${recordCount}-rows-.*\\.${options.format}$`);
  try {
    const existingFiles = readdirSync(TEST_DATA_DIR);
    for (const file of existingFiles) {
      if (rowCountPattern.test(file)) {
        const existingFile = join(TEST_DATA_DIR, file);
        console.log(
          `\nℹ️  File with ${recordCount.toLocaleString()} rows (${options.format}) already exists:`,
        );
        console.log(`   ${existingFile}`);
        console.log(`   Reusing existing file instead of generating a new one.\n`);
        // Print file path on a separate line for script parsing
        console.log(`FILE_PATH:${existingFile}`);
        return existingFile;
      }
    }
  } catch (error) {
    // Ignore errors when checking for existing files
  }

  console.log(
    `\n📝 No existing file found with ${recordCount.toLocaleString()} rows (${options.format}), generating new file...`,
  );

  // Generate temporary filename first
  const tempFile = join(TEST_DATA_DIR, `temp-${Date.now()}.${options.format}`);

  // Generate file
  let result;
  try {
    if (options.format === "json") {
      result = await generateJSON(tempFile, recordCount);
    } else {
      result = await generateCSV(tempFile, recordCount);
    }

    // Generate final filename with actual row count and size
    const finalFilename = generateFinalFilename(
      result.recordCount,
      result.sizeBytes,
      options.format,
    );
    const finalFile = join(TEST_DATA_DIR, finalFilename);

    // Rename file to final name
    renameSync(tempFile, finalFile);

    console.log(`\n✨ Success! File created at:\n   ${finalFile}\n`);
    // Print file path on a separate line for script parsing
    console.log(`FILE_PATH:${finalFile}`);
    return finalFile;
  } catch (error) {
    // Clean up temp file on error
    try {
      unlinkSync(tempFile);
    } catch (cleanupError) {
      // Ignore cleanup errors
    }
    console.error(`\n❌ Error: ${error.message}\n`);
    process.exit(1);
  }
}

// Run
main();
