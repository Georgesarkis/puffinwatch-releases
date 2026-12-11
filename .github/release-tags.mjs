#!/usr/bin/env node
// One tag and one release document for every push to `main` (George, 11 Dec 2026).
// Plain Node 20+, no packages. Used by .github/workflows/release-tags.yml; the same file is in
// Georgesarkis/puffinwatch and Georgesarkis/puffinwatch-releases.
//
//   push to main   For every releases/v*.md with no tag yet: tag the main commit that added it and
//                  create a GitHub release from the document. Then fail (red X) if this push added
//                  no new document, so a release without notes is visible.
//   pull request   Fail if a PR into main doesn't come from dev, adds no new releases/v*.md, or adds
//                  one whose tag exists.
//
// RELEASE_MODE=notes (puffinwatch-releases): tags and releases there are made by publish.yml from the
// binaries, so this only copies each document into the body of its existing release, and never
// creates a tag or release itself (an empty release would break the install line's "latest" link).
import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";

const env = process.env;
const repo = env.GITHUB_REPOSITORY;
const token = env.GITHUB_TOKEN;
const mode = env.RELEASE_MODE === "notes" ? "notes" : "tag";
const event = JSON.parse(readFileSync(env.GITHUB_EVENT_PATH, "utf8"));
const DOC = /^releases\/(v\d+(?:\.\d+){2,3})\.md$/;

const git = (...a) => execFileSync("git", a, { encoding: "utf8" }).trim();
const lines = (s) => s.split("\n").filter(Boolean);
const cmp = (a, b) => {
  const x = a.slice(1).split(".").map(Number), y = b.slice(1).split(".").map(Number);
  for (let i = 0; i < 4; i++) if ((x[i] ?? 0) !== (y[i] ?? 0)) return (x[i] ?? 0) - (y[i] ?? 0);
  return 0;
};
/** v2026.12.11 -> v2026.12.11.2 -> v2026.12.11.3 */
const next = (t) => { const p = t.split("."); return p.length > 3 ? [...p.slice(0, -1), Number(p.at(-1)) + 1].join(".") : `${t}.2`; };
const tagOf = (path) => DOC.exec(path)?.[1];
const errors = [];
const fail = (msg) => { console.log(`::error::${msg}`); errors.push(msg); };

async function api(method, path, body) {
  const res = await fetch(`https://api.github.com/repos/${repo}${path}`, {
    method,
    headers: { authorization: `Bearer ${token}`, accept: "application/vnd.github+json", "x-github-api-version": "2022-11-28" },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (res.status === 404 && method === "GET") return null;
  if (!res.ok) throw new Error(`${method} ${path}: ${res.status} ${await res.text()}`);
  return res.status === 204 ? {} : res.json();
}

/** Release body: the document without its first "# vX" heading. */
function body(tag) {
  return readFileSync(`releases/${tag}.md`, "utf8").replace(/^#\s+v[\d.]+\s*\n+/, "").trim() + "\n";
}

/** Documents a range of commits added (A = added, so an edit to an old document doesn't count). */
function added(range) {
  return lines(git("diff", "--name-only", "--diff-filter=A", range, "--", "releases/")).map(tagOf).filter(Boolean);
}

const docs = readdirSync("releases").map((f) => tagOf(`releases/${f}`)).filter(Boolean).sort(cmp);

if (env.GITHUB_EVENT_NAME === "pull_request") {
  // George, 11 Dec: work branches go into dev; main only ever gets a pull request from dev.
  if (event.pull_request.head.ref !== "dev")
    fail(`Pull requests into main must come from dev (this one is from ${event.pull_request.head.ref}). Point it at dev, then open dev -> main.`);
  const base = event.pull_request.base.sha;
  const news = added(`${base}...HEAD`);
  if (news.length === 0) fail("This pull request into main adds no release document. Add releases/vYYYY.MM.DD.md (see releases/README.md).");
  // In notes mode the tag is the CLI version, made by publish.yml; a note may arrive before or after it.
  if (mode === "tag") for (const t of news) if (await api("GET", `/git/ref/tags/${t}`)) fail(`Tag ${t} already exists. Use the next name (for example ${next(t)}).`);
  if (!errors.length) console.log(`OK: new release document ${news.join(", ")}.`);
} else if (mode === "notes") {
  for (const t of docs) {
    const rel = await api("GET", `/releases/tags/${t}`);
    if (!rel) { console.log(`${t}: no release yet; publish.yml makes it, and this runs again after it.`); continue; }
    if ((rel.body ?? "").trim() === body(t).trim()) continue;
    await api("PATCH", `/releases/${rel.id}`, { body: body(t) });
    console.log(`${t}: release notes updated.`);
  }
} else {
  const latest = docs.at(-1);
  for (const t of docs) {
    if (await api("GET", `/git/ref/tags/${t}`)) continue;
    // The first-parent commit on main that added the document: the merge of the release PR.
    const sha = git("log", "--first-parent", "--diff-filter=A", "--format=%H", "-1", "HEAD", "--", `releases/${t}.md`);
    if (!sha) { fail(`releases/${t}.md: can't find the commit that added it.`); continue; }
    await api("POST", "/git/refs", { ref: `refs/tags/${t}`, sha });
    await api("POST", "/releases", { tag_name: t, name: `PuffinWatch ${t}`, body: body(t), make_latest: t === latest ? "true" : "false" });
    console.log(`${t}: tagged ${sha.slice(0, 7)} and released.`);
  }
}

if (env.GITHUB_EVENT_NAME === "push") {
  const before = event.before;
  if (before && !/^0+$/.test(before)) {
    let news = [];
    try { news = added(`${before}..${event.after}`); } catch { console.log("Previous commit not found (force push?); skipping the new-document check."); news = null; }
    if (news && news.length === 0)
      fail("This push to main added no release document, so it has no tag. Next time add releases/<next version>.md in the release pull request (see releases/README.md).");
  }
}

if (errors.length) process.exit(1);
