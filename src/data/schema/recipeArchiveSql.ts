/** Preserve either historical v3 layout verbatim before creating the canonical recipe cache. */
export const recipeArchiveSql = `
ALTER TABLE "raciones" RENAME TO "raciones_archive_v3";
DROP INDEX IF EXISTS "raciones__status";
CREATE TABLE "raciones" (
 "id" PRIMARY KEY, "_changed", "_status", "formula_version", "nombre", "descripcion", "activa", "created_at", "updated_at"
);
CREATE INDEX "raciones__status" ON "raciones" ("_status");
`;
