"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import type { ReactNode } from "react";

const researchNav = [
  { href: "/ops/research/national-runner", label: "Catalog Runner" },
  { href: "/research/programs", label: "Catalogs" },
  { href: "/ops/research/agent-config", label: "Settings" },
];

export function OpsShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();

  return (
    <div className="ops-shell">
      <aside className="ops-sidebar">
        <div className="ops-sidebar-brand">
          <Link href="/ops" style={{ color: "inherit" }}>Pathivon Ops</Link>
        </div>
        <div className="ops-sidebar-section">Research Pipeline</div>
        {researchNav.map((item) => {
          const isActive = pathname === item.href || pathname.startsWith(item.href + "/");
          return (
            <Link
              key={item.href}
              href={item.href}
              className={isActive ? "ops-nav-item active" : "ops-nav-item"}
            >
              {item.label}
            </Link>
          );
        })}
      </aside>
      <main className="ops-content">{children}</main>
    </div>
  );
}
