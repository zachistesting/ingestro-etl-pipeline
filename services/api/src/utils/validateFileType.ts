const CONTENT_TYPE_TO_EXTENSION: Record<string, string> = {
  "application/json": "json",
  "text/csv": "csv",
};

/**
 * Validates that filename extension matches the declared content type.
 * Content type is already validated by route schema - this only checks extension match.
 *
 * @param fileName - Original filename
 * @param contentType - MIME type (already validated by schema)
 * @throws Error if extension doesn't match content type
 */
export function validateFileType(fileName: string, contentType: string): void {
  const expectedExtension = CONTENT_TYPE_TO_EXTENSION[contentType];
  if (!expectedExtension) {
    throw new Error(`Unsupported content type: ${contentType}`);
  }

  const lastDotIndex = fileName.lastIndexOf(".");
  if (lastDotIndex === -1 || lastDotIndex === fileName.length - 1) {
    throw new Error("File must have a valid extension");
  }

  const extension = fileName.slice(lastDotIndex + 1).toLowerCase();

  if (extension !== expectedExtension) {
    throw new Error(`Content type '${contentType}' requires .${expectedExtension} file extension`);
  }
}
