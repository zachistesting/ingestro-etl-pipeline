import { describe, expect, it } from "vitest";
import { normalizeDates } from "./dateNormalizer";

describe("normalizeDates", () => {
  it("normalizes ISO 8601 date", () => {
    const input = { date: "2024-01-15T10:30:00Z" };
    const result = normalizeDates(input) as { date: string };
    expect(result.date).toBe("2024-01-15T10:30:00Z");
  });

  it("normalizes MM/DD/YYYY format", () => {
    const input = { date: "01/15/2024" };
    const result = normalizeDates(input) as { date: string };
    expect(result.date).toBe("2024-01-15T00:00:00Z");
  });

  it("handles nested objects", () => {
    const input = { user: { birthDate: "01/15/2024" } };
    const result = normalizeDates(input) as { user: { birthDate: string } };
    expect(result.user.birthDate).toBe("2024-01-15T00:00:00Z");
  });
});
