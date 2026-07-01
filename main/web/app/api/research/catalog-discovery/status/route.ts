import { NextResponse } from "next/server";
import { getDiscoverySummary } from "@/lib/research/catalog-discovery";

export async function GET() {
  try {
    const summary = getDiscoverySummary();
    return NextResponse.json(summary);
  } catch (err) {
    const message = err instanceof Error ? err.message : "Unknown error";
    return NextResponse.json({ error: message }, { status: 500 });
  }
}
