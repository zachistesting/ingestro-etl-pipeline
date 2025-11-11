import type { Sql } from "postgres";

export interface GetRecordsRequest {
  customerId?: string;
  startDate?: string;
  endDate?: string;
  s3Key?: string;
  page: number;
  limit: number;
  sortBy: string;
  sortOrder: "asc" | "desc";
}

export interface IngestedRecord {
  id: string;
  customer_id: string;
  content_hash: string;
  record_data: Record<string, unknown>;
  s3_key: string | null;
  processed_at: string;
  metadata: Record<string, unknown> | null;
}

export interface GetRecordsResponse {
  records: IngestedRecord[];
  pagination: {
    page: number;
    limit: number;
    total: number;
    totalPages: number;
  };
}

export interface RecordsRepository {
  findWithPagination(request: GetRecordsRequest): Promise<GetRecordsResponse>;
}

export class PostgresRecordsRepository implements RecordsRepository {
  constructor(private postgres: Sql) {}

  async findWithPagination(request: GetRecordsRequest): Promise<GetRecordsResponse> {
    const { customerId, startDate, endDate, s3Key, page, limit, sortBy, sortOrder } = request;
    const offset = (page - 1) * limit;

    const conditions: string[] = [];
    const params: unknown[] = [];
    let paramIndex = 1;

    if (customerId) {
      conditions.push(`customer_id = $${paramIndex++}`);
      params.push(customerId);
    }
    if (startDate) {
      conditions.push(`processed_at >= $${paramIndex++}`);
      params.push(startDate);
    }
    if (endDate) {
      conditions.push(`processed_at <= $${paramIndex++}`);
      params.push(endDate);
    }
    if (s3Key) {
      conditions.push(`s3_key = $${paramIndex++}`);
      params.push(s3Key);
    }

    const whereClause = conditions.length > 0 ? `WHERE ${conditions.join(" AND ")}` : "";

    const validSortColumns = ["processed_at", "customer_id", "id"];
    const safeSortBy = validSortColumns.includes(sortBy) ? sortBy : "processed_at";
    const safeSortOrder = sortOrder === "asc" ? "ASC" : "DESC";

    const countQuery = `SELECT COUNT(*) as count FROM ingested_records ${whereClause}`;
    const countResult = await this.postgres.unsafe(countQuery, params as never[]);
    const total = Number.parseInt(countResult[0].count as string);

    const query = `
      SELECT id, customer_id, content_hash, record_data, s3_key, processed_at, metadata
      FROM ingested_records
      ${whereClause}
      ORDER BY ${safeSortBy} ${safeSortOrder}
      LIMIT $${paramIndex++} OFFSET $${paramIndex++}
    `;
    params.push(limit, offset);

    const result = await this.postgres.unsafe(query, params as never[]);

    return {
      records: result.map((row) => ({
        id: row.id as string,
        customer_id: row.customer_id as string,
        content_hash: row.content_hash as string,
        record_data: row.record_data as Record<string, unknown>,
        s3_key: (row.s3_key as string | null) ?? null,
        processed_at: new Date(row.processed_at as string).toISOString(),
        metadata: (row.metadata as Record<string, unknown> | null) ?? null,
      })),
      pagination: {
        page,
        limit,
        total,
        totalPages: Math.ceil(total / limit),
      },
    };
  }
}
