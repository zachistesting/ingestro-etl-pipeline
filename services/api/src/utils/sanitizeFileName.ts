export function sanitizeFileName(fileName: string): string {
  if (!fileName || fileName.trim().length === 0) {
    throw new Error("Filename cannot be empty");
  }

  const baseName = fileName.split("/").pop()?.split("\\").pop() || fileName;
  const sanitized = baseName
    .trim()
    .replace(/^\.+|\.+$/g, "")
    .replace(/\.\./g, "")
    .replace(/[\/\\]/g, "")
    .replace(/[^a-zA-Z0-9._-]/g, "_")
    .replace(/_+/g, "_")
    .substring(0, 255)
    .replace(/^_+|_+$/g, "");

  if (!sanitized || sanitized.length === 0) {
    throw new Error("Invalid filename: sanitization resulted in empty string");
  }

  return sanitized;
}
