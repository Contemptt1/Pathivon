"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import type { ReactNode } from "react";
import { BrandMark } from "@/components/brand-mark";

const navigation = [
  { href: "/app", label: "Home" },
  { href: "/app/compare", label: "Compare" },
  { href: "/app/plan", label: "Plan" },
  { href: "/app/profile", label: "Profile" },
];

export function AppShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();

  return (
    <div className="shell">
      <aside className="sidebar">
        <BrandMark compact />
        <nav className="nav-list" aria-label="Primary">
          {navigation.map((item) => {
            const isActive =
              pathname === item.href || (item.href !== "/app" && pathname.startsWith(item.href));

            return (
              <Link
                key={item.href}
                href={item.href}
                className={isActive ? "nav-item active" : "nav-item"}
              >
                {item.label}
              </Link>
            );
          })}
        </nav>
        <div className="sidebar-note">
          One clear comparison, one useful next move, one calmer semester.
        </div>
      </aside>
      <main className="content">{children}</main>
    </div>
  );
}

