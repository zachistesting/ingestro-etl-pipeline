import { describe, expect, it } from "vitest";
import { trimStrings } from "./stringNormalizer";

describe("trimStrings", () => {
  it("trims simple string", () => {
    expect(trimStrings("  hello  ")).toBe("hello");
  });

  it("trims strings in object", () => {
    const input = { name: "  john  ", age: 30 };
    const result = trimStrings(input) as { name: string; age: number };
    expect(result.name).toBe("john");
    expect(result.age).toBe(30);
  });

  it("preserves null and undefined", () => {
    const input = { name: null, value: undefined, text: "  ok  " };
    const result = trimStrings(input) as { name: null; value: undefined; text: string };
    expect(result.name).toBeNull();
    expect(result.value).toBeUndefined();
    expect(result.text).toBe("ok");
  });
});
