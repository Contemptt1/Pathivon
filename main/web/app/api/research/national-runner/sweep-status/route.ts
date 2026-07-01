import { NextResponse } from "next/server";
import { getSweepProgress } from "@/lib/research/national-sweep";
import fs from "fs";
import path from "path";

const CWD = process.cwd();
const DATA_PATH =
  process.env.PATHIVON_DATA_PATH ?? path.join(CWD, "../../../PathivonData");
const QUEUE_SNAPSHOT_PATH = path.join(
  DATA_PATH,
  "research/national-runner/queue-snapshot.json"
);

// GET /api/research/national-runner/sweep-status
// Returns live sweep progress + queue summary counts.
export async function GET() {
  try {
    const progress = getSweepProgress();

    // Read queue summary from disk (updated after every institution)
    let queueSummary: Record<string, number> | null = null;
    if (fs.existsSync(QUEUE_SNAPSHOT_PATH)) {
      try {
        const raw = JSON.parse(fs.readFileSync(QUEUE_SNAPSHOT_PATH, "utf-8")) as {
          summary?: Record<string, number>;
          generated_at?: string;
        };
        queueSummary = raw.summary ?? null;
      } catch { /* ignore */ }
    }

    return NextResponse.json({ progress, queue_summary: queueSummary });
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
