function parseAndNormalizeDate(dateString: string): string | null {
  const trimmed = dateString.trim();

  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{3})?Z$/.test(trimmed)) {
    return trimmed;
  }

  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{3})?$/.test(trimmed)) {
    return `${trimmed}Z`;
  }

  if (/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) {
    return `${trimmed}T00:00:00Z`;
  }

  const mmddyyyy = trimmed.match(/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/);
  if (mmddyyyy) {
    const [, month, day, year] = mmddyyyy;
    return `${year}-${month.padStart(2, "0")}-${day.padStart(2, "0")}T00:00:00Z`;
  }

  try {
    const date = new Date(trimmed);
    if (!Number.isNaN(date.getTime())) {
      return date.toISOString();
    }
  } catch {}

  return null;
}

function isDateLike(value: string): boolean {
  return (
    /^\d{4}-\d{2}-\d{2}/.test(value.trim()) ||
    /^\d{1,2}\/\d{1,2}\/\d{4}$/.test(value.trim()) ||
    !Number.isNaN(new Date(value.trim()).getTime())
  );
}

function normalizeObject(obj: Record<string, unknown>): Record<string, unknown> {
  const normalized: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(obj)) {
    if (typeof value === "string" && isDateLike(value)) {
      const normalizedDate = parseAndNormalizeDate(value);
      normalized[key] = normalizedDate || normalizeDates(value);
    } else {
      normalized[key] = normalizeDates(value);
    }
  }
  return normalized;
}

export function normalizeDates(obj: unknown): unknown {
  if (obj === null || obj === undefined) {
    return obj;
  }

  if (Array.isArray(obj)) {
    return obj.map((item) => normalizeDates(item));
  }

  if (typeof obj === "object") {
    return normalizeObject(obj as Record<string, unknown>);
  }

  return obj;
}
