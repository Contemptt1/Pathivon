// Catalog source URL classifier — deterministic, no AI calls, no network requests.
// Scores and accepts/rejects candidate URLs based on URL text signals only.
// Import this into catalog-discovery.ts for multi-candidate fallback logic.

export interface ClassifierResult {
  accepted: boolean;
  score: number;
  reason: string;
  signals: string[];
  blockers: string[];
}

// Hard-reject patterns — immediately disqualify a URL as a catalog extraction source.
// Sitemaps are legitimate discovery aids but must not become extraction targets.
const REJECT_PATTERNS: { pattern: RegExp; label: string }[] = [
  { pattern: /\.pdf(\?.*)?$/i, label: "PDF file (not HTML-snapshotable)" },
  { pattern: /\.docx?(\?.*)?$/i, label: "Word document" },
  { pattern: /\.xlsx?(\?.*)?$/i, label: "Excel document" },
  { pattern: /acknowledgement/i, label: "acknowledgement document" },
  { pattern: /\/news\//i, label: "news section" },
  { pattern: /\/news$/i, label: "news section root" },
  { pattern: /\/events\//i, label: "events section" },
  { pattern: /\/events$/i, label: "events section root" },
  { pattern: /\/athletics\//i, label: "athletics section" },
  { pattern: /\/athletics$/i, label: "athletics section root" },
  { pattern: /\/giving\//i, label: "giving/fundraising section" },
  { pattern: /\/giving$/i, label: "giving section root" },
  { pattern: /\/alumni\//i, label: "alumni section" },
  { pattern: /\/alumni$/i, label: "alumni section root" },
  { pattern: /\/press-release/i, label: "press release" },
  { pattern: /\/stories\//i, label: "stories/blog section" },
  { pattern: /\/blog\//i, label: "blog section" },
  { pattern: /\/images?\//i, label: "image/media directory" },
  { pattern: /\/media\//i, label: "media directory" },
  { pattern: /sitemap\.xml/i, label: "sitemap XML (discovery aid — not an extraction source)" },
  { pattern: /robots\.txt$/i, label: "robots.txt" },
  {
    pattern: /\.(png|jpg|jpeg|gif|svg|webp|mp4|mp3|wav|zip|tar|gz)(\?.*)?$/i,
    label: "binary/media file",
  },
];

// Positive URL signals — score them to rank candidates.
// Higher score = stronger evidence that this URL is an academic catalog/program index.
// Patterns are intentionally overlapping so root pages score higher than deep pages.
const POSITIVE_PATTERNS: { pattern: RegExp; score: number; label: string }[] = [
  // Catalog/bulletin subdomains — strongest signal
  { pattern: /^https?:\/\/catalog\./i, score: 12, label: "catalog subdomain" },
  { pattern: /^https?:\/\/bulletin\./i, score: 10, label: "bulletin subdomain" },
  { pattern: /^https?:\/\/registrar\./i, score: 8, label: "registrar subdomain" },

  // Catalog/bulletin as root path segment
  { pattern: /\/academic-catalog\/?$/i, score: 9, label: "/academic-catalog root" },
  { pattern: /\/undergraduate-catalog\/?$/i, score: 9, label: "/undergraduate-catalog root" },
  { pattern: /\/graduate-catalog\/?$/i, score: 9, label: "/graduate-catalog root" },
  { pattern: /\/course-catalog\/?$/i, score: 8, label: "/course-catalog root" },
  { pattern: /\/catalog\/?$/i, score: 9, label: "/catalog root" },
  { pattern: /\/bulletin\/?$/i, score: 9, label: "/bulletin root" },

  // Catalog/bulletin anywhere in path (lower score than root)
  { pattern: /\/academic-catalog\//i, score: 6, label: "/academic-catalog/ in path" },
  { pattern: /\/undergraduate-catalog\//i, score: 6, label: "/undergraduate-catalog/ in path" },
  { pattern: /\/graduate-catalog\//i, score: 6, label: "/graduate-catalog/ in path" },
  { pattern: /\/catalog\//i, score: 5, label: "/catalog/ in path" },
  { pattern: /\/bulletin\//i, score: 5, label: "/bulletin/ in path" },

  // Programs / degrees pages
  { pattern: /\/programs-of-study/i, score: 8, label: "/programs-of-study" },
  { pattern: /\/degrees-and-programs/i, score: 8, label: "/degrees-and-programs" },
  { pattern: /\/programs-and-degrees/i, score: 7, label: "/programs-and-degrees" },
  { pattern: /\/degree-programs\/?$/i, score: 7, label: "/degree-programs root" },
  { pattern: /\/degree-programs\//i, score: 6, label: "/degree-programs/ in path" },
  { pattern: /\/academic-programs\/?$/i, score: 7, label: "/academic-programs root" },
  { pattern: /\/academic-programs\//i, score: 5, label: "/academic-programs/ in path" },

  // Specific credential roots
  { pattern: /\/degrees\/?$/i, score: 6, label: "/degrees root" },
  { pattern: /\/programs\/?$/i, score: 5, label: "/programs root" },
  { pattern: /\/majors\/?$/i, score: 6, label: "/majors root" },
  { pattern: /\/minors\/?$/i, score: 6, label: "/minors root" },
  { pattern: /\/certificates\/?$/i, score: 6, label: "/certificates root" },

  // Credential types anywhere in path
  { pattern: /\/majors\//i, score: 3, label: "/majors/ in path" },
  { pattern: /\/minors\//i, score: 3, label: "/minors/ in path" },
  { pattern: /\/programs\//i, score: 2, label: "/programs/ in path" },

  // Undergraduate / graduate catalog sections
  { pattern: /\/undergraduate\/?$/i, score: 5, label: "/undergraduate root" },
  { pattern: /\/graduate\/?$/i, score: 5, label: "/graduate root" },
  { pattern: /\/undergraduate\//i, score: 2, label: "/undergraduate/ in path" },
  { pattern: /\/graduate\//i, score: 2, label: "/graduate/ in path" },

  // Registrar / academics context
  { pattern: /\/registrar\//i, score: 4, label: "/registrar/ in path" },
  { pattern: /\/academics\/?$/i, score: 3, label: "/academics root" },
  { pattern: /\/academics\//i, score: 1, label: "/academics/ in path" },
];

// Penalty patterns — reduce score but don't immediately reject.
// Combined with low positive scores these can push a URL below the acceptance threshold.
const PENALTY_PATTERNS: { pattern: RegExp; penalty: number; label: string }[] = [
  {
    pattern: /\/_documents?\//i,
    penalty: 6,
    label: "_documents directory (likely PDF/document host)",
  },
  {
    pattern: /\/resources-for[-/]/i,
    penalty: 5,
    label: "resources-for section (unlikely to be a catalog root)",
  },
  {
    pattern: /\/about\/administrative/i,
    penalty: 4,
    label: "administrative-offices path",
  },
  { pattern: /\/about\//i, penalty: 2, label: "about section" },
];

// Minimum positive score required to classify a URL as accepted.
// A URL with score <= 0 after all signals is rejected as having no catalog evidence.
const MIN_ACCEPTANCE_SCORE = 1;

export function classifySourceUrl(url: string): ClassifierResult {
  const signals: string[] = [];
  const blockers: string[] = [];
  let score = 0;

  // Hard reject — no network request needed
  for (const { pattern, label } of REJECT_PATTERNS) {
    if (pattern.test(url)) {
      return {
        accepted: false,
        score: -100,
        reason: `Rejected: ${label}`,
        signals: [],
        blockers: [label],
      };
    }
  }

  // Accumulate positive signals
  for (const { pattern, score: pts, label } of POSITIVE_PATTERNS) {
    if (pattern.test(url)) {
      score += pts;
      signals.push(`${label} (+${pts})`);
    }
  }

  // Apply penalties
  for (const { pattern, penalty, label } of PENALTY_PATTERNS) {
    if (pattern.test(url)) {
      score -= penalty;
      blockers.push(`${label} (-${penalty})`);
    }
  }

  if (signals.length === 0 || score < MIN_ACCEPTANCE_SCORE) {
    return {
      accepted: false,
      score,
      reason:
        signals.length === 0
          ? "No academic catalog/program signals found in URL"
          : `Score ${score} below minimum ${MIN_ACCEPTANCE_SCORE} after penalties`,
      signals,
      blockers: [...blockers, "insufficient catalog signal"],
    };
  }

  return {
    accepted: true,
    score,
    reason: `Accepted: ${signals[0]}`,
    signals,
    blockers,
  };
}
