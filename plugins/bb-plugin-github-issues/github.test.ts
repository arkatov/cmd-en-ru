import test from "node:test";
import assert from "node:assert/strict";
import { getIssue, listIssues, repositorySchema, PAGE_SIZE } from "./github.ts";

import { issueStatus } from "./status.ts";

const fixture = (number: number, extra = {}) => ({
  number, title: `Issue ${number}`, state: "open", state_reason: null,
  body: "<script>alert('untrusted')</script>\nDescription", html_url: `https://github.com/example/repo/issues/${number}`,
  user: { login: "author" }, labels: [{ name: "bug" }], assignees: [], comments: 0,
  updated_at: "2026-11-13T00:00:00Z", milestone: null, ...extra,
});
test("rejects endpoints and CLI flags supplied as repository names", () => {
  for (const value of ["--help", "owner/repo?state=all", "owner/repo/../../x", "https://github.com/a/b", "a/.."]) {
    assert.equal(repositorySchema.safeParse(value).success, false, value);
  }
  assert.equal(repositorySchema.parse(" arkatov/cmd-en-ru "), "arkatov/cmd-en-ru");
});
test("filters Pull Requests without losing the API page boundary", async () => {
  let endpoint = "";
  const rows = Array.from({ length: PAGE_SIZE }, (_, index) => fixture(index + 1, index % 2 ? { pull_request: { url: "https://api.github.com/pr/1" } } : {}));
  const result = await listIssues("owner/repo", "closed", 2, async value => { endpoint = value; return rows; });
  assert.equal(endpoint, "repos/owner/repo/issues?state=closed&sort=updated&direction=desc&per_page=30&page=2");
  assert.equal(result.issues.length, 15);
  assert.equal(result.hasMore, true);
  assert.equal("pull_request" in result.issues[0], false);
});
test("empty response terminates pagination and upstream errors remain errors", async () => {
  assert.deepEqual(await listIssues("owner/repo", "open", 1, async () => []), { issues: [], hasMore: false });
  await assert.rejects(listIssues("owner/repo", "open", 1, async () => { throw new Error("offline"); }), /offline/);
  await assert.rejects(listIssues("owner/repo", "open", 0, async () => []));
  await assert.rejects(listIssues("owner/repo", "open", 1, async () => [{ title: "invalid" }]));
});
test("detail preserves plain untrusted content and rejects a Pull Request", async () => {
  const result = await getIssue("owner/repo", 42, async endpoint => {
    assert.equal(endpoint, "repos/owner/repo/issues/42");
    return fixture(42);
  });
  assert.match(result.body!, /<script>/);
  await assert.rejects(getIssue("owner/repo", 42, async () => fixture(42, { pull_request: {} })), /Pull Request/);
});
test("distinguishes completed, not planned and unspecified closed reasons", () => {
  assert.equal(issueStatus({ state: "open", state_reason: "reopened" }), "Открыта");
  assert.equal(issueStatus({ state: "closed", state_reason: "completed" }), "Завершена");
  assert.equal(issueStatus({ state: "closed", state_reason: "not_planned" }), "Закрыта без выполнения");
  assert.equal(issueStatus({ state: "closed", state_reason: null }), "Закрыта");
});
