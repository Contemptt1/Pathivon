// Shared atomic file-write utility. Server-side only.
// Prevents ENOENT from missing parent directories and avoids partial-read
// windows during write by staging to a sibling .tmp then renaming in place.

import { promises as fsp } from "fs";
import path from "path";

// Writes content to filePath atomically:
//   1. Creates parent directory (recursive, no-op if already exists).
//   2. Writes to <filePath>.<pid>.tmp in the SAME directory.
//   3. Renames tmp → filePath (POSIX-atomic on same filesystem).
// On rename failure the temp file is removed and the error re-thrown.
export async function atomicWrite(filePath: string, content: string): Promise<void> {
  const dir = path.dirname(filePath);
  await fsp.mkdir(dir, { recursive: true });
  const tmp = `${filePath}.${process.pid}.tmp`;
  try {
    await fsp.writeFile(tmp, content, "utf-8");
    await fsp.rename(tmp, filePath);
  } catch (err) {
    try {
      await fsp.unlink(tmp);
    } catch {
      // best-effort cleanup
    }
    throw err;
  }
}
