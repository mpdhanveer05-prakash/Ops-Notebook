import { defineConfig, globalIgnores } from "eslint/config";
import nextVitals from "eslint-config-next/core-web-vitals";
import nextTs from "eslint-config-next/typescript";

const eslintConfig = defineConfig([
  ...nextVitals,
  ...nextTs,
  // Override default ignores of eslint-config-next.
  globalIgnores([
    // Default ignores of eslint-config-next:
    ".next/**",
    "out/**",
    "build/**",
    "next-env.d.ts",
    // Vendored Looseleaf code copied in by the shadcn CLI. We own it, but lint only our own code
    // (src/app, src/components/site, src/lib/*.ts) so re-pulling Looseleaf never breaks CI.
    "src/components/ui/**",
    "src/components/blocks/**",
    "src/lib/ink/**",
    "src/hooks/**",
    "src/lib/code-highlight.ts",
    "src/lib/field-class.ts",
    "src/lib/menu-styles.ts",
    "scripts/**",
  ]),
]);

export default eslintConfig;
