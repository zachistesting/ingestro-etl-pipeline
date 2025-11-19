import { beforeEach, describe, expect, it, vi } from "vitest";
import { insertBadRecords, insertRecords } from "./database";

const { mockPostgresQuery } = vi.hoisted(() => ({
  mockPostgresQuery: vi.fn(),
}));

vi.mock("postgres", () => {
  const mockPostgres = vi.fn((strings: TemplateStringsArray, ...values: unknown[]) => {
    return mockPostgresQuery(strings, values);
  }) as unknown as {
    (strings: TemplateStringsArray, ...values: unknown[]): unknown;
    unsafe: (query: string, params: unknown[]) => unknown;
  };
  mockPostgres.unsafe = mockPostgres as any;
  return {
    default: vi.fn(() => mockPostgres),
  };
});

vi.mock("@ingestro/config", () => ({
  getPostgresConfig: () => ({
    host: "localhost",
    port: 5432,
    database: "test",
    user: "test",
    password: "test",
  }),
}));

vi.mock("@ingestro/logger", () => ({
  createLogger: () => ({
    debug: vi.fn(),
  }),
}));

describe("database", () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  describe("insertRecords", () => {
    it("inserts records and returns count", async () => {
      mockPostgresQuery.mockResolvedValue({ count: 2 });

      const result = await insertRecords(
        [
          { id: 1, name: "test1" },
          { id: 2, name: "test2" },
        ],
        "customer1",
        "s3-key",
      );

      expect(result).toBe(2);
      expect(mockPostgresQuery).toHaveBeenCalled();
    });
  });

  describe("insertBadRecords", () => {
    it("inserts bad records and returns count", async () => {
      mockPostgresQuery.mockResolvedValue({ count: 1 });

      const result = await insertBadRecords(
        [{ record: { id: 1 }, error: "Error 1", errorType: "VALIDATION_ERROR" }],
        "customer1",
      );

      expect(result).toBe(1);
      expect(mockPostgresQuery).toHaveBeenCalled();
    });
  });
});
