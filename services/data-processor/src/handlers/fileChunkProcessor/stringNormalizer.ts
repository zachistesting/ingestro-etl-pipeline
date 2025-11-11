export function trimStrings(obj: unknown): unknown {
  if (obj === null || obj === undefined) {
    return obj;
  }

  if (Array.isArray(obj)) {
    return obj.map((item) => trimStrings(item));
  }

  if (typeof obj === "object") {
    const trimmed: Record<string, unknown> = {};
    for (const [key, value] of Object.entries(obj)) {
      trimmed[key] = trimStrings(value);
    }
    return trimmed;
  }

  if (typeof obj === "string") {
    return obj.trim();
  }

  return obj;
}
