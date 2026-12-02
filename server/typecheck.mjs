// Typechecks the server: generates Worker types, then runs tsc.
// Runs as `npm run check` and as Wrangler's custom build step (wrangler.jsonc),
// so a type error stops every deploy.
//
// `wrangler types` runs the custom build step itself, which would start this
// script again – the env var below makes that nested run a no-op.
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

if (process.env.GAME_ROOMS_TYPECHECK) process.exit(0);

const here = fileURLToPath(new URL(".", import.meta.url));
const run = (script, args, quiet) =>
  execFileSync(process.execPath, [script, ...args], {
    cwd: here,
    stdio: quiet ? "pipe" : "inherit",
    env: { ...process.env, GAME_ROOMS_TYPECHECK: "1" },
  });

try {
  try {
    run("node_modules/wrangler/bin/wrangler.js", ["types"], true); // chatty: only show on failure
  } catch (e) {
    process.stderr.write(`${e.stdout ?? ""}${e.stderr ?? ""}`);
    throw e;
  }
  run("node_modules/typescript/bin/tsc", ["--noEmit"], false);
} catch {
  console.error("\nTypecheck failed – fix the errors above (deploy stopped).");
  process.exit(1);
}
