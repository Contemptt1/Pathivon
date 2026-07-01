import type { ReactNode } from "react";
import { OpsShell } from "@/components/ops-shell";

export default function ResearchLayout({ children }: { children: ReactNode }) {
  return <OpsShell>{children}</OpsShell>;
}
