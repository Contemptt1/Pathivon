type BrandMarkProps = {
  compact?: boolean;
};

export function BrandMark({ compact = false }: BrandMarkProps) {
  return (
    <div className={compact ? "brand-lockup compact" : "brand-lockup"}>
      <svg
        aria-hidden="true"
        className="brand-emblem"
        viewBox="0 0 72 72"
        fill="none"
        xmlns="http://www.w3.org/2000/svg"
      >
        <rect x="3" y="3" width="66" height="66" rx="33" className="brand-emblem-base" />
        <path
          d="M36 15C26 15 18 23 18 33V38C18 48 26 56 36 56V15Z"
          className="brand-emblem-left"
        />
        <path
          d="M36 15C46 15 54 23 54 33V38C54 48 46 56 36 56V15Z"
          className="brand-emblem-right"
        />
        <path d="M19 25L36 17L53 25L36 33L19 25Z" className="brand-emblem-cap" />
        <path d="M36 33V56" className="brand-emblem-divider" />
      </svg>
      <div>
        <div className="eyebrow">main</div>
        <div className="wordmark">Student Path Analytics</div>
      </div>
    </div>
  );
}

