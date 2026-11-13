import { execFile } from "node:child_process";
import { z } from "zod";

export const repositorySchema = z.string().trim().max(200).regex(
  /^[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?\/[a-zA-Z0-9_.-]+$/,
  "Укажите репозиторий в формате owner/repo",
).refine(value => ![".", ".."].includes(value.split("/")[1]));
export const filterSchema = z.enum(["open", "closed", "all"]);
export const issueSchema = z.object({
  number: z.number().int().positive(), title: z.string(),
  state: z.enum(["open", "closed"]), state_reason: z.string().nullable(),
  body: z.string().nullable(), html_url: z.string().url(),
  user: z.object({ login: z.string() }).nullable(),
  labels: z.array(z.object({ name: z.string() })),
  assignees: z.array(z.object({ login: z.string() })),
  comments: z.number().int().nonnegative(), updated_at: z.string(),
  milestone: z.object({ title: z.string() }).nullable(),
});
export type Issue = z.infer<typeof issueSchema>;
const apiIssueSchema = issueSchema.extend({ pull_request: z.unknown().optional() });
export const PAGE_SIZE = 30;

export type ReadGitHub = (endpoint: string) => Promise<unknown>;
export function readGitHub(endpoint: string, signal?: AbortSignal): Promise<unknown> {
  return new Promise((resolve, reject) => {
    execFile("gh", ["api", "--hostname", "github.com", endpoint], {
      timeout: 25_000, maxBuffer: 8 * 1024 * 1024, signal,
      env: { ...process.env, GH_PROMPT_DISABLED: "1", GH_PAGER: "cat" },
    }, (error, stdout, stderr) => {
      if (error) {
        const code = (error as NodeJS.ErrnoException).code;
        const message = code === "ENOENT" ? "GitHub CLI (gh) не найден на сервере BB." :
          /401|authentication|gh auth login/i.test(stderr) ? "Войдите в GitHub на сервере BB: gh auth login." :
          /404/.test(stderr) ? "Репозиторий или задача недоступны. Проверьте имя и доступ GitHub." :
          /403|429|rate limit/i.test(stderr) ? "GitHub ограничил запрос или отказал в доступе. Повторите позже и проверьте права." :
          "Не удалось получить ответ GitHub. Проверьте сеть и авторизацию gh.";
        reject(new Error(message));
        return;
      }
      try { resolve(JSON.parse(stdout)); }
      catch { reject(new Error("GitHub вернул некорректный JSON.")); }
    });
  });
}

export async function listIssues(
  repository: string, state: z.infer<typeof filterSchema>, page: number, read: ReadGitHub = readGitHub,
) {
  const repo = repositorySchema.parse(repository);
  const filter = filterSchema.parse(state);
  z.number().int().min(1).max(1000).parse(page);
  const rows = z.array(apiIssueSchema).parse(await read(
    `repos/${repo}/issues?state=${filter}&sort=updated&direction=desc&per_page=${PAGE_SIZE}&page=${page}`,
  ));
  return { issues: rows.filter(row => !row.pull_request).map(row => issueSchema.parse(row)), hasMore: rows.length === PAGE_SIZE };
}

export async function getIssue(repository: string, number: number, read: ReadGitHub = readGitHub) {
  const repo = repositorySchema.parse(repository);
  z.number().int().positive().parse(number);
  const issue = apiIssueSchema.parse(await read(`repos/${repo}/issues/${number}`));
  if (issue.pull_request) throw new Error("Это Pull Request, а не Issue.");
  return issueSchema.parse(issue);
}
