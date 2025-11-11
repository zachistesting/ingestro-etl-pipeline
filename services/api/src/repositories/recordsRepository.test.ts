import type { Sql } from "postgres";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { PostgresRecordsRepository } from "./recordsRepository";

const { mockQuery } = vi.hoisted(() => ({
  mockQuery: vi.fn(),
}));

vi.mock("postgres", () => ({
  default: vi.fn(() => ({
    unsafe: mockQuery,
  })),
}));

function createTestRepository(): PostgresRecordsRepository {
  const mockPostgres = {
    unsafe: mockQuery,
  } as unknown as Sql;
  return new PostgresRecordsRepository(mockPostgres);
}

describe("PostgresRecordsRepository", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  afterEach(() => {
    vi.clearAllMocks();
  });

  it("finds records with pagination", async () => {
    const repository = createTestRepository();
    mockQuery.mockResolvedValueOnce([{ count: "10" }]).mockResolvedValueOnce([
      {
        id: "1",
        customer_id: "customer1",
        content_hash: "abc123",
        record_data: { name: "test" },
        s3_key: "key1",
        processed_at: "2024-01-01T00:00:00Z",
        metadata: null,
      },
    ]);

    const result = await repository.findWithPagination({
      page: 1,
      limit: 10,
      sortBy: "processed_at",
      sortOrder: "desc",
    });

    expect(result.records).toHaveLength(1);
    expect(result.pagination.total).toBe(10);
  });

  it("filters by customerId", async () => {
    const repository = createTestRepository();
    mockQuery.mockResolvedValueOnce([{ count: "5" }]).mockResolvedValueOnce([]);

    await repository.findWithPagination({
      customerId: "customer1",
      page: 1,
      limit: 10,
      sortBy: "processed_at",
      sortOrder: "desc",
    });

    const countQuery = mockQuery.mock.calls[0][0] as string;
    expect(countQuery).toContain("customer_id = $1");
  });
});
